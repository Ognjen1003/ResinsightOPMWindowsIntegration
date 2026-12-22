# SPDX-License-Identifier: GPL-3.0-or-later

"""Exercise the actual ResInsight window, Flow job and loaded results on Windows."""

import argparse
import json
import math
import os
from pathlib import Path
import site
import socket
import subprocess
import sys
import time
from xml.etree import ElementTree as ET


def wait_for(predicate, description, timeout=60):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = predicate()
        if result:
            return result
        time.sleep(0.25)
    raise RuntimeError(f"Timed out: {description}")


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def write_preferences(path, flow):
    preferences = ET.Element("RiaPreferences")
    opm = ET.SubElement(ET.SubElement(preferences, "opmPreferences"), "RiaPreferencesOpm")
    if flow is not None:
        ET.SubElement(opm, "opmFlowCommand").text = flow.as_posix()
    ET.SubElement(opm, "useWsl").text = "false"
    ET.SubElement(opm, "useMpi").text = "false"
    ET.ElementTree(preferences).write(path, encoding="utf-8")


def named_control(window, title, control_type=None, timeout=30):
    # Qt exposes the stable accessible Name separately from the editable value.
    def find():
        for control in window.wrapper_object().descendants(control_type=control_type):
            if control.element_info.name == title and control.is_visible():
                return control
        return None

    return wait_for(find, f"GUI control {title!r}", timeout)


def input_field(window, key):
    def find():
        for control in window.wrapper_object().descendants(control_type="Edit"):
            if control.element_info.automation_id.endswith(f".opmInputField_{key}") and control.is_visible():
                return control
        return None

    return wait_for(find, f"Input field {key!r}")


def control_text(control):
    from pywinauto.uia_defines import NoPatternInterfaceError
    from comtypes import COMError

    try:
        return control.iface_text.DocumentRange.GetText(-1)
    except (NoPatternInterfaceError, COMError, AttributeError):
        try:
            return control.iface_value.CurrentValue
        except (NoPatternInterfaceError, COMError, AttributeError):
            return control.window_text()


def exercise_form(app, main, run_dir, model):
    from pywinauto.keyboard import send_keys

    coreflood = model == "coreflood"
    # Qt menus expose a keyboard mnemonic even when the popup UIA tree is unavailable.
    main.set_focus()
    send_keys("%i")
    time.sleep(0.5)
    send_keys("{HOME}{DOWN}{ENTER}" if coreflood else "{HOME}{ENTER}")
    named_control(main, "1. Geometry" if coreflood else "1. Runspec", "TabItem").select()
    input_field(main, "title" if coreflood else "TITLE").set_edit_text(
        "COREFLOOD GUI SMOKE" if coreflood else "SPE1 GUI SMOKE"
    )
    input_field(main, "length" if coreflood else "NX").set_edit_text("0" if coreflood else "11")
    named_control(main, "Validate / Preview", "Button").invoke()

    def diagnostics():
        return control_text(named_control(main, "Validation diagnostics"))

    error_field = "length" if coreflood else "DX"
    invalid = wait_for(lambda: diagnostics() if error_field in diagnostics() else None, "invalid dimensions rejected")
    if not coreflood and "expected" not in invalid.lower():
        raise AssertionError(invalid)
    print("PASS: edited grid dimensions are validated.", flush=True)

    input_field(main, "length" if coreflood else "NX").set_edit_text("6.59" if coreflood else "10")
    named_control(main, "2. Rock and initial state" if coreflood else "3. Petrophysics", "TabItem").select()
    input_field(main, "poro" if coreflood else "PORO").set_edit_text("0.20" if coreflood else "300*0.31")
    main.wrapper_object().capture_as_image().save(run_dir / "input.png")

    named_control(main, "Validate / Preview", "Button").invoke()
    wait_for(lambda: "validation passed" in diagnostics().lower(), "validated edited model")
    named_control(main, "Flow dry run", "Button").invoke()
    wait_for(lambda: "Flow dry run passed." in diagnostics(), "native Flow dry run via GUI", timeout=120)
    print("PASS: edited model validated in the real ResInsight GUI.", flush=True)

    named_control(main, "Run Flow...", "Button").invoke()
    # The native Windows common-file dialog is an owned HWND, outside the Qt UIA tree.
    import win32con
    import win32gui
    import win32process
    from pywinauto import Desktop

    main_handle = main.wrapper_object().handle

    def folder_dialog():
        handle = win32gui.GetForegroundWindow()
        if win32gui.GetWindowText(handle) != "Select parent directory for simulation":
            return None
        owner = win32gui.GetWindow(handle, win32con.GW_OWNER)
        _, pid = win32process.GetWindowThreadProcessId(handle)
        return handle if pid == app.process or owner == main_handle else None

    dialog_handle = wait_for(folder_dialog, "simulation folder dialog")
    dialog = Desktop(backend="win32").window(handle=dialog_handle)
    dialog.set_focus()
    send_keys("%d")
    send_keys(str(run_dir), with_spaces=True)
    send_keys("{ENTER}")
    button = dialog.child_window(title="Select Folder", class_name="Button")
    button.wait("visible", timeout=15)
    button.click_input()

    def generated_deck():
        paths = list(run_dir.glob("INPUT-*/MODEL.DATA"))
        return paths[0] if len(paths) == 1 else None

    deck = wait_for(generated_deck, "generated ECLIPSE deck")
    text = deck.read_text(encoding="utf-8")
    expected = ("COREFLOOD GUI SMOKE", "250*0.2") if coreflood else ("SPE1 GUI SMOKE", "300*0.31")
    if not all(value in text for value in expected):
        raise AssertionError("The simulation input did not contain the UI-edited title and porosity")
    output = deck.parent / "results"
    wait_for(
        lambda: all((output / f"MODEL.{ext}").is_file() for ext in ("EGRID", "INIT", "UNRST", "SMSPEC")),
        "native simulation output",
        timeout=120,
    )
    print("PASS: Flow received the model created by editing the Input tabs.", flush=True)
    return deck


def verify_loaded_result(port, run_dir, main, model):
    coreflood = model == "coreflood"
    expected_grid = (10, 5, 5) if coreflood else (10, 10, 3)
    expected_cells = math.prod(expected_grid)
    expected_porosity = 0.20 if coreflood else 0.31
    import rips
    from rips.instance import RipsError

    def connect():
        try:
            return rips.Instance.find(start_port=port, end_port=port + 1, enable_heartbeat=False)
        except RipsError:
            return None

    connection = wait_for(
        connect,
        "local ResInsight API",
    )
    case = wait_for(lambda: next(iter(connection.project.cases()), None), "automatically imported case", timeout=120)
    dimensions = case.grid(0).dimensions()
    if (dimensions.i, dimensions.j, dimensions.k) != expected_grid:
        raise AssertionError(f"Unexpected loaded grid dimensions: {dimensions}")
    dates = case.time_steps()
    if len(dates) < (217 if coreflood else 12):
        raise AssertionError(f"Unexpected loaded result steps: {len(dates)}")
    views = case.views()
    if not views:
        raise AssertionError("The Flow job did not create an actual ResInsight 3D view")
    if not connection.project.summary_cases():
        raise AssertionError("The Flow job did not load summary output")
    porosity = case.active_cell_property("STATIC_NATIVE", "PORO", 0)
    if len(porosity) != expected_cells or not all(math.isclose(value, expected_porosity, abs_tol=1e-6) for value in porosity):
        raise AssertionError("ResInsight did not load the porosity edited in the Input tab")
    pressure = case.active_cell_property("DYNAMIC_NATIVE", "PRESSURE", len(dates) - 1)
    if len(pressure) != expected_cells or not all(math.isfinite(value) for value in pressure):
        raise AssertionError("ResInsight did not return valid results for all active cells")
    views[0].apply_cell_result("DYNAMIC_NATIVE", "PRESSURE")
    views[0].set_time_step(len(dates) - 1)
    project_file = run_dir / "InputFlowSmoke.rsp"
    connection.project.save(str(project_file))
    print("PASS: ResInsight automatically loaded the grid, summary and 3D view.", flush=True)
    connection.project.open(str(project_file))
    reopened_case = wait_for(lambda: next(iter(connection.project.cases()), None), "reopened simulation case")
    reopened_pressure = reopened_case.active_cell_property("DYNAMIC_NATIVE", "PRESSURE", len(dates) - 1)
    if list(reopened_pressure) != list(pressure) or not reopened_case.views() or not connection.project.summary_cases():
        raise AssertionError("Reopening the saved project did not restore the simulation results")
    print("PASS: The saved project reopened with the same pressure, summary and 3D view.", flush=True)
    time.sleep(1)
    main.set_focus()
    main.wrapper_object().capture_as_image().save(run_dir / "results.png")
    return {
        "project_reopened": True,
        "grid_dimensions": [dimensions.i, dimensions.j, dimensions.k],
        "loaded_time_steps": len(dates),
        "loaded_summary_cases": len(connection.project.summary_cases()),
        "loaded_3d_views": len(views),
        "porosity_cells": len(porosity),
        "porosity_min": min(porosity),
        "porosity_max": max(porosity),
        "pressure_cells": len(pressure),
        "pressure_min": min(pressure),
        "pressure_max": max(pressure),
    }


def verify_deck_roundtrip(deck, flow, mpi_bin, run_dir, env):
    # Simulate the original form deck directly, using the same solver and thread count as the GUI.
    # A numerical mismatch here detects changes introduced by preparing the job's deck.
    sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "validation"))
    from compare_eclipse import compare_runs

    reference = run_dir / "direct-reference"
    reference.mkdir()
    direct_env = dict(env)
    direct_env["PATH"] = os.pathsep.join([str(mpi_bin), str(flow.parent), direct_env["PATH"]])
    direct_env["I_MPI_ROOT"] = str(mpi_bin.parent)
    with (reference / "console.log").open("w", encoding="utf-8") as log:
        subprocess.run(
            [str(flow), str(deck), "--threads-per-process=2", f"--output-dir={reference}"],
            cwd=deck.parent,
            env=direct_env,
            stdout=log,
            stderr=subprocess.STDOUT,
            check=True,
            timeout=120,
        )
    comparison = compare_runs(reference, deck.parent / "results", deck.stem.upper())
    comparison_file = run_dir / "deck-roundtrip-comparison.json"
    comparison_file.write_text(json.dumps(comparison, indent=2) + "\n", encoding="utf-8")
    if not comparison["pass"]:
        raise AssertionError(f"Prepared deck results differ from the original deck: {comparison_file}")
    print("PASS: The original deck and GUI-prepared deck agree numerically.", flush=True)
    return str(comparison_file)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", choices=("black-oil", "coreflood"), default="black-oil")
    parser.add_argument("--exe", type=Path, required=True)
    parser.add_argument("--flow", type=Path)
    parser.add_argument("--mpi-bin", type=Path)
    parser.add_argument("--bundled", action="store_true", help="Exercise the application's relative solver and MPI discovery")
    parser.add_argument("--run-dir", type=Path, required=True)
    parser.add_argument("--uia-python", type=Path, help="Local directory containing pywinauto")
    parser.add_argument("--rips-python", type=Path, required=True)
    parser.add_argument(
        "--compare-roundtrip",
        action="store_true",
        help="Compare the original and GUI-prepared deck simulations (requires numpy)",
    )
    parser.add_argument("--keep-open", action="store_true", help="Leave the verified result visible in ResInsight")
    args = parser.parse_args()
    if args.uia_python:
        site.addsitedir(str(args.uia_python.resolve()))
    site.addsitedir(str(args.rips_python.resolve()))
    sys.path.insert(0, str(args.rips_python.resolve()))
    from pywinauto import Application
    try:
        import PIL  # pywinauto uses Pillow for acceptance-test screenshots
    except ImportError as error:
        raise RuntimeError("Install Pillow alongside pywinauto in the test Python environment.") from error

    run_dir = args.run_dir.resolve()
    run_dir.mkdir(parents=True, exist_ok=False)
    preferences = run_dir / "preferences.xml"
    if args.bundled:
        bundled_root = args.exe.resolve().parent / "opm-flow"
        flow = bundled_root / "bin" / "flow.exe"
        mpi_bin = bundled_root / "IntelMPI" / "Library" / "bin"
    else:
        if not args.flow or not args.mpi_bin:
            parser.error("--flow and --mpi-bin are required for an external runtime")
        flow = args.flow.resolve()
        mpi_bin = args.mpi_bin.resolve()
    if not flow.is_file() or not (mpi_bin / "impi.dll").is_file():
        raise FileNotFoundError("Flow or the Intel MPI runtime is missing")
    write_preferences(preferences, None if args.bundled else flow)
    env = dict(os.environ)
    env.pop("RESINSIGHT_GRPC_PORT", None)
    os.environ.pop("RESINSIGHT_GRPC_PORT", None)
    if args.bundled:
        env.pop("I_MPI_ROOT", None)
    else:
        env["PATH"] = os.pathsep.join([str(mpi_bin), str(flow.parent), env["PATH"]])
        env["I_MPI_ROOT"] = str(mpi_bin.parent)
    env["I_MPI_FABRICS"] = "shm"
    env["OMP_NUM_THREADS"] = "2"
    port = free_port()
    process = subprocess.Popen(
        [str(args.exe.resolve()), "--preferences", str(preferences), "--startdir", str(run_dir),
         "--size", "1400", "900", "--threadcount", "2", "--server", str(port)],
        cwd=run_dir,
        env=env,
    )
    passed = False
    app = None
    try:
        app = Application(backend="uia").connect(process=process.pid, timeout=45)
        window = app.window(title_re=r".*ResInsight.*", class_name="RiuMainWindow")
        window.wait("visible enabled", timeout=45)
        window.maximize()
        deck = exercise_form(app, window, run_dir, args.model)
        result = verify_loaded_result(port, run_dir, window, args.model)
        if args.compare_roundtrip:
            result["deck_roundtrip_comparison"] = verify_deck_roundtrip(deck, flow, mpi_bin, run_dir, env)
        result["generated_deck"] = str(deck)
        result["project"] = str(run_dir / "InputFlowSmoke.rsp")
        (run_dir / "result.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
        print(json.dumps(result, indent=2), flush=True)
        passed = True
    except Exception:
        if app is not None and process.poll() is None:
            for index, visible in enumerate(app.windows(visible_only=True)):
                print(f"Visible test window: {visible.window_text()!r} ({visible.class_name()})", flush=True)
                visible.capture_as_image().save(run_dir / f"failure-{index}.png")
        raise
    finally:
        if process.poll() is None and not (passed and args.keep_open):
            process.terminate()
            process.wait(timeout=15)


if __name__ == "__main__":
    main()

# ResInsight and OPM Flow for Windows with Model Input

This project was built and tested on my development machine, which already has a full range of development tools installed. Most machines will need some additional setup, so use the tools and dependencies listed below as a baseline.

The project is provided as is. Building it from source is not for the faint of heart. Most of the build time goes into compiling ResInsight, OPM Flow and their dependencies from the ground up. Using compatible prebuilt components wherever possible could considerably reduce the total build time.

If you run into build problems, feel free to get in touch with me and include the relevant build log. Constructive feedback is welcome. Please keep in mind that building from source can be demanding and time-consuming.

This project brings ResInsight and OPM Flow together in a native Windows application with a graphical Input workspace. Black-oil reservoir models and laboratory coreflood experiments can be created and edited directly in the GUI, validated, exported as ECLIPSE-format .DATA files and run with OPM Flow. Existing ECLIPSE and OPM input decks can also be selected through the GUI and run as simulation jobs. Results are loaded into ResInsight automatically for analysis and visualization.

## Current development state

ResInsight 2026.11.1 and OPM Flow 2027.04-pre (master-2026-12-04) are compiled from the locked sources and staged in one application directory. The GUI runs native Flow jobs with Intel MPI and OpenMP, without WSL. The SPE1-style model passed both serial and two-rank MPI regression against the version-matched Windows snapshot, with zero difference across all 17,565 compared values in each configuration.

`upstream.lock.json` records the tested upstream baseline and the source revisions used for the Windows snapshot. Future updates require successful Windows source builds and regression comparisons before they replace the validated baseline.

The native Qt **Input** workspace is compiled into ResInsight v2026.11.1. The end-to-end Windows GUI test passed: editing the Black Oil form, rejecting invalid dimensions, native Flow dry run, running a 12-month simulation, and automatically opening the grid, summary and 3D pressure view. The complete GUI and both Flow executables are built from source. The saved project reopened with the same pressure, summary and 3D view. The compositional solver also completed a 28-step example with no errors and six deck or summary-keyword warnings. The full-precision deck serialization patch was validated with exact numerical agreement between the GUI-prepared and original SPE1-style deck. Norne and two synthetic input decks above 1 GB passed parser/export checks and native Flow dry runs.

The Coreflood template was also tested through the native GUI, from editing the laboratory model to Flow simulation and reopening the results. The test loaded 250 active cells and 217 time states.

## Automatic Windows setup and build

Start with the Windows PowerShell included in a fresh x64 Windows installation. The standalone bootstrap prepares the build tools, obtains the source checkout and runs the existing combined build. It can be downloaded directly from this repository before Git is installed.

~~~powershell
$bootstrap = Join-Path $env:TEMP 'Bootstrap-Windows.ps1'
Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/Ognjen1003/ResinsightOPMWindowsIntegration/main/Bootstrap-Windows.ps1' -OutFile $bootstrap
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrap
~~~

The bootstrap detects and reuses suitable tools that are already installed. On a fresh machine it prepares Git (MinGit 2.46.2), CMake 4.0.2, Ninja 1.12.1 and PowerShell 7.6.6 in the project's ignored local cache, installs Python 3.13.2 for the current user, creates an isolated project Python environment, and uses the signed Visual Studio 2022 Build Tools installer to acquire the C++ toolset and Windows SDK 26100. It downloads the Qt 6.10.1 MSVC x64 SDK through [aqtinstall 3.3.0](https://aqtinstall.readthedocs.io/en/v3.3.0/getting_started.html), including Qt Base, SVG, NetworkAuth, Qt Declarative (QML) and the Windows graphics runtimes. Archive and Python installer downloads have pinned SHA-256 checksums. The Visual Studio installer is verified by its Microsoft digital signature and uses the Visual Studio 2022 servicing channel.

An internet connection is required. Windows can display a UAC prompt for Visual Studio Build Tools. If Microsoft requests a restart, restart Windows and rerun the same bootstrap. Installations and verified downloads are reused. The default checkout is `%LOCALAPPDATA%/ri-opm`; paths with spaces require a different short writable project directory. When the script is run from an existing checkout, it uses that checkout automatically.

To select a checkout location or limit parallel compilation, supply the optional parameters.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrap -ProjectRoot 'C:/src/ri-opm' -GuiJobs 3 -FlowJobs 2 -DependencyJobs 3
~~~

`-PrepareOnly` installs and checks the tools and source checkout without compiling. Run again without it to complete the application. After the build succeeds, open `build-integrated/install/Start-ResInsight.cmd` inside the chosen checkout. The bootstrap prints its full path. The manual setup below remains useful for diagnosing or customizing an existing development environment. The bootstrap was tested in the inbox Windows PowerShell with a fresh checkout and stripped PATH; Git, CMake, PowerShell and Qt downloaded successfully, and a second run reused them. The full bootstrap also completed an incremental source build and the actual GUI acceptance test. Visual Studio and base Python were reused on the test PC; their installation packages were downloaded and verified, while a cold build on a separate clean Windows installation remains untested.

## Build from a fresh Windows checkout

The repository is source-only. Follow the build instructions below to generate the complete application locally. Windows x64 is the validated platform; a separate clean-machine acceptance run is still outstanding. The build was completed and tested in stages on the development machine, using the toolchain versions listed here.

### 1. Install the build tools

| Tool | Tested version and required components | Installation source |
| --- | --- | --- |
| Git for Windows | 2.46.2, x64, with `git` on PATH | [Git for Windows](https://git-scm.com/install/win) |
| PowerShell | PowerShell 7.x (`pwsh`); tested with 7.7.0 | [PowerShell installation](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows) |
| Visual Studio 2022 | Community 17.14, Desktop development with C++, MSVC v143 x64/x86 (compiler 19.44.35209.0), Windows SDK 10.0.26100.0, C++ CMake tools for Windows, and the MSVC redist files including LLVM OpenMP | [VS 2022 release history and installers](https://learn.microsoft.com/en-us/visualstudio/releases/2022/release-history) and [C++ workload installation](https://learn.microsoft.com/en-us/cpp/build/vscpp-step-0-installation) |
| CMake and Ninja | CMake 4.0.2 on PATH; Ninja 1.12.1 from Visual Studio | [CMake 4.0.2](https://github.com/Kitware/CMake/releases/tag/v4.0.2) |
| Python | Python 3.13.2 x64 with pip, available as `python` | [Python 3.13.2](https://www.python.org/downloads/release/python-3132/) |
| Qt development SDK | Qt 6.10.1 MSVC 2022 64-bit, including Qt Base, Qt SVG, Qt Network Authorization and Qt Declarative (QML) | [Qt installation](https://doc.qt.io/qt-6.10/get-and-install-qt.html), [Qt 6.10 supported platforms](https://doc.qt.io/qt-6.10/supported-platforms.html) |

Use a Windows x64 PC with an SSD. A 16 GB machine completed the build, but heavy C++ compilation experienced memory pressure. 32 GB RAM and at least 50 GB of free disk space after installing the tools are practical recommendations. The completed development checkout, build trees, dependency caches and SDK used about 18.5 GiB of logical file space; the staged application was approximately 330 MiB. Build-time temporary storage can exceed these completed sizes. Allow several hours for the initial build with an empty dependency cache. A working internet connection is needed to retrieve sources and dependencies.

In Visual Studio Installer, choose **Desktop development with C++** and verify that the v143 x64 compiler, Windows SDK and CMake tools are selected. The scripts discover the compiler and Ninja through `vswhere`. Use the tested Visual Studio 2022 toolchain when reproducing this baseline. The Qt SDK must be the MSVC x64 build for the stated version. In Qt Online Installer, sign in with a Qt account and use Custom Installation to select the MSVC 2022 x64 SDK and the required modules. Qt Creator is optional.

Open PowerShell 7 after installing the tools and check their availability.

~~~powershell
$PSVersionTable.PSVersion
git --version
cmake --version
python --version
python -m pip --version

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath

$QtRoot = 'C:/Qt/6.10.1/msvc2022_64'
Test-Path "$QtRoot/lib/cmake/Qt6/Qt6Config.cmake"
Test-Path "$QtRoot/lib/cmake/Qt6Svg/Qt6SvgConfig.cmake"
Test-Path "$QtRoot/lib/cmake/Qt6NetworkAuth/Qt6NetworkAuthConfig.cmake"
Test-Path "$QtRoot/lib/cmake/Qt6Qml/Qt6QmlConfig.cmake"
~~~

Adjust `$QtRoot` to the actual SDK location. All four Qt checks should return `True`.

### 2. Clone and build

Use a short, writable checkout directory without spaces, such as `C:/src/ri-opm`. Short paths help avoid Windows limits in generated gRPC sources, and the current Flow build harness assumes a path without spaces when creating compiler flags.

~~~powershell
git clone --recurse-submodules https://github.com/Ognjen1003/ResinsightOPMWindowsIntegration.git C:/src/ri-opm
Set-Location C:/src/ri-opm
$QtRoot = 'C:/Qt/6.10.1/msvc2022_64'
& './scripts/Build-Integrated.ps1' -QtRoot $QtRoot -GuiJobs 3 -FlowJobs 2
~~~

The combined build script performs the following steps automatically.

1. Initializes the pinned ResInsight submodules, applies the integration patches and builds the complete native Qt GUI in Release mode.
2. Retrieves the pinned OPM Windows harness, OPM modules, DUNE and Trilinos/Zoltan from `upstream.lock.json`.
3. Bootstraps the two pinned vcpkg trees and builds their dependencies, including Boost, fmt, OpenBLAS, LAPACK, SuiteSparse, and ResInsight's gRPC and visualization libraries. The Flow build obtains its MinGW Fortran helper through vcpkg.
4. Installs the pinned Intel MPI runtime and SDK (2021.20.0) and libfabric (2.7.10) locally using pip. It builds the `flow` and `flow_comp` executables with MSVC, Intel MPI and LLVM OpenMP. The GUI build also installs the Python client development dependencies using pip.
5. Stages the compiled GUI, both solvers, runtime DLLs and local MPI runtime in `build-integrated/install/`.

The build script handles the application integration patches and dependencies. A separate OPM or ResInsight installation, global vcpkg installation, Linux or WSL environment, Docker, external MPI installation and manually installed Fortran compiler are unnecessary for this workflow. The upstream source versions and dependency profiles are recorded in `upstream.lock.json`; the user-installed toolchain versions are documented above because the scripts discover the installed tools.

### 3. Open and test the application

After the build succeeds, run the generated launch command from the repository root.

~~~powershell
& './build-integrated/install/Start-ResInsight.cmd'
~~~

The application directory contains `bin/ResInsight.exe`, `bin/opm-flow/bin/flow.exe`, `bin/opm-flow/bin/flow_comp.exe`, Qt DLLs, solver dependencies and the native MPI runtime. The GUI detects its bundled solver relative to the application directory. Keep that folder structure intact. The normal Input and Output workflow runs as a native Windows desktop application. Python, the Qt development SDK and the compiler are used for building or development, while the staged folder contains the GUI and solver runtimes. Running the staged folder on a second machine without the development tools has yet to be verified.

Perform the first simulation using the authored default model, with no external deck needed.

1. Open **Input → Black Oil model**.
2. Leave the defaults, or edit values in the Input tabs.
3. Click **Validate / Preview** and then **Flow dry run**. Both checks should pass.
4. Click **Run Flow...** and choose a writable parent output directory.
5. After twelve monthly report steps, ResInsight automatically loads the grid, summary and 3D view. The default grid has 10 × 10 × 3 cells and thirteen loaded time steps including the initial state.

### Resume or diagnose a build

The first run compiles a substantial C++ dependency stack. Successive runs reuse the local dependency cache and completed build objects. Keep the existing build directories if a build is interrupted. The `-GuiJobs` and `-FlowJobs` options limit parallel compilation; two Flow jobs worked on the 16 GB development system under memory pressure.

| Stage | Primary local logs and output |
| --- | --- |
| ResInsight configuration and compile | `build-logs/resinsight-configure.log`, `build-logs/resinsight-build.log`, `build-resinsight/install/` |
| Flow dependencies and compile | `build-logs/flow-dependencies-release.log`, `build-logs/flow-source-intelmpi.log`, `source-build/build-impi/opm-simulators/bin/` |
| Combined installed application | `build-integrated/install/` |

Re-run `Build-Integrated.ps1` to resume the overall workflow. To resume an individual stage, use the commands below from the repository root as appropriate. For the GUI `-Stage Build` requires an already configured build tree. For Flow `-Stage Build` requires all dependency packages to have installed successfully. Once both source builds succeed, stage the combined application.

~~~powershell
# GUI only, including configuration and pinned submodules
& './scripts/Build-ResInsight.ps1' -QtRoot $QtRoot -Jobs 3 -InitializeSources

# Or continue a previously configured GUI build
& './scripts/Build-ResInsight.ps1' -QtRoot $QtRoot -Stage Build -Jobs 3

# Flow dependencies and source build, with local caches
& './scripts/Build-Flow.ps1' -Jobs 2 -DependencyJobs 3

# Or continue Flow once its dependencies are installed
& './scripts/Build-Flow.ps1' -Stage Build -Jobs 2

# After both builds are complete
& './scripts/Stage-Integrated.ps1'
~~~

The most common observed build interruptions were lengthy or transient dependency downloads, long generated Windows paths and heavy C++ memory use. Review the corresponding log for the first error, then retry with the existing cache. The build uses two local vcpkg checkouts and does not require the vcpkg instance provided with Visual Studio.

### Optional automated tests

The real GUI acceptance test uses UI automation and the ResInsight local API to create and run a model in the staged application, inspect results, save the project and reopen it. Run it from an interactive Windows desktop after the combined build. Use a new run directory for each invocation.

~~~powershell
$testPython = './downloads/bootstrap/python-env/Scripts/python.exe'
if (!(Test-Path $testPython)) { $testPython = 'python' }
& $testPython -m pip install --target downloads/gui-test pywinauto pillow numpy
& $testPython tests/gui/InputFlowSmoke.py --exe build-integrated/install/bin/ResInsight.exe --bundled --uia-python downloads/gui-test --rips-python resinsight-source/GrpcInterface/Python --run-dir runs/first-gui-smoke --compare-roundtrip --keep-open
~~~

The optional round-trip check simulates the original authored deck directly and compares its grid, restart and summary results with the GUI job using the existing strict numerical tolerances. It writes the report inside the test run folder.

The full numerical comparison in `scripts/Test-SourceFlow.ps1` also needs a version-matched reference Flow executable and a reference deck supplied locally. Those benchmark binaries and datasets are intentionally absent from the source repository. The built-in GUI smoke test generates its own deck and is sufficient to check the basic combined workflow on a new installation.

The older native launcher remains available for development (`& './launcher/build.ps1'`, then `& './Start-ResInsight.cmd' --empty --serial`). It also selects the combined application when present. New users can launch the generated application directly as described above.

For the independently buildable Input smoke test, use CMake, MSVC 2022 and a Qt 6 development SDK:

~~~powershell
cmake -S tests/input -B build-input -G "Visual Studio 17 2022" -A x64 "-DCMAKE_PREFIX_PATH=C:/Qt/6.10.1/msvc2022_64"
cmake --build build-input --config Release
ctest --test-dir build-input -C Release --output-on-failure
~~~

Replace the example Qt path with your SDK directory and put the Qt runtime binaries on PATH before running CTest. To export the generated default model and exercise the Input widget's Flow dry-run action, invoke input_smoke.exe with an output DATA path and native flow.exe path. The solver's runtime must be on PATH.

See [the user guide](docs/USER-GUIDE.md) for existing decks, Input model authoring and job operation.

## Repository layout

- `resinsight-source/` — pinned ResInsight Git submodule.
- `src/input/` — native Input workspace and Black Oil and Coreflood template sources.
- `patches/resinsight/` — source integration patch and application script.
- `Bootstrap-Windows.ps1` — standalone Windows dependency setup, source checkout and build.
- `scripts/Build-Integrated.ps1` — combined GUI and Flow build and staging.
- `scripts/Build-ResInsight.ps1` — native Windows GUI source build.
- `scripts/Build-Flow.ps1` — native Windows Flow source and dependency build.
- `tests/input/` — independent C++/Qt smoke-test target.
- `tests/gui/` — real ResInsight Input → Flow → Output acceptance test.
- `launcher/` — native C++ proof-of-concept integration and MSVC build script.
- `packaging/` — local package and installer source scripts.
- `validation/compare_eclipse.py` — comparison of selected ECLIPSE binary output fields and summary vectors.
- `upstream.lock.json` — immutable upstream revisions and benchmark provenance.

The combined source build is the primary delivery workflow. The legacy launcher and packaging scripts also support the original local proof of concept. Downloads, untracked third-party checkouts, build products, runtimes, datasets and results are ignored by Git.

## Upstream projects

- [OPM Flow](https://github.com/OPM/opm-simulators)
- [ResInsight](https://github.com/OPM/ResInsight)
- [Native Windows OPM Flow build harness](https://github.com/GitPaean/opm_flow_windows)

The ResInsight icon used by the launcher originates from the pinned ResInsight release; its upstream GPL license is included in `LICENSES/ResInsight-COPYING.txt`. Upstream code and dependencies retain their respective licenses.

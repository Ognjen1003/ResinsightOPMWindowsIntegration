"""Compare key ECLIPSE binary output from two OPM Flow benchmark runs."""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
from collections import defaultdict
from pathlib import Path

import numpy as np


NUMERIC_TYPES = {
    "INTE": ">i4",
    "REAL": ">f4",
    "DOUB": ">f8",
    "LOGI": ">i4",
}


def read_record(stream):
    marker = stream.read(4)
    if not marker:
        return None
    if len(marker) != 4:
        raise ValueError("Incomplete ECLIPSE record marker")
    size = struct.unpack(">i", marker)[0]
    if size < 0:
        raise ValueError(f"Invalid record size {size}")
    data = stream.read(size)
    if len(data) != size or stream.read(4) != marker:
        raise ValueError("Invalid ECLIPSE record framing")
    return data


def read_keywords(path: Path):
    with path.open("rb") as stream:
        while (header := read_record(stream)) is not None:
            if len(header) != 16:
                raise ValueError(f"{path.name}: expected a 16-byte keyword header")
            name = header[:8].decode("ascii").strip()
            count = struct.unpack(">i", header[8:12])[0]
            kind = header[12:16].decode("ascii")
            if count < 0:
                raise ValueError(f"{path.name}: negative item count for {name}")
            if kind in NUMERIC_TYPES:
                dtype = np.dtype(NUMERIC_TYPES[kind])
            elif kind == "CHAR":
                dtype = np.dtype("S8")
            elif kind.startswith("C0") and kind[2:].isdigit():
                dtype = np.dtype(f"S{int(kind[1:])}")
            elif kind == "MESS" and count == 0:
                yield name, np.empty(0)
                continue
            else:
                raise ValueError(f"{path.name}: unsupported keyword type {kind}")
            expected_bytes = count * dtype.itemsize
            data = bytearray()
            while len(data) < expected_bytes:
                block = read_record(stream)
                if block is None or len(block) == 0:
                    raise ValueError(f"{path.name}: truncated {name}")
                data.extend(block)
            if len(data) != expected_bytes:
                raise ValueError(f"{path.name}: unexpected length for {name}")
            yield name, np.frombuffer(bytes(data), dtype=dtype)


def by_name(path: Path):
    records = defaultdict(list)
    for name, array in read_keywords(path):
        records[name].append(array)
    return records


def matching_records(reference, candidate, name):
    left, right = reference[name], candidate[name]
    if not left or len(left) != len(right):
        raise ValueError(f"{name}: record count differs ({len(left)} vs {len(right)})")
    if any(a.shape != b.shape for a, b in zip(left, right)):
        raise ValueError(f"{name}: array shape differs")
    return left, right


def compare_values(left, right, rtol, atol, opm_style=False):
    a = np.asarray(left, dtype=np.float64)
    b = np.asarray(right, dtype=np.float64)
    if a.shape != b.shape or not np.isfinite(a).all() or not np.isfinite(b).all():
        raise ValueError("Compared arrays have mismatched shapes or non-finite values")
    difference = np.abs(a - b)
    magnitude = np.maximum(np.abs(a), np.abs(b))
    scale = np.maximum(magnitude, 1.0)
    if opm_style:
        relative = np.divide(difference, magnitude, out=np.zeros_like(difference), where=magnitude > 0)
        failed = (difference > atol) & ((relative > rtol) | (a == 0) | (b == 0))
    else:
        failed = ~np.isclose(a, b, rtol=rtol, atol=atol)
    return {
        "values": int(a.size),
        "max_absolute_difference": float(np.max(difference, initial=0.0)),
        "max_scaled_difference": float(np.max(difference / scale, initial=0.0)),
        "rtol": rtol,
        "atol": atol,
        "outside_tolerance": int(np.count_nonzero(failed)),
        "pass": bool(not np.any(failed)),
    }


def compare_runs(reference: Path, candidate: Path, case_name: str, opm_tolerances=None):
    def screen(left, right, rtol, atol):
        if opm_tolerances is not None:
            absolute, relative = opm_tolerances
            return compare_values(left, right, relative, absolute, opm_style=True)
        return compare_values(left, right, rtol, atol)

    def result_file(folder, suffix):
        return folder / f"{case_name}.{suffix}"

    grid_files = [result_file(folder, "EGRID") for folder in (reference, candidate)]
    grid_hashes = [hashlib.sha256(path.read_bytes()).hexdigest() for path in grid_files]
    init = [by_name(result_file(folder, "INIT")) for folder in (reference, candidate)]
    restart = [by_name(result_file(folder, "UNRST")) for folder in (reference, candidate)]
    spec = [by_name(result_file(folder, "SMSPEC")) for folder in (reference, candidate)]
    summary = [by_name(result_file(folder, "UNSMRY")) for folder in (reference, candidate)]

    initial = {}
    for key in ("PORV", "PORO", "PERMX", "PERMY", "PERMZ"):
        if key in init[0] or key in init[1]:
            left, right = matching_records(*init, key)
            initial[key] = screen(np.concatenate(left), np.concatenate(right), 1e-6, 1e-6)

    seq_left, seq_right = matching_records(*restart, "SEQNUM")
    if any(not np.array_equal(a, b) for a, b in zip(seq_left, seq_right)):
        raise ValueError("Restart report steps differ")
    dynamic = {}
    for key in ("PRESSURE", "SWAT", "SGAS", "SOIL", "RS", "RV"):
        if key in ("PRESSURE", "SWAT", "SGAS") or key in restart[0] or key in restart[1]:
            left, right = matching_records(*restart, key)
            dynamic[key] = screen(
                np.concatenate(left), np.concatenate(right), 1e-5,
                1e-3 if key == "PRESSURE" else 1e-6,
            )

    for key in ("KEYWORDS", "WGNAMES", "NUMS", "UNITS"):
        left, right = matching_records(*spec, key)
        if any(not np.array_equal(a, b) for a, b in zip(left, right)):
            raise ValueError(f"SMSPEC metadata differs: {key}")
    mini_left, mini_right = matching_records(*summary, "MINISTEP")
    if any(not np.array_equal(a, b) for a, b in zip(mini_left, mini_right)):
        raise ValueError("Summary ministeps differ")
    params_left, params_right = matching_records(*summary, "PARAMS")
    a, b = np.stack(params_left), np.stack(params_right)
    labels = [x.decode("ascii").strip() for x in spec[0]["KEYWORDS"][0]]
    wells = [x.decode("ascii").strip() for x in spec[0]["WGNAMES"][0]]
    units = [x.decode("ascii").strip() for x in spec[0]["UNITS"][0]]
    nums = spec[0]["NUMS"][0]
    if a.shape[1] != len(labels):
        raise ValueError("Summary vector metadata and PARAMS width differ")
    vectors = []
    for index, keyword in enumerate(labels):
        vectors.append({
            "keyword": keyword,
            "well_or_group": wells[index],
            "number": int(nums[index]),
            "unit": units[index],
            **screen(a[:, index], b[:, index], 1e-5, 1e-4),
        })

    statuses = [grid_hashes[0] == grid_hashes[1]]
    statuses.extend(item["pass"] for item in initial.values())
    statuses.extend(item["pass"] for item in dynamic.values())
    statuses.extend(item["pass"] for item in vectors)
    return {
        "reference": str(reference),
        "candidate": str(candidate),
        "case": case_name,
        "comparison": "OPM-style tolerances on selected fields" if opm_tolerances else "strict screening",
        "grid_sha256_identical": statuses[0],
        "restart_records": len(seq_left),
        "summary_samples": int(a.shape[0]),
        "summary_vectors": len(vectors),
        "initial_properties": initial,
        "dynamic_properties": dynamic,
        "summary": vectors,
        "pass": all(statuses),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--case", default="SPE1CASE1")
    parser.add_argument("--output", type=Path)
    parser.add_argument(
        "--opm-tolerances", nargs=2, type=float, metavar=("ABS", "REL"),
        help="Use OPM-style absolute AND relative deviation checks on this script's selected fields",
    )
    args = parser.parse_args()
    result = compare_runs(args.reference, args.candidate, args.case, args.opm_tolerances)
    rendered = json.dumps(result, indent=2)
    if args.output:
        args.output.write_text(rendered + "\n", encoding="utf-8")
    print(rendered)
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())

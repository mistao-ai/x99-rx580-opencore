#!/usr/bin/env python3
"""
Run scripts/metal_stress.swift while sampling AMD GPU telemetry via ioreg.
Requires macOS with Swift toolchain (Xcode Command Line Tools).

Usage:
    python3 scripts/run_metal_stress.py
    python3 scripts/run_metal_stress.py -o /tmp/my_metal_stress.txt
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(HERE)
SWIFT = os.path.join(HERE, "metal_stress.swift")
DEFAULT_LOG = os.path.join(REPO_ROOT, "data", "metal_stress_result.txt")

KEYS = ["Temperature(C)", "Fan Speed(RPM)", "Fan Speed(%)", "Core Clock(MHz)",
        "Memory Clock(MHz)", "GPU Activity(%)", "Total Power(W)", "Device Utilization %"]


def read_stats():
    out = subprocess.run(["ioreg", "-rc", "IOAccelerator", "-l"],
                         capture_output=True, text=True, errors="ignore").stdout
    stats = {}
    for k in KEYS:
        pat = r'"' + re.escape(k) + r'"\s*=\s*([0-9]+)'
        vals = [int(x) for x in re.findall(pat, out)]
        if vals:
            stats[k] = max(vals)
    return stats


def main():
    parser = argparse.ArgumentParser(
        description="Run Metal GPU stress test with live ioreg sensor sampling."
    )
    parser.add_argument(
        "-o", "--output",
        default=DEFAULT_LOG,
        help=f"Output log file path (default: {DEFAULT_LOG})",
    )
    args = parser.parse_args()

    if not shutil.which("swift"):
        print(
            "ERROR: 'swift' not found in PATH. Install Xcode Command Line Tools "
            "(xcode-select --install) on macOS first.",
            file=sys.stderr,
        )
        sys.exit(1)

    print("starting swift stress test ...", flush=True)
    proc = subprocess.Popen(["swift", SWIFT], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    samples = []
    t0 = time.time()
    while proc.poll() is None:
        try:
            s = read_stats()
            s["_t"] = round(time.time() - t0, 1)
            samples.append(s)
        except Exception:
            pass
        time.sleep(0.5)

    out = proc.stdout.read()
    rc = proc.returncode
    print("swift exit code:", rc)
    print("======== SWIFT OUTPUT ========")
    print(out)

    # aggregate telemetry (ignore slack: only samples while swift process was alive)
    print("======== GPU TELEMETRY DURING TEST (max) ========")
    for k in KEYS:
        vals = [s[k] for s in samples if k in s]
        if vals:
            print(f"{k:22s}: max={max(vals):5d}  min={min(vals):5d}  avg={sum(vals)/len(vals):.1f}  (samples={len(vals)})")

    print("======== TIMELINE ========")
    for s in samples:
        keys = ["_t", "Temperature(C)", "Core Clock(MHz)", "GPU Activity(%)", "Total Power(W)", "Fan Speed(RPM)"]
        print("  ".join(f"{k}={s[k]}" for k in keys if k in s))

    out_dir = os.path.dirname(os.path.abspath(args.output))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    with open(args.output, "w") as f:
        f.write(out)
        f.write("\n--- telemetry ---\n")
        for s in samples:
            f.write(str(s) + "\n")
    print("saved:", args.output)
    sys.exit(rc)


if __name__ == "__main__":
    main()

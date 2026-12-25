import re
import subprocess
import sys
import time

import os

HERE = os.path.dirname(os.path.abspath(__file__))
SWIFT = os.path.join(HERE, "metal_stress.swift")
LOG = os.path.join(HERE, "metal_stress_result.txt")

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

with open(LOG, "w") as f:
    f.write(out)
    f.write("\n--- telemetry ---\n")
    for s in samples:
        f.write(str(s) + "\n")
print("saved:", LOG)
sys.exit(rc)

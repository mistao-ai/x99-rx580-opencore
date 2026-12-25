import plistlib

p = "/Volumes/VTOYEFI/EFI/OC/config.plist"
key = "PciRoot(0x0)/Pci(0x3,0x0)/Pci(0x0,0x0)"

d = plistlib.load(open(p, "rb"))
dp = d["DeviceProperties"]["Add"]

print("before:")
for k, v in dp.items():
    shown = {kk: (vv.hex() if isinstance(vv, bytes) else vv) for kk, vv in v.items()}
    print("  ", k, shown)

if key in dp:
    removed = dp.pop(key)
    print("removed:", key, removed.get("device-id").hex())
    plistlib.dump(d, open(p, "wb"), sort_keys=False)
    print("written")
else:
    print("key not present, nothing to do")

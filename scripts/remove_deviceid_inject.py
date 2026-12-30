#!/usr/bin/env python3
"""
Remove temporary GPU device-id injection from OpenCore config.plist after
flashing the VBIOS from 1002:6FDF to 1002:67DF.

Usage:
    python3 scripts/remove_deviceid_inject.py /Volumes/ESP/EFI/OC/config.plist
    python3 scripts/remove_deviceid_inject.py --dry-run /Volumes/ESP/EFI/OC/config.plist
"""

import argparse
import datetime
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

DEFAULT_PCI_PATH = "PciRoot(0x0)/Pci(0x3,0x0)/Pci(0x0,0x0)"


def format_props(props):
    return {k: (v.hex() if isinstance(v, bytes) else v) for k, v in props.items()}


def make_backup_path(target: Path) -> Path:
    bak = target.with_name(target.name + ".bak")
    if not bak.exists():
        return bak
    ts = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    return target.with_name(f"{target.name}.{ts}.bak")


def main():
    parser = argparse.ArgumentParser(
        description="Remove GPU device-id injection from OpenCore config.plist safely."
    )
    parser.add_argument(
        "config_plist",
        help="Path to OpenCore config.plist (e.g. /Volumes/ESP/EFI/OC/config.plist)",
    )
    parser.add_argument(
        "--pci-path",
        default=DEFAULT_PCI_PATH,
        help=f"DeviceProperties->Add PCI path to remove (default: {DEFAULT_PCI_PATH})",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what would be removed without modifying the file",
    )
    parser.add_argument(
        "--no-backup",
        action="store_true",
        help="Skip creating a .bak copy before writing (not recommended)",
    )
    args = parser.parse_args()

    target = Path(args.config_plist)
    if not target.is_file():
        print(f"ERROR: config.plist not found: {target}", file=sys.stderr)
        sys.exit(1)

    with target.open("rb") as f:
        data = plistlib.load(f)

    dp = data.get("DeviceProperties", {}).get("Add")
    if not isinstance(dp, dict):
        print("ERROR: DeviceProperties -> Add not found in config.plist", file=sys.stderr)
        sys.exit(1)

    print("before:")
    for k, v in dp.items():
        print("  ", k, format_props(v) if isinstance(v, dict) else v)

    if args.pci_path not in dp:
        print(f"key not present ({args.pci_path}), nothing to do")
        return

    entry = dp[args.pci_path]
    dev_id = entry.get("device-id") if isinstance(entry, dict) else None
    dev_id_str = dev_id.hex() if isinstance(dev_id, bytes) else repr(dev_id)

    if args.dry_run:
        print(f"[dry-run] would remove: {args.pci_path} (device-id={dev_id_str})")
        return

    if not args.no_backup:
        bak = make_backup_path(target)
        shutil.copy2(target, bak)
        print(f"backup: {bak}")

    dp.pop(args.pci_path)
    print(f"removed: {args.pci_path} (device-id={dev_id_str})")

    # Atomic write: dump to temp file in same directory, parse back to verify, then replace.
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="wb", dir=target.parent, prefix=".config.plist.", suffix=".tmp", delete=False
        ) as tmp:
            tmp_path = Path(tmp.name)
            plistlib.dump(data, tmp, sort_keys=False)
        with tmp_path.open("rb") as verify_f:
            plistlib.load(verify_f)
        os.replace(tmp_path, target)
        tmp_path = None
    finally:
        if tmp_path is not None and tmp_path.exists():
            tmp_path.unlink()

    print(f"written: {target}")

    ocvalidate = shutil.which("ocvalidate")
    if ocvalidate:
        print(f"running {ocvalidate} {target} ...")
        res = subprocess.run([ocvalidate, str(target)], check=False)
        if res.returncode != 0:
            print("WARNING: ocvalidate reported issues; review backup before rebooting.", file=sys.stderr)
            sys.exit(res.returncode)
    else:
        print("NOTE: ocvalidate not found in PATH — run ocvalidate matching your OpenCore version before rebooting.")


if __name__ == "__main__":
    main()

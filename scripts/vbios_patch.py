#!/usr/bin/env python3
"""
=============================================================================
  RX 580 2048SP (1002:6FDF)  ->  RX 570 (1002:67DF) VBIOS patcher
=============================================================================

  Takes a VBIOS dump from the card and writes a patched copy next to it.
  The input file is never modified.

  Exactly three things change, everything else (clocks, voltages, fan
  curve, memory timings) stays byte-identical to the dump:

    1. Strap at 0xD4:   F0 FD E6 0F -> F0 7D E6 0F
       This is what the GPU actually reports on the PCI bus. One bit
       flips, and that bit is the difference between 6FDF and 67DF.

    2. Device ID in every PCIR header (legacy Code Type 0x00 image +
       optional UEFI/GOP Code Type 0x03 image):
       DF 6F -> DF 67, so the option ROM still matches the device.

    3. Legacy image 8-bit checksum byte at 0x21, recomputed so the legacy
       image sums to zero again.
       (Per the PCI Firmware Specification / EDK II EfiRom, UEFI/GOP
       images with Code Type 0x03 use EFI_PCI_EXPANSION_ROM_HEADER and do
       NOT carry an 8-bit additive checksum; offset +0x21 in a GOP image
       typically lies inside the PCIR header and must NOT be modified.)

  Usage:
      python3 vbios_patch.py <dump.rom> [output.rom]
=============================================================================
"""

import hashlib
import struct
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
#  Constants for this specific card family
# ---------------------------------------------------------------------------
STRAP_OFFSET = 0xD4
STRAP_STOCK = bytes.fromhex("f0fde60f")    # reports 6FDF
STRAP_RX570 = bytes.fromhex("f07de60f")    # reports 67DF

VENDOR_AMD = 0x1002
DEVICE_OLD = 0x6FDF
DEVICE_NEW = 0x67DF

CODE_TYPE_PCAT = 0x00                      # Legacy x86 PC-AT / ATOMBIOS image
CODE_TYPE_EFI = 0x03                       # UEFI / GOP image
EFI_ROM_SIGNATURE = 0x00000EF1             # EFI_PCI_EXPANSION_ROM_HEADER signature

CHECKSUM_OFFSET = 0x21                     # ATOM legacy image checksum byte


def fail(message):
    """Bail out loudly. A half-patched ROM is worse than no ROM."""
    print(f"ABORT: {message}")
    sys.exit(1)


def walk_images(rom):
    """
    Yield (image_offset, pcir_offset, image_length, code_type) for each
    option ROM image in the file, following the chain until the 'last image'
    flag. Aborts on malformed headers or out-of-bounds image lengths.
    """
    offset = 0
    while offset + 0x1A <= len(rom):
        # Every image starts with the 55 AA option ROM signature
        if rom[offset:offset + 2] != b"\x55\xaa":
            if offset == 0:
                fail("missing 55 AA option ROM signature")
            fail(f"malformed chained option ROM image at 0x{offset:05X}: missing 55 AA signature")

        # Pointer to the PCI data structure lives at 0x18 of the image
        pcir_rel = struct.unpack_from("<H", rom, offset + 0x18)[0]
        pcir = offset + pcir_rel
        if pcir + 0x18 > len(rom) or rom[pcir:pcir + 4] != b"PCIR":
            fail(f"invalid PCIR header pointer 0x{pcir:05X} in image at 0x{offset:05X}")

        # Image length is stored in 512-byte blocks
        length = struct.unpack_from("<H", rom, pcir + 0x10)[0] * 512
        code_type = rom[pcir + 0x14]
        indicator = rom[pcir + 0x15]
        if length == 0 or offset + length > len(rom):
            fail(f"invalid image length 0x{length:X} at 0x{offset:05X} (ROM size 0x{len(rom):X})")

        yield offset, pcir, length, code_type

        # Bit 7 of the indicator byte marks the final image
        if indicator & 0x80:
            break
        offset += length
    else:
        fail(f"option ROM image chain truncated before last-image flag at 0x{offset:05X}")


def legacy_sum(rom):
    """8-bit sum over the legacy image. A valid image sums to zero."""
    length = rom[2] * 512
    if length == 0 or length > len(rom):
        fail(f"invalid legacy image length 0x{length:X} in header byte 0x02")
    return sum(rom[:length]) & 0xFF


def main():
    if len(sys.argv) < 2:
        fail("usage: vbios_patch.py <dump.rom> [output.rom]")

    # -----------------------------------------------------------------------
    #  Load the dump and work out where the result goes
    # -----------------------------------------------------------------------
    src = Path(sys.argv[1])
    dst = Path(sys.argv[2]) if len(sys.argv) > 2 else src.with_name(src.stem + "_67DF.rom")
    if dst.exists():
        fail(f"{dst} already exists, not overwriting it")

    original = src.read_bytes()
    rom = bytearray(original)
    print(f"Input : {src}  ({len(rom)} bytes)")
    print(f"SHA256: {hashlib.sha256(original).hexdigest()}")

    # -----------------------------------------------------------------------
    #  Sanity checks. If any of these miss, this is not the ROM we think
    #  it is and nothing gets written.
    # -----------------------------------------------------------------------
    if len(rom) not in (262144, 524288):
        fail(f"unexpected ROM size {len(rom)}, expected 256 KB or 512 KB")
    if rom[:2] != b"\x55\xaa":
        fail("missing 55 AA option ROM signature")

    strap = bytes(rom[STRAP_OFFSET:STRAP_OFFSET + 4])
    if strap == STRAP_RX570:
        fail("strap already reads F0 7D E6 0F, this ROM is already patched")
    if strap != STRAP_STOCK:
        fail(f"strap at 0xD4 is {strap.hex(' ')}, expected f0 fd e6 0f")

    # Refuse to patch a corrupt dump — a valid stock legacy image must sum to 0.
    if legacy_sum(rom) != 0:
        fail(
            f"input legacy checksum is invalid (sum=0x{legacy_sum(rom):02X}, expected 0x00); "
            "dump may be corrupt — re-dump before patching"
        )

    images = list(walk_images(rom))
    if not images:
        fail("no option ROM images found")
    if images[0][0] != 0 or images[0][3] != CODE_TYPE_PCAT:
        fail(f"first image at 0x{images[0][0]:05X} has code type 0x{images[0][3]:02X}, expected 0x00 (legacy)")

    # Validate any chained images before modifying any bytes.
    for img_off, pcir, length, code_type in images[1:]:
        if code_type == CODE_TYPE_EFI:
            efi_sig = struct.unpack_from("<I", rom, img_off + 4)[0]
            if efi_sig != EFI_ROM_SIGNATURE:
                fail(
                    f"EFI image at 0x{img_off:05X} has unexpected signature "
                    f"0x{efi_sig:08X} (expected 0x{EFI_ROM_SIGNATURE:08X})"
                )
        else:
            fail(
                f"unsupported secondary option ROM image at 0x{img_off:05X} "
                f"(code type 0x{code_type:02X}); only legacy image 0 + optional "
                "UEFI/GOP (0x03) images are supported"
            )

    # -----------------------------------------------------------------------
    #  1. Strap
    # -----------------------------------------------------------------------
    rom[STRAP_OFFSET:STRAP_OFFSET + 4] = STRAP_RX570
    print(f"Strap  0x{STRAP_OFFSET:05X}: {STRAP_STOCK.hex(' ')} -> {STRAP_RX570.hex(' ')}")

    # -----------------------------------------------------------------------
    #  2. PCIR device IDs (legacy 0x00 + optional UEFI/GOP 0x03)
    # -----------------------------------------------------------------------
    patched_headers = 0
    for img_off, pcir, length, code_type in images:
        vendor, device = struct.unpack_from("<HH", rom, pcir + 4)
        kind = "legacy" if code_type == CODE_TYPE_PCAT else "UEFI/GOP"
        if vendor == VENDOR_AMD and device == DEVICE_OLD:
            struct.pack_into("<H", rom, pcir + 6, DEVICE_NEW)
            patched_headers += 1
            print(
                f"PCIR   0x{pcir:05X} ({kind}, img 0x{img_off:05X}): "
                f"device {DEVICE_OLD:04X} -> {DEVICE_NEW:04X}"
            )

    if patched_headers == 0:
        fail("no PCIR header with device ID 6FDF found")

    # -----------------------------------------------------------------------
    #  3. Legacy checksum (UEFI/GOP Code Type 0x03 has no 8-bit ROM checksum)
    # -----------------------------------------------------------------------
    old_checksum = rom[CHECKSUM_OFFSET]
    rom[CHECKSUM_OFFSET] = (old_checksum - legacy_sum(rom)) & 0xFF
    print(f"Csum   0x{CHECKSUM_OFFSET:05X}: {old_checksum:02X} -> {rom[CHECKSUM_OFFSET]:02X}")

    if legacy_sum(rom) != 0:
        fail("checksum did not come out to zero")

    # -----------------------------------------------------------------------
    #  Final audit: list every byte that differs so nothing sneaks in
    # -----------------------------------------------------------------------
    changed = [i for i in range(len(rom)) if rom[i] != original[i]]
    print(f"\n{len(changed)} bytes changed:")
    for i in changed:
        print(f"  0x{i:05X}: {original[i]:02X} -> {rom[i]:02X}")

    # Strap byte + one byte per patched PCIR header + legacy checksum byte (if changed)
    csum_changed = 1 if rom[CHECKSUM_OFFSET] != original[CHECKSUM_OFFSET] else 0
    expected_changes = 1 + patched_headers + csum_changed
    if len(changed) != expected_changes:
        fail(f"unexpected number of changed bytes ({len(changed)}, expected {expected_changes})")

    dst.write_bytes(rom)
    print(f"\nOutput: {dst}")
    print(f"SHA256: {hashlib.sha256(bytes(rom)).hexdigest()}")


if __name__ == "__main__":
    main()

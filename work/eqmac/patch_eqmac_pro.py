#!/usr/bin/env python3
"""eqMac v1.9.2 -> Pro unlock (arm64 slice).

Patches Contents/MacOS/eqMac, then re-signs the app ad-hoc with the
original entitlement set (minus get-task-allow).

  off 0x27364  License validity predicate
               adrp/ldrb/cmp/cset  ->  mov w0,#1 ; ret
  off 0x599cc  inlined "assertValid" guard
               b.eq valid          ->  b valid (unconditional)

Usage:
  python3 patch_eqmac_pro.py [/Applications/eqMac.app]
"""
import os
import struct
import subprocess
import sys
import tempfile

CPU_ARM64 = 0x0100000C

# (slice-relative offset, original bytes, patched bytes)
PATCHES = [
    (0x27364, bytes.fromhex("c81800d008c16c39"), bytes.fromhex("20008052c0035fd6")),
    (0x599CC, bytes.fromhex("60020054"), bytes.fromhex("13000014")),
]

ENTITLEMENTS = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.cs.disable-library-validation</key><true/>
<key>com.apple.security.device.audio-input</key><false/>
<key>com.apple.security.files.user-selected.read-write</key><true/>
</dict></plist>
"""


def arm64_slice_offset(blob: bytes) -> int:
    magic = struct.unpack(">I", blob[:4])[0]
    if magic not in (0xCAFEBABE, 0xCAFEBABF):
        raise SystemExit("not a universal binary; expected arm64 + x86_64")
    count = struct.unpack(">I", blob[4:8])[0]
    off = 8
    for _ in range(count):
        if magic == 0xCAFEBABE:
            cpu, _sub, slice_off, _size, _align = struct.unpack(">iiIII", blob[off:off + 20])
            off += 20
        else:
            cpu, _sub, slice_off, _size, _align, _res = struct.unpack(">iiQQII", blob[off:off + 32])
            off += 32
        if cpu == CPU_ARM64:
            return slice_off
    raise SystemExit("arm64 slice not found")


def main() -> None:
    app = sys.argv[1] if len(sys.argv) > 1 else "/Applications/eqMac.app"
    binary = os.path.join(app, "Contents/MacOS/eqMac")
    with open(binary, "rb") as fh:
        blob = bytearray(fh.read())

    base = arm64_slice_offset(blob)
    for rel, original, patched in PATCHES:
        at = base + rel
        current = bytes(blob[at:at + len(original)])
        if current == patched:
            print(f"0x{rel:x}: already patched")
            continue
        if current != original:
            raise SystemExit(
                f"0x{rel:x}: unexpected bytes {current.hex()} "
                f"(app version changed? expected {original.hex()})"
            )
        blob[at:at + len(patched)] = patched
        print(f"0x{rel:x}: patched")

    with open(binary, "wb") as fh:
        fh.write(blob)

    fd, ent = tempfile.mkstemp(suffix=".plist")
    with os.fdopen(fd, "w") as fh:
        fh.write(ENTITLEMENTS)
    try:
        subprocess.run(
            ["codesign", "--force", "--deep", "--sign", "-",
             "--entitlements", ent, app],
            check=True,
        )
    finally:
        os.unlink(ent)

    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    print("signed ad-hoc, signature verifies")
    print("relaunch: open -a", app)


if __name__ == "__main__":
    main()

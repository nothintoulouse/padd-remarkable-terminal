#!/usr/bin/env python3
"""PADD — neutralize caps-lock in reMarkable's libepaper.so keymap (all tables).

WHY (root cause, 2026-07-07): libepaper.so embeds NINE evdev keymap tables, each
with a keycode-58 (Caps Lock) -> Qt::Key_CapsLock (0x01000024) entry. The original
2026-06-25 keymap patch remapped Caps->Esc in only ONE table. When the Keys-To-Go 2
re-enumerates on sleep/wake, libepaper can bind a DIFFERENT table; if it binds one
of the 8 unpatched tables, the Caps key is a caps-lock toggle again and, because the
active layout usually maps Caps->Esc, there's no key to toggle it back off -> stuck
ALL CAPS. Fix: rewrite keycode-58's qtcode Key_CapsLock -> Key_Escape (0x01000000)
in EVERY table, so no table can ever produce caps-lock. Caps == Esc everywhere.

This is OFFSET-INDEPENDENT (scans for the Mapping structs), so it re-applies cleanly
after a firmware update shifts the binary. Reversible: keep the original
(/usr/lib/plugins/platforms/libepaper.so.orig on device) and restore it.

Qt QEvdevKeyboardMap::Mapping = <HHIBBH>:
    keycode:u16 unicode:u16 qtcode:u32 modifiers:u8 flags:u8 special:u16   (12 bytes)

Usage:
    # 1. pull the device binary (over the tailnet):
    ssh root@padd 'cat /usr/lib/plugins/platforms/libepaper.so' > libepaper.so
    # 2. patch it (writes libepaper.so.caps-esc):
    python3 scripts/patch-libepaper-caps-to-esc.py libepaper.so
    # 3. push back + restart (rootfs rw, atomic replace, xovi/start) — see LOG.md.
"""
import struct, sys, hashlib

FMT = '<HHIBBH'; SZ = 12
KEY_CAPSLOCK = 58
Q_CAPS = 0x01000024
Q_ESC  = 0x01000000

def main(path):
    b = bytearray(open(path, 'rb').read())
    hits = []
    # A Mapping is 12-byte aligned within its table, but tables aren't mutually
    # aligned; scan every byte offset for a plausible keycode-58 CapsLock Mapping.
    off = 0
    while off + SZ <= len(b):
        kc, uni, qt, mod, fl, sp = struct.unpack_from(FMT, b, off)
        if kc == KEY_CAPSLOCK and qt == Q_CAPS:
            struct.pack_into('<I', b, off + 4, Q_ESC)   # qtcode field is at +4
            hits.append(off)
            off += SZ
        else:
            off += 1
    if not hits:
        print("No keycode-58 Key_CapsLock mappings found — already patched, or "
              "unexpected binary. Nothing written.", file=sys.stderr)
        return 1
    out = path + '.caps-esc'
    open(out, 'wb').write(b)
    # verify: zero Key_CapsLock qtcodes remain anywhere
    remaining = bytes(b).count(struct.pack('<I', Q_CAPS))
    print(f"patched {len(hits)} caps entries at offsets {hits}")
    print(f"remaining Key_CapsLock qtcodes: {remaining} (want 0)")
    print(f"wrote {out}  sha256={hashlib.sha256(bytes(b)).hexdigest()}")
    return 0 if remaining == 0 else 2

if __name__ == '__main__':
    if len(sys.argv) != 2:
        print(__doc__); sys.exit(2)
    sys.exit(main(sys.argv[1]))

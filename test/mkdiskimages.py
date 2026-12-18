#!/usr/bin/env python3
"""Make test disk images for the load/save round trip, and check the results.

    python3 mkdiskimages.py make  DIR   writes t.dsk, t.po, t2.2mg (DOS order),
                                        t3.2mg (ProDOS order) - same disk
    python3 mkdiskimages.py check DIR   compares every file the emulator saved
                                        (o*.dsk / o*.po / o*.2mg) with t.dsk

The disk content is pseudo-random, so any sector landing in the wrong place
shows up. A .po holds the same disk in ProDOS sector order.
"""
import os, random, struct, sys

PO2DOS = [0, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 15]

def disk():
    r = random.Random(1994)
    return bytes(r.randrange(256) for _ in range(143360))

def to_po(dsk):
    out = bytearray()
    for t in range(35):
        for i in range(16):
            s = PO2DOS[i]
            out += dsk[t * 4096 + s * 256:t * 4096 + s * 256 + 256]
    return bytes(out)

def twomg(data, fmt):
    hdr = b'2IMG' + b'TEST' + struct.pack('<HHIIIII', 64, 1, fmt, 0,
                                          280 if fmt == 1 else 0, 64, len(data))
    return hdr.ljust(64, b'\0') + data

def main():
    mode, d = sys.argv[1], sys.argv[2]
    dsk = disk()
    if mode == 'make':
        open(os.path.join(d, 't.dsk'), 'wb').write(dsk)
        open(os.path.join(d, 't.po'), 'wb').write(to_po(dsk))
        open(os.path.join(d, 't2.2mg'), 'wb').write(twomg(dsk, 0))
        open(os.path.join(d, 't3.2mg'), 'wb').write(twomg(to_po(dsk), 1))
        print('made t.dsk t.po t2.2mg t3.2mg')
        return
    bad = 0
    for f in sorted(os.listdir(d)):
        if not f.startswith('o'):
            continue
        data = open(os.path.join(d, f), 'rb').read()
        ext = f.rsplit('.', 1)[-1].lower()
        if ext == 'po':
            ok = data == to_po(dsk)
        elif ext == '2mg':
            ok = data[:4] == b'2IMG' and data[64:] == dsk and len(data) == 64 + 143360
        elif ext == 'nib':
            ok = len(data) == 232960        # content checked by re-loading it
        else:
            ok = data == dsk
        print(f'{f:12} {len(data):7}  {"OK" if ok else "DIFFERENT"}')
        bad += not ok
    sys.exit(1 if bad else 0)

main()

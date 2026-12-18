#!/usr/bin/env python3
"""Turn Klaus Dormann's 6502_functional_test.bin (64K image, GPL-3, not in git)
into files A2 can run:

    mkklaus.py KLAUSDIR      writes KLAUSDIR/klaus.bin and KLAUSDIR/_Apple.Rom

klaus.bin   DOS 3.3 binary: load $0001, length $3834. Bytes $01-$03 hold
            JMP $0400 (the test leaves $00-$09 free); everything else is the
            image's own zero page, data segment and code. Run it with
            "A2 klaus.bin" - the 6502 starts at $0001.
_Apple.Rom  the image's top 12K ($D000-$FFFF): $FF filler plus the test's
            NMI / RESET / IRQ vectors, so BRK lands in its own irq_trap.

Pass: the 6502 loops on JMP * at $3469. Any other JMP * is a failed test;
look its address up in 6502_functional_test.lst.
"""
import os, sys

d = sys.argv[1]
img = bytearray(open(os.path.join(d, '6502_functional_test.bin'), 'rb').read())
assert len(img) == 65536
END = 0x3835                      # first unused byte after the code
assert set(img[END:0xFFFA]) == {0xFF}, 'unexpected data above the code'
assert img[0:10] == bytes(10), 'test now uses $00-$09'
img[1:4] = bytes([0x4C, 0x00, 0x04])
body = img[1:END]
open(os.path.join(d, 'klaus.bin'), 'wb').write(
    bytes([0x01, 0x00, len(body) & 0xFF, len(body) >> 8]) + body)
open(os.path.join(d, '_Apple.Rom'), 'wb').write(img[0xD000:0x10000])
print('klaus.bin', len(body) + 4, 'bytes; _Apple.Rom 12288 bytes; vectors',
      img[0xFFFA:0x10000].hex())

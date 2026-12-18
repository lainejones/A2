#!/usr/bin/env python3
"""Hidden hires redraw check for A2's //e (RefHgr1/2, IIe80Upd).

    mkdhback.py OUT.bin       then: A2 -c OUT.bin

A DOS 3.3 binary at $0800. Double hires shows; hires page 1 is filled with
$55, PAGE2 flips, page 1 is filled with $2A while the main screen is
hidden, PAGE2 flips twice more, then DHIRES and 80COL go off: the main
hires screen must show the $2A pattern (thin green / violet stripes), not
the $55 one and not a blank screen. A2 skips the main screen's hires
redraw while a 640-wide mode hides it and redraws when it comes back.

GPL v3+ (part of A2).
"""
import sys
ORG=0x0800; c=bytearray()
def b(*x): c.extend(x)
def wr(a): b(0x8D, a&0xFF, a>>8)
def rd(a): b(0xAD, a&0xFF, a>>8)
def fill(page_hi, val):                 # fill $2000-$3FFF with val
    b(0xA9, val, 0xA0, 0x00, 0xA2, 0x20, 0x8E, 0, 0, 0x84, 0x06)  # LDA, LDY #0, LDX #$20 (patched), STX/STY ptr
    # use $06/$07 as pointer
    c[-5:] = bytes([0x86, 0x07, 0x84, 0x06, 0xEA])                 # STX $07 / STY $06 / NOP
    lp = len(c)
    b(0x91, 0x06, 0xC8, 0xD0, (256 - 5) & 0xFF)                    # STA ($06),Y / INY / BNE lp
    b(0xE6, 0x07, 0xA6, 0x07, 0xE0, 0x40, 0xD0, (256 - 13) & 0xFF) # INC $07 / LDX $07 / CPX #$40 / BNE lp
b(0xD8, 0x78)
wr(0xC000); wr(0xC00D)                 # 80STORE off, 80COL on
rd(0xC050); rd(0xC052); rd(0xC057); rd(0xC054); rd(0xC05E)   # graphics, full, hires, page 1, DHIRES on
fill(0x20, 0x55)
rd(0xC055); rd(0xC054)                 # flip
fill(0x20, 0x2A)                       # page 1 again, while hidden
rd(0xC055); rd(0xC054); rd(0xC055); rd(0xC054)
rd(0xC05F); wr(0xC00C)                 # DHIRES off, 80COL off: main hires page 1
b(0x4C, (ORG+len(c))&0xFF, (ORG+len(c))>>8)
open(sys.argv[1],'wb').write(bytes([ORG&0xFF, ORG>>8, len(c)&0xFF, len(c)>>8]) + c)
print(len(c))

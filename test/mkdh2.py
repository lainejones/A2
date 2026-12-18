#!/usr/bin/env python3
"""Double hires page flip check for A2 (both pages kept, DH2On).

    mkdh2.py OUT.bin [end2]      then: A2 -c OUT.bin

A DOS 3.3 binary at $0800. Fills double hires page 1 and page 2 with
different byte patterns, shows page 1, flips to page 2, then - with page 2
on screen - fills page 1 again with a third pattern (writes to the hidden
page) and the top half of page 2 with a fourth (writes to the shown page),
and flips back to page 1. It ends there (page 1 = third pattern all over),
or with 'end2' flips to page 2 once more (top half fourth pattern, bottom
half second). Compare the final picture with A2 before DH2On (which
redraws on every flip) or AppleWin.
"""
import sys

ORG = 0x0800
code = bytearray()
def b(*xs): code.extend(xs)
def here(): return ORG + len(code)

def fill(page_hi, pages, aux, main):
    """Fill pages page_hi .. page_hi+pages-1: aux bank with aux, main with main."""
    for bank, val in ((0xC005, aux), (0xC004, main)):   # RAMWRT on / off
        b(0x8D, bank & 0xFF, bank >> 8)
        b(0xA9, 0x00, 0x85, 0x00, 0xA9, page_hi, 0x85, 0x01)   # ($00) = page
        b(0xA2, pages, 0xA0, 0x00, 0xA9, val)
        lp = here()
        b(0x91, 0x00, 0xC8)                                    # STA ($00),Y / INY
        b(0xD0, (lp - (here() + 2)) & 0xFF)                     # BNE lp
        b(0xE6, 0x01, 0xCA)                                    # INC $01 / DEX
        b(0xD0, (lp - (here() + 2)) & 0xFF)                     # BNE lp
    b(0x8D, 0x04, 0xC0)                                        # RAMWRT off

def delay():                       # ~0.5 s, not a DEY/BNE pair A2 collapses
    b(0xA2, 0x00, 0xA0, 0x00)
    lp = here()
    b(0xEA, 0x88)                                              # NOP / DEY
    b(0xD0, (lp - (here() + 2)) & 0xFF)
    b(0xCA)
    b(0xD0, (lp - (here() + 2)) & 0xFF)

b(0xD8, 0x78)
fill(0x20, 0x20, 0x11, 0x22)       # page 1: pattern 1
fill(0x40, 0x20, 0x55, 0x2A)       # page 2: pattern 2
b(0x8D, 0x0D, 0xC0)                # 80COL on
b(0xAD, 0x50, 0xC0, 0xAD, 0x52, 0xC0, 0xAD, 0x54, 0xC0, 0xAD, 0x57, 0xC0)
b(0x8D, 0x5E, 0xC0)                # double hires, page 1
delay()
b(0xAD, 0x55, 0xC0)                # show page 2
delay()
fill(0x20, 0x20, 0x7F, 0x00)       # hidden page 1: pattern 3
fill(0x40, 0x10, 0x33, 0x66)       # shown page 2, top half: pattern 4
delay()
b(0xAD, 0x54, 0xC0)                # show page 1
if len(sys.argv) > 2 and sys.argv[2] == 'end2':
    delay()
    b(0xAD, 0x55, 0xC0)            # show page 2
stop = here()
b(0x4C, stop & 0xFF, stop >> 8)

out = sys.argv[1] if len(sys.argv) > 1 else 'dh2.bin'
open(out, 'wb').write(bytes([ORG & 0xFF, ORG >> 8, len(code) & 0xFF, len(code) >> 8]) + code)
print(out, len(code), 'bytes')

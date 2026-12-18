#!/usr/bin/env python3
"""Double hires test picture for A2 (Apple //e mode).

    mkdhgr.py OUT.bin        then: A2 -e OUT.bin  (needs _AppleIIe.Rom)

A DOS 3.3 binary loaded at $1E00: 6502 code at $1E00, the main half of
hires page 1 at $2000-$3FFF, the aux half at $4000-$5FFF. The code copies
the aux half into aux memory (RAMWRT), then turns on 80COL, graphics, full
screen, page 1, HIRES and DHIRES ($C05E) and loops.

Picture: 16 vertical bars, double hires colours 0-15 left to right (each
bar ~9 colour pixels), top half; the bottom half has the colours in the
other order, so a wrong bit order is easy to see.
"""
import sys

def line_addr(y):
    return 0x2000 + (y & 7) * 0x400 + ((y >> 3) & 7) * 0x80 + (y >> 6) * 40

main = bytearray(0x2000)
aux = bytearray(0x2000)
for y in range(192):
    bits = []
    for x in range(140):                      # colour pixels
        c = (x * 16) // 140
        if y >= 96:
            c = 15 - c
        bits += [(c >> b) & 1 for b in range(4)]   # first bit = colour bit 0
    for j in range(80):                       # 80 bytes of 7 bits
        v = 0
        for b in range(7):
            v |= bits[j * 7 + b] << b
        a = line_addr(y) - 0x2000 + j // 2
        (aux if j % 2 == 0 else main)[a] = v

code = bytes([
    0xA9, 0x00, 0x85, 0x00,       # LDA #$00 / STA $00   src = $4000
    0xA9, 0x40, 0x85, 0x01,       # LDA #$40 / STA $01
    0xA9, 0x00, 0x85, 0x02,       # dst = $2000
    0xA9, 0x20, 0x85, 0x03,
    0x8D, 0x05, 0xC0,             # STA $C005  RAMWRT on (writes -> aux)
    0xA2, 0x20,                   # LDX #$20   32 pages
    0xA0, 0x00,                   # LDY #0
    0xB1, 0x00,                   # loop: LDA ($00),Y
    0x91, 0x02,                   # STA ($02),Y
    0xC8,                         # INY
    0xD0, 0xF9,                   # BNE loop
    0xE6, 0x01, 0xE6, 0x03,       # INC $01 / INC $03
    0xCA,                         # DEX
    0xD0, 0xF2,                   # BNE loop
    0x8D, 0x04, 0xC0,             # STA $C004  RAMWRT off
    0x8D, 0x0D, 0xC0,             # STA $C00D  80COL on
    0xAD, 0x50, 0xC0,             # LDA $C050  graphics
    0xAD, 0x52, 0xC0,             # LDA $C052  full screen
    0xAD, 0x54, 0xC0,             # LDA $C054  page 1
    0xAD, 0x57, 0xC0,             # LDA $C057  hires
    0x8D, 0x5E, 0xC0,             # STA $C05E  double hires on
])
MIXED = len(sys.argv) > 2 and sys.argv[2] == 'mixed'
if MIXED:
    # 80-column text in rows 20-23: aux = even columns 'A'.., main = odd '0'..
    rows = [0x650, 0x6D0, 0x750, 0x7D0]
    for r, a in enumerate(rows):
        code += bytes([0x8D, 0x05, 0xC0,          # RAMWRT on (aux)
                       0xA2, 39,                 # LDX #39
                       0xA9, 0xC1 + r,           # LDA #'A'+r
                       0x9D, a & 0xFF, a >> 8,   # STA a,X
                       0xCA, 0x10, 0xFA,         # DEX / BPL
                       0x8D, 0x04, 0xC0,         # RAMWRT off (main)
                       0xA2, 39,
                       0xA9, 0xB0 + r,           # LDA #'0'+r
                       0x9D, a & 0xFF, a >> 8,
                       0xCA, 0x10, 0xFA])
    code += bytes([0xAD, 0x53, 0xC0])            # LDA $C053  mixed
code += bytes([0x4C, 0x00, 0x00])                # JMP * (patched below)
code = bytearray(code)
here = 0x1E00 + len(code) - 3
code[-2:] = bytes([here & 0xFF, here >> 8])
body = bytearray(0x4200)
body[0:len(code)] = code
body[0x200:0x2200] = main
body[0x2200:0x4200] = aux
out = sys.argv[1] if len(sys.argv) > 1 else "dhgr.bin"
open(out, "wb").write(bytes([0x00, 0x1E, len(body) & 0xFF, len(body) >> 8]) + body)
print(out, len(body) + 4, "bytes")

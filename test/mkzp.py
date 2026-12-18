#!/usr/bin/env python3
"""Zero page / stack banking check for A2's //e (ALTZP vs RAMRD / RAMWRT).

    mkzp.py OUT.bin       then: A2 -c OUT.bin or A2 -e OUT.bin

A DOS 3.3 binary at $0800 (copied to aux memory too, for RAMRD) that prints PASS, or FAIL and the letter of the
first failing test, at the top left of the text screen (only NMOS opcodes).
Pages 0-1 belong to the ALTZP bank whatever RAMRD / RAMWRT say: zero page
and stack instructions, absolute addresses $0000-$01FF, ($zp),Y pointers
and JMP ($00xx) all follow ALTZP. The tests run twice: as they come, then
after 10 quick RAMWRT flips (A2's lazy RAMWRT mode).

  A  main / aux zero page hold their own bytes (ALTZP off / on)
  B  absolute $0080 reads and writes the ALTZP bank's byte
  C  RAMRD on (reads from aux) does not move the zero page: ALTZP off
     still reads main's, ALTZP on aux's - by zero page and absolute
  D  RAMWRT on does not move zero page writes
  E  ($zp),Y takes its pointer from the ALTZP bank's zero page
  F  the stack follows ALTZP: PHA with ALTZP on, the byte is in aux $01xx
     only; PLA after flipping back gets it
  G  JMP ($0080) takes its pointer from the ALTZP bank
  H  code in the zero page (JSR $00A0) runs from the ALTZP bank's zero
     page, with RAMRD off and on
  I  the PC wrapping from $FFFF to $0000 lands in the ALTZP bank's zero
     page (ALTZP on: the aux one)
  J  code at the end of the stack page runs on into page 2 of the memory
     RAMRD shows (ALTZP on, RAMRD off)
  K  the same with ALTZP off, RAMRD on
  L  JMP ($01FF): low byte from the ALTZP bank, high byte from $0200 of
     the memory RAMRD shows (65C02) or the ALTZP bank's $0100 (NMOS)
The second run (lazy mode) is M-X.

GPL v3+ (part of A2).
"""
import sys

ORG = 0x0800
code = bytearray()
labels, fixups = {}, []
def b(*xs): code.extend(xs)
def here(): return ORG + len(code)
def L(name): labels[name] = here()
def ab(op, lab):
    b(op); fixups.append((len(code), lab, 'abs')); b(0, 0)

BNE = 0xD0
test_no = [0]
def test(letter=None):
    test_no[0] += 1
    b(0xA9, 0xC0 + test_no[0], 0x8D, 0xF0, 0x03)                  # LDA #'A'.. / STA $03F0
def fail_if(op):
    b(op ^ 0x20, 3); ab(0x4C, 'fail')
def wr(a): b(0x8D, a & 0xFF, a >> 8)
def rd(a): b(0xAD, a & 0xFF, a >> 8)
def acc(v): b(0xC9, v); fail_if(BNE)
ZOFF, ZON, RDOFF, RDON, WROFF, WRON = 0xC008, 0xC009, 0xC002, 0xC003, 0xC004, 0xC005
def zp_set(v): b(0xA9, v, 0x85, 0x80)                 # LDA #v / STA $80
def zp_is(v): b(0xA5, 0x80); acc(v)                   # LDA $80
def abs_is(v): rd(0x0080); acc(v)

def tests():
    # A
    test(); wr(ZOFF); zp_set(0x11); wr(ZON); zp_set(0x22); zp_is(0x22)
    wr(ZOFF); zp_is(0x11)
    # B
    test(); abs_is(0x11); wr(ZON); abs_is(0x22)
    b(0xA9, 0x23); wr(0x0080); zp_is(0x23); wr(ZOFF); zp_is(0x11); abs_is(0x11)
    # C
    test(); wr(RDON); zp_is(0x11); abs_is(0x11); wr(ZON); zp_is(0x23); abs_is(0x23)
    wr(ZOFF); zp_is(0x11); wr(RDOFF)
    # D
    test(); wr(WRON); zp_set(0x12); b(0xA9, 0x13); wr(0x0081); wr(WROFF)
    zp_is(0x12); rd(0x0081); acc(0x13); wr(ZON); zp_is(0x23); wr(ZOFF)
    # E: main $82/$83 -> $0300, aux $82/$83 -> $0310; $0300 = $55, $0310 = $66
    test(); b(0xA9, 0x55); wr(0x0300); b(0xA9, 0x66); wr(0x0310)
    b(0xA9, 0x00, 0x85, 0x82, 0xA9, 0x03, 0x85, 0x83)            # main ptr
    wr(ZON); b(0xA9, 0x10, 0x85, 0x82, 0xA9, 0x03, 0x85, 0x83)   # aux ptr
    b(0xA0, 0x00, 0xB1, 0x82); acc(0x66)
    wr(RDON); wr(RDOFF)                                          # (a remap)
    wr(ZOFF); b(0xA0, 0x00, 0xB1, 0x82); acc(0x55)
    # F: the stack
    test(); b(0xBA, 0x86, 0x84)                                  # TSX / STX $84 (main)
    wr(ZON); b(0x86, 0x84)                                       # aux $84 = same S
    b(0xA9, 0x77, 0x48)                                          # PHA $77 (aux stack)
    wr(ZOFF); b(0xA6, 0x84, 0xBD, 0x00, 0x01); b(0xC9, 0x77); b(0xF0, 3); ab(0x4C, 'f2')
    ab(0x4C, 'fail')                                             # main $0100+S must not be $77
    L('f2'); wr(ZON); b(0xA6, 0x84, 0xBD, 0x00, 0x01); acc(0x77) # aux $0100+S is
    b(0x68); acc(0x77); wr(ZOFF)                                 # PLA in aux
    # G: JMP ($0080): main -> 'gm', aux -> 'ga'
    test(); b(0xA9, 0)                                           # (patched below)
    pm = len(code); b(0xA9, 0x00, 0x85, 0x80, 0xA9, 0x00, 0x85, 0x81)
    wr(ZON)
    pa = len(code); b(0xA9, 0x00, 0x85, 0x80, 0xA9, 0x00, 0x85, 0x81)
    b(0x6C, 0x80, 0x00)                                          # JMP ($0080)
    ab(0x4C, 'fail')
    ga = here(); wr(ZOFF); b(0x6C, 0x80, 0x00); ab(0x4C, 'fail')
    gm = here()
    code[pm + 1], code[pm + 5] = gm & 0xFF, gm >> 8
    code[pa + 1], code[pa + 5] = ga & 0xFF, ga >> 8
    # H: code in the zero page runs from the ALTZP bank's, RAMRD or not
    test(); wr(ZOFF); b(0xA9, 0xA9, 0x85, 0xA0, 0xA9, 0x5A, 0x85, 0xA1, 0xA9, 0x60, 0x85, 0xA2)
    wr(ZON); b(0xA9, 0xA9, 0x85, 0xA0, 0xA9, 0xA5, 0x85, 0xA1, 0xA9, 0x60, 0x85, 0xA2)
    b(0x20, 0xA0, 0x00); acc(0xA5)                               # JSR $00A0: aux's
    wr(RDON); b(0x20, 0xA0, 0x00); acc(0xA5); wr(RDOFF)
    wr(ZOFF); b(0x20, 0xA0, 0x00); acc(0x5A)                     # main's
    wr(RDON); b(0x20, 0xA0, 0x00); acc(0x5A); wr(RDOFF)
    # I: the PC wrapping from $FFFF to $0000 lands in the ALTZP bank's
    #    zero page (Airheart): main $00 = BRK, aux $00 = RTS; aux language
    #    card bank 2: $FFFD LDA #$33 / $FFFF NOP
    test(); b(0xA9, 0x00, 0x85, 0x00)                            # main $00 = BRK
    wr(ZON); b(0xA9, 0x60, 0x85, 0x00)                           # aux $00 = RTS
    rd(0xC083); rd(0xC083)
    b(0xA9, 0xA9); wr(0xFFFD); b(0xA9, 0x33); wr(0xFFFE); b(0xA9, 0xEA); wr(0xFFFF)
    b(0xA9, 0x00, 0x20, 0xFD, 0xFF); acc(0x33)                   # JSR $FFFD
    rd(0xC082); wr(ZOFF)
    # J: code at the end of the stack page runs on into page 2 of the
    #    memory RAMRD shows. ALTZP on, RAMRD off: aux $01FC LDA #$5C / NOP /
    #    NOP, then main $0200 (RTS; aux $0200 = BRK)
    test(); b(0xBA, 0x86, 0x85)                                  # TSX / STX $85 (main)
    b(0xA9, 0x60); wr(0x0200); wr(WRON); b(0xA9, 0x00); wr(0x0200); wr(WROFF)
    wr(ZON); b(0xA2, 0x80, 0x9A)                                 # LDX #$80 / TXS (aux stack)
    for i, v in enumerate((0xA9, 0x5C, 0xEA, 0xEA)): b(0xA9, v); wr(0x01FC + i)
    b(0xA9, 0x00, 0x20, 0xFC, 0x01); acc(0x5C)                   # JSR $01FC
    wr(ZOFF); b(0xA6, 0x85, 0x9A)                                # LDX $85 / TXS
    # K: the same the other way: ALTZP off, RAMRD on: main $01FC, then
    #    aux $0200 (RTS; main $0200 = BRK)
    test(); b(0xA9, 0x00); wr(0x0200); wr(WRON); b(0xA9, 0x60); wr(0x0200); wr(WROFF)
    b(0xA2, 0x80, 0x9A)
    for i, v in enumerate((0xA9, 0x6D, 0xEA, 0xEA)): b(0xA9, v); wr(0x01FC + i)
    wr(RDON); b(0xA9, 0x00, 0x20, 0xFC, 0x01); acc(0x6D); wr(RDOFF)
    b(0xA6, 0x85, 0x9A)
    # L: JMP ($01FF): the low byte from the ALTZP bank's $01FF, the high
    #    byte from $0200 of the memory RAMRD shows (65C02), or from the
    #    ALTZP bank's $0100 (NMOS: the page wrap bug). ALTZP on, RAMRD off;
    #    aux $0200 = $00 would lead astray
    test(); wr(ZON); b(0xA2, 0x80, 0x9A)
    pl = len(code); b(0xA9, 0x00); wr(0x01FF)                    # low (patched)
    ph = len(code); b(0xA9, 0x00); wr(0x0100); wr(0x0200)        # high: aux $0100, main $0200
    wr(WRON); b(0xA9, 0x00); wr(0x0200); wr(WROFF)               # aux $0200
    b(0x6C, 0xFF, 0x01)
    ab(0x4C, 'fail')
    jt = here(); code[pl + 1], code[ph + 1] = jt & 0xFF, jt >> 8
    wr(ZOFF); b(0xA6, 0x85, 0x9A)

b(0xD8, 0x78)
# RAMRD on fetches the program from aux memory too: copy it there first
# (pages $08-$0F, RAMWRT on: reads main, writes aux)
wr(WRON)
b(0xA0, 0x00)
for pg in range(0x08, 0x10):
    b(0xB9, 0x00, pg, 0x99, 0x00, pg)                # LDA $pg00,Y / STA $pg00,Y
b(0xC8, 0xD0, (256 - (2 + 6 * 8 + 1 + 2) + 2) & 0xFF)  # INY / BNE back to the LDAs
wr(WROFF)
tests()
# lazy mode: 10 quick RAMWRT flips, then the same again
for _ in range(10):
    wr(WRON); wr(WROFF)
tests()
L('pass')
for i, ch in enumerate(b'PASS '):
    b(0xA9, ch | 0x80); wr(0x400 + i)
L('stop'); ab(0x4C, 'stop')
L('fail'); wr(ZOFF); wr(RDOFF); wr(WROFF)
for i, ch in enumerate(b'FAIL '):
    b(0xA9, ch | 0x80); wr(0x400 + i)
rd(0x03F0); wr(0x405)
L('stop2'); ab(0x4C, 'stop2')

for pos, lab, kind in fixups:
    a = labels[lab]
    code[pos], code[pos + 1] = a & 0xFF, a >> 8
out = sys.argv[1] if len(sys.argv) > 1 else 'zp.bin'
open(out, 'wb').write(bytes([ORG & 0xFF, ORG >> 8, len(code) & 0xFF, len(code) >> 8]) + code)
print(out, len(code), 'bytes,', test_no[0], 'tests')

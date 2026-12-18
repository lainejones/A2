#!/usr/bin/env python3
"""Language card / ALTZP / RamWorks check for A2 (written for b1bcf5b, the
language card without copying).

    mklc.py OUT.bin       then: A2 -p OUT.bin, A2 -e OUT.bin or A2 -c OUT.bin

A DOS 3.3 binary at $0800 that prints PASS, or FAIL and the letter of the
first failing test, at the top left of the text screen. Only NMOS opcodes.
On a ][+ the //e tests (F-I) are skipped.

  A  bank 2 write / read ($C083 twice)
  B  bank 1 write / read ($C08B twice), bank 2 kept
  C  the 8K at $E000 is shared by both banks (written from either)
  D  a switch run from the card: the next instruction comes from the other
     bank at the next address (bank 2 $D100 switches to bank 1; one read
     of $C08B is enough for that, so a second one would already be
     fetched from bank 1)
  E  the PC wraps from $FFFF to $0000 (from bank 2 and from bank 1)
  F  //e ALTZP: the aux card has its own banks
  G  //e JSR into the card with ALTZP on / off runs the aux / main code
  H  //e ALTZP switched by code running in the card
  I  //e RamWorks ($C073): banks 1-3 each have their own aux card,
     bank 1 sees the 8K of its RamWorks bank, bank 0 is as before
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
def br(op, lab):
    b(op); fixups.append((len(code), lab, 'rel')); b(0)

BNE, BEQ = 0xD0, 0xF0
test_no = [0]
def test():
    test_no[0] += 1
    b(0xA9, 0xC0 + test_no[0], 0x85, 0xFF)       # LDA #'A'.. / STA $FF
def fail_if(op):
    b(op ^ 0x20, 3); ab(0x4C, 'fail')
def rd(a): b(0xAD, a & 0xFF, a >> 8)             # LDA abs
def wr(a): b(0x8D, a & 0xFF, a >> 8)             # STA abs
def poke(a, *vals):                              # LDA #v / STA a+i
    for i, v in enumerate(vals):
        b(0xA9, v); wr(a + i)
def expect(a, v):                                # LDA a / CMP #v / fail if not
    rd(a); b(0xC9, v); fail_if(BNE)
def bank2(): rd(0xC083); rd(0xC083)              # read + write bank 2
def bank1(): rd(0xC08B); rd(0xC08B)              # read + write bank 1
def rom(): rd(0xC082)                            # read ROM, no writes
def jsr(a): b(0x20, a & 0xFF, a >> 8)
def acc(v): b(0xC9, v); fail_if(BNE)             # A must be v

b(0xD8, 0x78)                                    # CLD, SEI
# A
test(); bank2(); poke(0xD000, 0xA2); expect(0xD000, 0xA2)
# B
test(); bank1(); poke(0xD000, 0xB1); expect(0xD000, 0xB1)
bank2(); expect(0xD000, 0xA2)
# C
test(); bank2(); poke(0xE000, 0xE8); bank1(); expect(0xE000, 0xE8)
poke(0xE001, 0xE9); bank2(); expect(0xE001, 0xE9); expect(0xE000, 0xE8)
# D: bank 2 $D100: LDA $C08B (one read switches the read bank), then
#    bank 1 $D103: LDA #$11 / RTS (bank 2 $D103 would give $22)
test(); bank2(); poke(0xD100, 0xAD, 0x8B, 0xC0, 0xA9, 0x22, 0x60)
bank1(); poke(0xD103, 0xA9, 0x11, 0x60)
bank2(); jsr(0xD100); acc(0x11)
expect(0xD000, 0xB1)                             # bank 1 is read now
# E: $FFFD: LDA #$33, $FFFF: NOP, wraps to $0000: RTS
test(); b(0xA9, 0x60, 0x85, 0x00)                # zero page $00 = RTS
bank2(); poke(0xFFFD, 0xA9, 0x33, 0xEA); b(0xA9, 0); jsr(0xFFFD); acc(0x33)
bank1(); b(0xA9, 0); jsr(0xFFFD); acc(0x33)       # bank 1's image (8K copy)
rom()
# //e?  ROM $FBB3 = $06 on a //e, $EA on a ][+
rd(0xFBB3); b(0xC9, 0x06)
b(0xF0, 3); ab(0x4C, 'pass')                     # not a //e: done
# F
test(); bank2(); wr(0xC009); bank2(); poke(0xD000, 0xC3); expect(0xD000, 0xC3)
wr(0xC008); expect(0xD000, 0xA2)                 # main bank 2 again
wr(0xC009); expect(0xD000, 0xC3)
# G: $D200 aux: LDA #$44 / RTS, main: LDA #$55 / RTS
test(); poke(0xD200, 0xA9, 0x44, 0x60)           # (ALTZP on, aux bank 2)
jsr(0xD200); acc(0x44)
wr(0xC008); poke(0xD200, 0xA9, 0x55, 0x60); jsr(0xD200); acc(0x55)
wr(0xC009); jsr(0xD200); acc(0x44)
# H: main $D300: STA $C009, aux $D303: LDA #$66 / STA $C008, main $D308: RTS
test(); poke(0xD303, 0xA9, 0x66, 0x8D, 0x08, 0xC0)   # (aux)
wr(0xC008); poke(0xD300, 0x8D, 0x09, 0xC0, 0xA9, 0x77, 0xEA, 0xEA, 0xEA, 0x60)
b(0xA9, 0); jsr(0xD300); acc(0x66)
expect(0xD000, 0xA2)                             # ALTZP is off again
# I: RamWorks banks 1-3 (ALTZP on)
test(); wr(0xC009)
for r in (1, 2, 3):
    b(0xA9, r); wr(0xC073)
    bank2(); poke(0xD000, 0x50 + r); poke(0xE000, 0x60 + r)
    bank1(); poke(0xD000, 0x70 + r)
for r in (1, 2, 3):
    b(0xA9, r); wr(0xC073)
    bank2(); expect(0xD000, 0x50 + r); expect(0xE000, 0x60 + r)
    bank1(); expect(0xD000, 0x70 + r); expect(0xE000, 0x60 + r)
b(0xA9, 0); wr(0xC073)
bank2(); expect(0xD000, 0xC3)                    # bank 0's aux card as in F
wr(0xC008); expect(0xD000, 0xA2)
# all passed
L('pass'); rom()
for i, ch in enumerate(b'PASS '):
    b(0xA9, ch | 0x80); wr(0x400 + i)
L('stop'); ab(0x4C, 'stop')
L('fail'); wr(0xC008); b(0xA9, 0); wr(0xC073); rom()
for i, ch in enumerate(b'FAIL '):
    b(0xA9, ch | 0x80); wr(0x400 + i)
b(0xA5, 0xFF); wr(0x405)
L('stop2'); ab(0x4C, 'stop2')

for pos, lab, kind in fixups:
    a = labels[lab]
    if kind == 'abs':
        code[pos], code[pos + 1] = a & 0xFF, a >> 8
    else:
        d = a - (ORG + pos + 1)
        assert -128 <= d < 128, (lab, d)
        code[pos] = d & 0xFF

out = sys.argv[1] if len(sys.argv) > 1 else 'lc.bin'
open(out, 'wb').write(bytes([ORG & 0xFF, ORG >> 8, len(code) & 0xFF, len(code) >> 8]) + code)
print(out, len(code), 'bytes,', test_no[0], 'tests')

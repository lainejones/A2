#!/usr/bin/env python3
"""Build src/MouseFw.i: A2's own ROM for the mouse card in slot 4 ($C400).

ID bytes and the entry table that AppleMouse II software looks for, plus
short 6502 routines that move bytes between the screen holes and the card
registers at $C0C0-$C0CF (see src/Mouse.s).  Run from the repo root:
    python tools/mousefw.py
"""
import os

IO = 0xC0C0
XL, YL, XH, YH, ST, MD = 0x47C, 0x4FC, 0x57C, 0x5FC, 0x77C, 0x7FC   # slot 4 screen holes

code = bytearray(256)


def put(o, bs):
    code[o:o + len(bs)] = bytes(bs)
    return o + len(bs)


def lda(a):
    return [0xAD, a & 255, a >> 8]


def sta(a):
    return [0x8D, a & 255, a >> 8]



def asm(o, items):
    """bytes, ('lbl', name) and ('br', opcode, name) with relative fix-up"""
    labels, fix, start = {}, [], o
    for it in items:
        if isinstance(it, tuple) and it[0] == 'lbl':
            labels[it[1]] = o
        elif isinstance(it, tuple):
            code[o] = it[1]
            fix.append((o + 1, it[2]))
            o += 2
        else:
            o = put(o, it)
    for at, name in fix:
        d = labels[name] - (at + 1)
        assert -128 <= d <= 127
        code[at] = d & 255
    return o


CLC_RTS = [0x18, 0x60]

# $C400: BIT $FF58 / BVS $C420 / SEC / BCC $C420 / CLV / BVC $C420 / $01 $20
# gives the ID bytes $C405 = $38, $C407 = $18, $C40B = $01, $C40C = $20.
put(0x00, [0x2C, 0x58, 0xFF, 0x70, 0x1B, 0x38, 0x90, 0x18, 0xB8, 0x50, 0x15, 0x01, 0x20])
p = 0x20
# PR#4 / IN#4.  All three entries arrive here: V set = first call ($C400),
# else carry set = input ($C405), clear = output ($C407).  The first call
# moves whichever hook points at $C400 on to its own entry.
#   output: CHR$(1) switches the mouse on, CHR$(0) off (card register 13)
#   input:  "+XXXXX,+YYYYY,+BB" and Return, read from register 6 and put
#           straight into the input buffer, so nothing is echoed
p = asm(p, [
    ('br', 0x50, 'noinit'),             # BVC
    [0x48],                             # PHA
    [0xA5, 0x37, 0xC9, 0xC4], ('br', 0xD0, 'i1'),   # LDA CSWH, CMP #$C4, BNE
    [0xA5, 0x36], ('br', 0xD0, 'i1'),               # LDA CSWL, BNE
    [0xA9, 0x07, 0x85, 0x36],                       # LDA #$07, STA CSWL
    ('lbl', 'i1'),
    [0xA5, 0x39, 0xC9, 0xC4], ('br', 0xD0, 'i2'),   # LDA KSWH ...
    [0xA5, 0x38], ('br', 0xD0, 'i2'),
    [0xA9, 0x05, 0x85, 0x38],                       # LDA #$05, STA KSWL
    [0x68, 0x38], ('br', 0xB0, 'input'),            # PLA, SEC, BCS
    ('lbl', 'i2'),
    [0x68, 0x18],                                   # PLA, CLC
    ('lbl', 'noinit'),
    ('br', 0xB0, 'input'),                          # BCS
    sta(IO + 13) + [0x60],                          # output: STA $C0CD, RTS
    ('lbl', 'input'),
    [0x91, 0x28, 0xA2, 0x00],                       # STA (BASL),Y (cursor off), LDX #0
    ('lbl', 'line'),                                # the whole answer goes into the
    lda(IO + 6) + [0x9D, 0x00, 0x02, 0xC9, 0x8D],   #   input buffer: LDA $C0C6, STA $0200,X,
    ('br', 0xF0, 'got'), [0xE8], ('br', 0xD0, 'line'),   # CMP #$8D, BEQ, INX, BNE
    ('lbl', 'got'), [0x60],                         # RTS with A = Return, X = length
])
# Pascal 1.1 entries (X = IORESULT, 0 = fine):
#   init: mouse off;  write: as PR#4 output (CHR$(1) on, CHR$(0) off);
#   read: the next character of the same "+XXXXX,+YYYYY,+BB" Return line as
#   IN#4, bit 7 off;  status: always ready (carry set).
# (Tight for space: shared tails, and SETMOUSE's error exit is pstat's SEC.)
pinit = p
setm = None
p = asm(p, [
    [0xA9, 0x00],                                   # init: LDA #0 -> mouse off, then as write
    ('lbl', 'pwrite'), sta(IO + 13),                # write: STA $C0CD
    ('lbl', 'ok'), [0xA2, 0x00, 0x60],              # LDX #0, RTS
    ('lbl', 'pread'), lda(IO + 6) + [0x29, 0x7F],   # read: LDA $C0C6, AND #$7F
    ('br', 0x10, 'ok'),                             #   BPL (always)
    ('lbl', 'setm'),                                # SETMOUSE: A = mode, C set if > $0F
    [0xC9, 0x10], ('br', 0xB0, 'pstat'),            #   CMP #$10, BCS
    sta(IO + 9) + sta(MD) + CLC_RTS,
    ('lbl', 'pstat'), [0x38], ('br', 0xB0, 'ok'),   # status: SEC, BCS ok
])
pwrite, pread = pinit + 2, pinit + 8
setm = pread + 7
pstat = setm + 12
serve = p                                               # SERVEMOUSE: C clear if the mouse interrupted
p = put(p, lda(IO + 5) + sta(ST) + [0x29, 0x0E, 0x18, 0xD0, 0x01, 0x38, 0x60])
clear = p                                               # CLEARMOUSE: position 0, then as READMOUSE
p = put(p, sta(IO + 10))
read = p                                                # READMOUSE
p = put(p, sta(IO + 6) + lda(IO + 0) + sta(XL) + lda(IO + 1) + sta(YL) + lda(IO + 2) + sta(XH)
        + lda(IO + 3) + sta(YH) + lda(IO + 4) + sta(ST) + CLC_RTS)
pos = p                                                 # POSMOUSE
p = put(p, lda(XL) + sta(IO + 0) + lda(YL) + sta(IO + 1) + lda(XH) + sta(IO + 2) + lda(YH) + sta(IO + 3)
        + sta(IO + 7) + CLC_RTS)
clamp = p                                               # CLAMPMOUSE: A = 0 X, 1 Y; limits in the slot 0 holes
p = put(p, [0xA8] + lda(0x478) + sta(IO + 0) + lda(0x4F8) + sta(IO + 1) + lda(0x578) + sta(IO + 2)
        + lda(0x5F8) + sta(IO + 3) + [0x8C, (IO + 8) & 255, 0xC0] + CLC_RTS)
home = p                                                # HOMEMOUSE
p = put(p, sta(IO + 11) + CLC_RTS)
nop = home + 3                                          # the spare entries: CLC, RTS
init = p                                                # INITMOUSE
p = put(p, sta(IO + 12) + [0xA9, 0x00] + sta(MD) + sta(ST) + CLC_RTS)
assert p <= 0xFB, hex(p)

put(0x0D, [pinit, pread, pwrite, pstat])
code[0x11] = 0
put(0x12, [setm, serve, read, clear, pos, clamp, home, init] + [nop] * 6)
code[0xFB] = 0xD6

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src', 'MouseFw.i')
with open(out, 'w', newline='\n') as f:
    f.write("* Mouse card firmware, $C400-$C4FF (built by tools/mousefw.py)\n")
    for i in range(0, 256, 16):
        f.write("\tdc.b\t" + ",".join("$%02x" % b for b in code[i:i + 16]) + "\n")

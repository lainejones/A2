#!/usr/bin/env python3
"""Build src/CardFw.i: A2's own slot ROMs for the clock, printer and serial
cards (see src/Cards.s).  Run from the repo root:  python tools/cardfw.py
"""
import os


class Rom:
    def __init__(self):
        self.code = bytearray(256)

    def put(self, o, bs):
        self.code[o:o + len(bs)] = bytes(bs)
        return o + len(bs)

    def asm(self, o, items):
        """bytes, ('lbl', name) and ('br', opcode, name) with relative fix-up"""
        labels, fix = {}, []
        for it in items:
            if isinstance(it, tuple) and it[0] == 'lbl':
                labels[it[1]] = o
            elif isinstance(it, tuple):
                self.code[o] = it[1]
                fix.append((o + 1, it[2]))
                o += 2
            else:
                o = self.put(o, it)
        for at, name in fix:
            d = labels[name] - (at + 1)
            assert -128 <= d <= 127
            self.code[at] = d & 255
        self.labels = labels
        return o


def lda(a):
    return [0xAD, a & 255, a >> 8]


def sta(a):
    return [0x8D, a & 255, a >> 8]


def line_to_buffer(io):
    """LDX #0 / LDA io / STA $0200,X / CMP #$8D / BEQ +3 / INX / BNE loop / RTS"""
    return [0xA2, 0x00] + lda(io) + [0x9D, 0x00, 0x02, 0xC9, 0x8D, 0xF0, 0x03, 0xE8, 0xD0, 0xF3, 0x60]


def clock(slot):
    """Thunderclock-compatible for ProDOS: ID bytes $08 $28 $58 $70 at 0/2/4/6,
    read entry $Cn08 (the time line into the input buffer), write $Cn0B."""
    r, io = Rom(), 0xC080 + slot * 16
    r.put(0x00, [0x08, 0x78, 0x28, 0x2C, 0x58, 0xFF, 0x70, 0x07])    # PHP SEI PLP BIT $FF58 BVS $Cn0F
    r.put(0x08, [0x38, 0xB0, 0x01, 0x18])                            # $Cn08 SEC BCS $Cn0C / $Cn0B CLC
    r.put(0x0C, [0xB0, 0x03, 0x60, 0x60, 0xEA])                      # BCS $Cn11 / RTS (write) / RTS (PR#) / NOP
    r.put(0x11, line_to_buffer(io))
    return r.code


def char_card(slot, cls, io_out, io_in=None, strip=False):
    """Pascal 1.1 style character card: $Cn00 / $Cn05 / $Cn07 BASIC entries,
    Pascal init / read / write / status at ($Cn0D..$Cn10).  Output characters
    go to io_out; input (if any) comes from io_in, with bit 7 of io_in + 1
    saying a character waits.  strip: PR# output is sent with bit 7 off."""
    r, page = Rom(), 0xC0 + slot
    r.put(0x00, [0x2C, 0x58, 0xFF, 0x70, 0x1B, 0x38, 0x90, 0x18, 0xB8, 0x50, 0x15, 0x01, cls])
    if io_in:       # STA (BASL),Y (cursor off); wait for a character; LDA, ORA #$80, RTS
        inp = [[0x91, 0x28], ('lbl', 'wait'), lda(io_in + 1), ('br', 0x10, 'wait'), lda(io_in) + [0x09, 0x80, 0x60]]
    else:
        inp = [[0x60]]
    p = r.asm(0x20, [
        ('br', 0x50, 'noinit'),                         # BVC
        [0x48],                                         # PHA
        [0xA5, 0x37, 0xC9, page], ('br', 0xD0, 'i1'),   # CSW points here: on to the output entry
        [0xA5, 0x36], ('br', 0xD0, 'i1'),
        [0xA9, 0x07, 0x85, 0x36],
        ('lbl', 'i1'),
        [0xA5, 0x39, 0xC9, page], ('br', 0xD0, 'i2'),   # KSW points here: on to the input entry
        [0xA5, 0x38], ('br', 0xD0, 'i2'),
        [0xA9, 0x05, 0x85, 0x38],
        [0x68, 0x38], ('br', 0xB0, 'input'),
        ('lbl', 'i2'),
        [0x68, 0x18],
        ('lbl', 'noinit'),
        ('br', 0xB0, 'input'),
        ([0x48, 0x29, 0x7F] + sta(io_out) + [0x68, 0x60]) if strip    # output: PHA, AND #$7F, STA io, PLA, RTS
        else (sta(io_out) + [0x60]),                    #   or STA io, RTS (A, X, Y kept)
        ('lbl', 'input'),
    ] + inp + [
        ('lbl', 'pinit'), [0xA2, 0x00, 0x60],           # Pascal init: LDX #0
        ('lbl', 'pwrite'), sta(io_out) + [0xA2, 0x00, 0x60],
        ('lbl', 'pread'), (lda(io_in) + [0xA2, 0x00, 0x60]) if io_in else [0xA2, 0x03, 0x60],
        ('lbl', 'pstat'), [0x38, 0xA2, 0x00, 0x60],     # status: ready
    ])
    assert p <= 0x100
    r.put(0x0D, [r.labels['pinit'], r.labels['pread'], r.labels['pwrite'], r.labels['pstat']])
    return r.code


out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src', 'CardFw.i')
with open(out, 'w', newline='\n') as f:
    f.write("* Slot ROMs of the clock, printer and serial cards (built by tools/cardfw.py)\n")
    for name, code in (('ClockFw', clock(5)), ('PrinterFw', char_card(1, 0x10, 0xC090)),
                       ('SerialFw', char_card(2, 0x31, 0xC0A8, 0xC0AE, strip=True))):
        f.write(name + ":\n")
        for i in range(0, 256, 16):
            f.write("\tdc.b\t" + ",".join("$%02x" % b for b in code[i:i + 16]) + "\n")

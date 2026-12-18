#!/usr/bin/env python3
"""Build test/_Apple.Rom: a 12 KB ($D000-$FFFF) stand-in for the Apple II ROM.

Our own code, so it can ship and be used in automated tests without Apple's ROM.
On reset it clears the text screen, prints a banner, runs a 6502 self-test
(BCD add, SBC borrow, stack, JSR/RTS, the JMP ($xxFF) page-wrap bug, then the
undocumented NMOS opcodes LAX SAX DCP ISC SLO RLA SRE RRA ANC ALR ARR AXS,
multi-byte NOPs and SBC $EB), shows PASS or FAIL <letter> (A = test 1), then
echoes typed keys on line 5 with a spinner in the corner. B boots the disk
in drive 1 through the disk ROM at $C600 (A2 has a built-in one).

    python3 mktestrom.py [outfile]
"""
import sys

BASE = 0xD000
rom = bytearray([0xEA] * 0x3000)          # NOPs everywhere

def line(n):                               # Apple II text line address
    return 0x400 + (n % 8) * 0x80 + (n // 8) * 0x28

# mnemonic -> (opcode, operand bytes); 'r' = relative branch
OPS = {
    'CLD': (0xD8, 0), 'SED': (0xF8, 0), 'CLC': (0x18, 0), 'SEC': (0x38, 0),
    'TXS': (0x9A, 0), 'INY': (0xC8, 0), 'INX': (0xE8, 0), 'PHA': (0x48, 0),
    'PLA': (0x68, 0), 'RTS': (0x60, 0), 'TAX': (0xAA, 0),
    'LDA#': (0xA9, 1), 'LDX#': (0xA2, 1), 'LDY#': (0xA0, 1), 'ADC#': (0x69, 1),
    'SBC#': (0xE9, 1), 'CMP#': (0xC9, 1), 'CPX#': (0xE0, 1), 'ORA#': (0x09, 1),
    'LDA': (0xAD, 2), 'STA': (0x8D, 2), 'INC': (0xEE, 2), 'JMP': (0x4C, 2),
    'JSR': (0x20, 2), 'JMPI': (0x6C, 2),
    'LDA,X': (0xBD, 2), 'STA,X': (0x9D, 2), 'STA,Y': (0x99, 2),
    'BNE': (0xD0, 'r'), 'BEQ': (0xF0, 'r'), 'BPL': (0x10, 'r'), 'BCS': (0xB0, 'r'),
    'BCC': (0x90, 'r'), 'BVC': (0x50, 'r'),
    'LDAZ': (0xA5, 1), 'STAZ': (0x85, 1),
}

def assemble(prog, org):
    labels, pc = {}, org
    for item in prog:                       # pass 1: addresses
        if isinstance(item, str):
            labels[item] = pc
        elif item[0] == 'DB':
            pc += len(item[1])
        else:
            n = OPS[item[0]][1]
            pc += 1 + (1 if n == 'r' else n)
    out, pc = bytearray(), org
    val = lambda v: labels[v] if isinstance(v, str) else v
    for item in prog:                       # pass 2: bytes
        if isinstance(item, str):
            continue
        if item[0] == 'DB':
            out += item[1]; pc += len(item[1]); continue
        op, n = OPS[item[0]]
        out.append(op)
        if n == 'r':
            d = val(item[1]) - (pc + 2)
            assert -128 <= d <= 127, item
            out.append(d & 0xFF)
        elif n == 1:
            out.append(val(item[1]) & 0xFF)
        elif n == 2:
            v = val(item[1]); out += bytes([v & 0xFF, v >> 8])
        pc += len(out) - (pc - org)
    return out, labels

def text(s):
    return bytes(ord(c) | 0x80 for c in s) + b'\0'

def printat(lbl, addr):
    """print zero-terminated string lbl at screen address addr (uses A, X)"""
    return [('LDX#', 0), f'p_{lbl}', ('LDA,X', lbl), ('BEQ', f'q_{lbl}'),
            ('STA,X', addr), ('INX',), ('BNE', f'p_{lbl}'), f'q_{lbl}']

def fail(n):
    """FAIL shows the test letter: A = test 1, B = test 2 ..."""
    return [f'fail{n}', ('LDA#', 0xC0 + n), ('STA', line(2) + 26), ('JMP', 'showfail')]

_uid = [0]
def _branch_ok(br, n):
    _uid[0] += 1
    lbl = f'ok{_uid[0]}'
    return [(br, lbl), ('JMP', f'fail{n}'), lbl]

def eq(n):      return _branch_ok('BEQ', n)    # Z must be set
def cset(n):    return _branch_ok('BCS', n)    # C must be set
def cclr(n):    return _branch_ok('BCC', n)    # C must be clear
def vclr(n):    return _branch_ok('BVC', n)    # V must be clear
def a_is(v, n): return [('CMP#', v), *eq(n)]
def x_is(v, n): return [('CPX#', v), *eq(n)]
def z_is(addr, v, n): return [('LDAZ', addr), ('CMP#', v), *eq(n)]
def db(*b):     return ('DB', bytes(b))

# Undocumented NMOS opcodes, tests 6.. (letters F..S). Expected values worked
# out from NMOS 6502 behaviour; each test documents its arithmetic.
UNDOC = [
    # 6 LAX $10: A = X = $5A
    ('LDA#', 0x5A), ('STAZ', 0x10), ('LDA#', 0), ('LDX#', 0),
    db(0xA7, 0x10), *a_is(0x5A, 6), *x_is(0x5A, 6),
    # 7 SAX $11: $F0 & $3C = $30
    ('LDA#', 0xF0), ('LDX#', 0x3C), db(0x87, 0x11), *z_is(0x11, 0x30, 7),
    # 8 DCP $12: $05 -> $04, CMP A=$04 -> Z, C set
    ('LDA#', 5), ('STAZ', 0x12), ('LDA#', 4), db(0xC7, 0x12),
    *eq(8), *cset(8), *z_is(0x12, 4, 8),
    # 9 ISC $13: $0F -> $10, A = $20 - $10 = $10, C set
    ('LDA#', 0x0F), ('STAZ', 0x13), ('SEC',), ('LDA#', 0x20), db(0xE7, 0x13),
    *cset(9), *a_is(0x10, 9), *z_is(0x13, 0x10, 9),
    # 10 SLO $14: $81 << 1 = $02, C set, A = $02 | $02
    ('LDA#', 0x81), ('STAZ', 0x14), ('LDA#', 2), db(0x07, 0x14),
    *cset(10), *a_is(2, 10), *z_is(0x14, 2, 10),
    # 11 RLA $15: ROL $80 with C=1 -> $01, C set, A = $FF & $01
    ('LDA#', 0x80), ('STAZ', 0x15), ('SEC',), ('LDA#', 0xFF), db(0x27, 0x15),
    *cset(11), *a_is(1, 11), *z_is(0x15, 1, 11),
    # 12 SRE $16: $03 >> 1 = $01, C set, A = $F0 ^ $01
    ('LDA#', 3), ('STAZ', 0x16), ('LDA#', 0xF0), db(0x47, 0x16),
    *cset(12), *a_is(0xF1, 12), *z_is(0x16, 1, 12),
    # 13 RRA $17: ROR $02 with C=0 -> $01, C=0, A = $10 + $01 + 0
    ('LDA#', 2), ('STAZ', 0x17), ('CLC',), ('LDA#', 0x10), db(0x67, 0x17),
    *cclr(13), *a_is(0x11, 13), *z_is(0x17, 1, 13),
    # 14 ANC #$80: A = $FF & $80, C = N = 1
    ('CLC',), ('LDA#', 0xFF), db(0x0B, 0x80), *cset(14), *a_is(0x80, 14),
    # 15 ALR #$03: ($FF & 3) >> 1 = 1, C set
    ('CLC',), ('LDA#', 0xFF), db(0x4B, 0x03), *cset(15), *a_is(1, 15),
    # 16 ARR #$FF with C=0: ROR $FF -> $7F, C = bit6 = 1, V = b6^b5 = 0
    ('CLC',), ('LDA#', 0xFF), db(0x6B, 0xFF), *vclr(16),
    *cset(16), *a_is(0x7F, 16),
    # 17 AXS #$05: X = ($0F & $FF) - 5 = $0A, C set
    ('CLC',), ('LDA#', 0x0F), ('LDX#', 0xFF), db(0xCB, 0x05),
    *cset(17), *x_is(0x0A, 17),
    # 18 NOPs of every length must not touch A or lose the instruction stream
    ('LDA#', 0x42), db(0x1A), db(0x80, 0xFF), db(0x04, 0x10), db(0x14, 0x10),
    db(0x0C, 0x00, 0x10), db(0x1C, 0x00, 0x10), *a_is(0x42, 18),
    # 19 SBC #$01 via $EB: $10 - 1 = $0F
    ('SEC',), ('LDA#', 0x10), db(0xEB, 0x01), *cset(19), *a_is(0x0F, 19),
]

prog = [
    'reset', ('CLD',), ('LDX#', 0xFF), ('TXS',),
    ('LDA', 0xC051), ('LDA', 0xC054),       # text mode, page 1
    ('LDA#', 0xA0), ('LDY#', 0),
    'cls', ('STA,Y', 0x400), ('STA,Y', 0x500), ('STA,Y', 0x600), ('STA,Y', 0x700),
    ('INY',), ('BNE', 'cls'),
    *printat('banner', line(0)),
    *printat('title', line(2)),
    # T1: BCD 19 + 28 = 47
    ('SED',), ('CLC',), ('LDA#', 0x19), ('ADC#', 0x28), ('CLD',),
    ('CMP#', 0x47), ('BEQ', 't2'), ('JMP', 'fail1'),
    # T2: $50 - $F0 = $60 with borrow (carry clear)
    't2', ('SEC',), ('LDA#', 0x50), ('SBC#', 0xF0), ('BCS', 'fail2j'),
    ('CMP#', 0x60), ('BEQ', 't3'), 'fail2j', ('JMP', 'fail2'),
    # T3: stack
    't3', ('LDA#', 0x5A), ('PHA',), ('LDA#', 0), ('PLA',),
    ('CMP#', 0x5A), ('BEQ', 't4'), ('JMP', 'fail3'),
    # T4: JSR/RTS
    't4', ('LDA#', 0), ('JSR', 'sub77'), ('CMP#', 0x77), ('BEQ', 't5'), ('JMP', 'fail4'),
    # T5: JMP ($02FF) must take its high byte from $0200 (6502 page-wrap bug)
    't5', ('LDA#', 'LO_t5ok'), ('STA', 0x02FF),
    ('LDA#', 'HI_t5ok'), ('STA', 0x0200),
    ('LDA#', 0xE0), ('STA', 0x0300),        # wrong high byte -> $E0xx -> fail5
    ('JMPI', 0x02FF),
    't5ok',
    *UNDOC,
    *printat('pass', line(2) + 21),
    ('JMP', 'keys'),
    'showfail', *printat('failmsg', line(2) + 21),
    # key echo on line 5, spinner top right
    'keys', *printat('prompt', line(4)), ('LDX#', 0),
    'kloop', ('INC', line(0) + 39), ('LDA', 0xC000), ('BPL', 'kloop'),
    ('PHA',), ('STA', 0xC010), ('LDA', 0xC030), ('PLA',), # speaker click per key
    ('CMP#', 0xC2), ('BNE', 'notb'), ('JMP', 0xC600),     # B: boot slot 6
    'notb',
    ('STA,X', line(5)), ('INX',), ('CPX#', 40), ('BNE', 'kloop'),
    ('LDX#', 0), ('JMP', 'kloop'),
    'sub77', ('LDA#', 0x77), ('RTS',),
    *[i for n in range(1, 20) for i in fail(n)],
    'banner', ('DB', text('A2 TEST ROM (NOT APPLE CODE)')),
    'title', ('DB', text('6502 SELF TEST:')),
    'pass', ('DB', text('PASS')),
    'failmsg', ('DB', text('FAIL')),
    'prompt', ('DB', text('TYPE KEYS:')),
]

ORG = 0xF000
# resolve LO_/HI_ pseudo labels with a first assemble, then the real one
_, lab = assemble([i if not (isinstance(i, tuple) and isinstance(i[1] if len(i) > 1 else None, str)
                             and i[1].startswith(('LO_', 'HI_'))) else (i[0], 0) for i in prog], ORG)
fix = lambda i: (i[0], lab[i[1][3:]] & 0xFF) if i[1].startswith('LO_') else (i[0], lab[i[1][3:]] >> 8)
prog = [fix(i) if isinstance(i, tuple) and len(i) > 1 and isinstance(i[1], str)
        and i[1].startswith(('LO_', 'HI_')) else i for i in prog]
code, lab = assemble(prog, ORG)
rom[ORG - BASE:ORG - BASE + len(code)] = code

# a JMP fail5 at $E0xx so the wrong JMP-indirect target lands somewhere sane
lo = lab['t5ok'] & 0xFF
f5 = lab['fail5']
rom[0xE000 + lo - BASE:0xE000 + lo - BASE + 3] = bytes([0x4C, f5 & 0xFF, f5 >> 8])

for vec in (0xFFFA, 0xFFFC, 0xFFFE):        # NMI, RESET, IRQ
    rom[vec - BASE] = lab['reset'] & 0xFF
    rom[vec - BASE + 1] = lab['reset'] >> 8

out = sys.argv[1] if len(sys.argv) > 1 else '_Apple.Rom'
open(out, 'wb').write(rom)
print(f'{out}: {len(rom)} bytes, code ${ORG:04X}-${ORG + len(code) - 1:04X}, reset ${lab["reset"]:04X}')

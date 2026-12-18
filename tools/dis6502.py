#!/usr/bin/env python3
"""Tiny 6502 disassembler (documented NMOS opcodes).

    dis6502.py FILE OFFSET LENGTH LOADADDR      e.g. block 0 of a .po: 0 512 0x800
"""
import sys

MODES = {  # mode: (operand bytes, format)
    'imp': (0, ''), 'acc': (0, 'A'), 'imm': (1, '#${:02X}'), 'zp': (1, '${:02X}'),
    'zpx': (1, '${:02X},X'), 'zpy': (1, '${:02X},Y'), 'izx': (1, '(${:02X},X)'),
    'izy': (1, '(${:02X}),Y'), 'abs': (2, '${:04X}'), 'abx': (2, '${:04X},X'),
    'aby': (2, '${:04X},Y'), 'ind': (2, '(${:04X})'), 'rel': (1, 'rel'),
}
OPS = {}
def op(m, *pairs):
    for code, mode in zip(pairs[::2], pairs[1::2]):
        OPS[code] = (m, mode)
op('ADC', 0x69,'imm',0x65,'zp',0x75,'zpx',0x6D,'abs',0x7D,'abx',0x79,'aby',0x61,'izx',0x71,'izy')
op('AND', 0x29,'imm',0x25,'zp',0x35,'zpx',0x2D,'abs',0x3D,'abx',0x39,'aby',0x21,'izx',0x31,'izy')
op('ASL', 0x0A,'acc',0x06,'zp',0x16,'zpx',0x0E,'abs',0x1E,'abx')
op('BIT', 0x24,'zp',0x2C,'abs')
for m, c in (('BPL',0x10),('BMI',0x30),('BVC',0x50),('BVS',0x70),('BCC',0x90),('BCS',0xB0),('BNE',0xD0),('BEQ',0xF0)):
    op(m, c, 'rel')
op('BRK', 0x00,'imp')
op('CMP', 0xC9,'imm',0xC5,'zp',0xD5,'zpx',0xCD,'abs',0xDD,'abx',0xD9,'aby',0xC1,'izx',0xD1,'izy')
op('CPX', 0xE0,'imm',0xE4,'zp',0xEC,'abs'); op('CPY', 0xC0,'imm',0xC4,'zp',0xCC,'abs')
op('DEC', 0xC6,'zp',0xD6,'zpx',0xCE,'abs',0xDE,'abx')
op('EOR', 0x49,'imm',0x45,'zp',0x55,'zpx',0x4D,'abs',0x5D,'abx',0x59,'aby',0x41,'izx',0x51,'izy')
for m, c in (('CLC',0x18),('SEC',0x38),('CLI',0x58),('SEI',0x78),('CLV',0xB8),('CLD',0xD8),('SED',0xF8),
             ('TAX',0xAA),('TXA',0x8A),('DEX',0xCA),('INX',0xE8),('TAY',0xA8),('TYA',0x98),('DEY',0x88),
             ('INY',0xC8),('TXS',0x9A),('TSX',0xBA),('PHA',0x48),('PLA',0x68),('PHP',0x08),('PLP',0x28),
             ('RTI',0x40),('RTS',0x60),('NOP',0xEA)):
    op(m, c, 'imp')
op('INC', 0xE6,'zp',0xF6,'zpx',0xEE,'abs',0xFE,'abx')
op('JMP', 0x4C,'abs',0x6C,'ind'); op('JSR', 0x20,'abs')
op('LDA', 0xA9,'imm',0xA5,'zp',0xB5,'zpx',0xAD,'abs',0xBD,'abx',0xB9,'aby',0xA1,'izx',0xB1,'izy')
op('LDX', 0xA2,'imm',0xA6,'zp',0xB6,'zpy',0xAE,'abs',0xBE,'aby')
op('LDY', 0xA0,'imm',0xA4,'zp',0xB4,'zpx',0xAC,'abs',0xBC,'abx')
op('LSR', 0x4A,'acc',0x46,'zp',0x56,'zpx',0x4E,'abs',0x5E,'abx')
op('ORA', 0x09,'imm',0x05,'zp',0x15,'zpx',0x0D,'abs',0x1D,'abx',0x19,'aby',0x01,'izx',0x11,'izy')
op('ROL', 0x2A,'acc',0x26,'zp',0x36,'zpx',0x2E,'abs',0x3E,'abx')
op('ROR', 0x6A,'acc',0x66,'zp',0x76,'zpx',0x6E,'abs',0x7E,'abx')
op('SBC', 0xE9,'imm',0xE5,'zp',0xF5,'zpx',0xED,'abs',0xFD,'abx',0xF9,'aby',0xE1,'izx',0xF1,'izy')
op('STA', 0x85,'zp',0x95,'zpx',0x8D,'abs',0x9D,'abx',0x99,'aby',0x81,'izx',0x91,'izy')
op('STX', 0x86,'zp',0x96,'zpy',0x8E,'abs'); op('STY', 0x84,'zp',0x94,'zpx',0x8C,'abs')

def dis(data, base):
    pc, out = 0, []
    while pc < len(data):
        b = data[pc]
        m, mode = OPS.get(b, ('???', 'imp'))
        n, fmt = MODES[mode]
        raw = data[pc:pc + 1 + n]
        if mode == 'rel' and len(raw) == 2:
            d = raw[1] - 256 if raw[1] > 127 else raw[1]
            arg = f'${base + pc + 2 + d:04X}'
        elif n == 1 and len(raw) == 2:
            arg = fmt.format(raw[1])
        elif n == 2 and len(raw) == 3:
            arg = fmt.format(raw[1] | raw[2] << 8)
        else:
            arg = fmt
        out.append(f'{base + pc:04X}  {raw.hex(" "):9} {m} {arg}'.rstrip())
        pc += 1 + n
    return out

if __name__ == '__main__':
    f, off, ln, base = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3], 0), int(sys.argv[4], 0)
    print('\n'.join(dis(open(f, 'rb').read()[off:off + ln], base)))

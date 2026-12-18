#!/usr/bin/env python3
"""One-off: point the undocumented opcodes in InstJmpTblBkUp (AppleII.s) at
the Undoc.s handlers. The table is stored $80-$FF first, then $00-$7F.
JAM opcodes ($x2 except $82/$C2/$E2) stay UND00."""
import re, sys

# names exactly as the URMW macro makes them: name + row digit + col digit
UNDOC = {}
for name, even, odd in (('SLO', 0, 1), ('RLA', 2, 3), ('SRE', 4, 5),
                        ('RRA', 6, 7), ('DCP', 0xC, 0xD), ('ISC', 0xE, 0xF)):
    for row, cols in ((even, (3, 7, 0xF)), (odd, (3, 7, 0xB, 0xF))):
        for c in cols:
            UNDOC[row * 16 + c] = f'{name}{row:X}{c:X}'
for op in (0xA3, 0xA7, 0xAF, 0xB3, 0xB7, 0xBF):
    UNDOC[op] = f'LAX{op:02X}'
for op in (0x83, 0x87, 0x8F, 0x97):
    UNDOC[op] = f'SAX{op:02X}'
UNDOC.update({0x0B: 'ANC0B', 0x2B: 'ANC0B', 0x4B: 'ALR4B', 0x6B: 'ARR6B',
              0xCB: 'AXSCB', 0xEB: 'SBCE9', 0x8B: 'XAA8B', 0xAB: 'LXAAB',
              0x9C: 'SHY9C', 0x9E: 'SHX9E', 0x9F: 'AHX9F', 0x93: 'AHX93',
              0x9B: 'TAS9B', 0xBB: 'LASBB', 0x0C: 'NOPABS'})
for op in (0x1A, 0x3A, 0x5A, 0x7A, 0xDA, 0xFA):
    UNDOC[op] = 'NOPEA'
for op in (0x80, 0x82, 0x89, 0xC2, 0xE2):
    UNDOC[op] = 'NOPIMM'
for op in (0x04, 0x44, 0x64):
    UNDOC[op] = 'NOPZP'
for op in (0x14, 0x34, 0x54, 0x74, 0xD4, 0xF4):
    UNDOC[op] = 'NOPZPX'
for op in (0x1C, 0x3C, 0x5C, 0x7C, 0xDC, 0xFC):
    UNDOC[op] = 'NOPABX'

path = sys.argv[1]
src = open(path, encoding='ascii').read().split('\n')
start = src.index('InstJmpTblBkUp') + 1
rows = [i for i in range(start, start + 34) if src[i].lstrip().startswith('dc.l')][:32]
assert len(rows) == 32
changed = 0
for r, li in enumerate(rows):
    m = re.match(r'(\s*dc\.l\s+)([^;]*?)(\s*(;.*)?)$', src[li])
    names = [n.strip() for n in m.group(2).split(',')]
    assert len(names) == 8, src[li]
    base = (0x80 + r * 8) if r < 16 else (r - 16) * 8
    for k in range(8):
        op = base + k
        if names[k] == 'UND00' and op in UNDOC:
            names[k] = UNDOC[op]
            changed += 1
        elif names[k] != 'UND00' and op in UNDOC:
            sys.exit(f'opcode ${op:02X} is {names[k]}, expected UND00')
    src[li] = m.group(1) + ','.join(names) + (m.group(3) or '')
left = []
for r, li in enumerate(rows):
    base = (0x80 + r * 8) if r < 16 else (r - 16) * 8
    for k, n in enumerate(re.match(r'\s*dc\.l\s+([^;]*)', src[li]).group(1).split(',')):
        if n.strip() == 'UND00':
            left.append(f'{base + k:02X}')
open(path, 'w', encoding='ascii', newline='\n').write('\n'.join(src))
print(f'{changed} opcodes patched; still UND00: {" ".join(sorted(left))}')

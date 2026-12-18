#!/usr/bin/env python3
"""Build src/BootFw.i: A2's own boot page for the Disk II in slot 6 ($C600).

    python tools/bootfw.py        (from the repo root)

Written from the published description of the 16-sector disk format and of
what boot disks expect of the controller's ROM; it uses A2's own ports, so
it is not a copy of the ROM and would not run on a real card. GPL v3+.

A2's ports (src/AppleII.s):
  $C02A read   the next whole disk byte
  $C029 read   the next two disk bytes, joined as "4 and 4" data
  $C028 read   the next disk byte, as its 6-bit value
  $C028 write  0-$22: the head goes to that track; $90: the table disk byte
               -> value is put at $036C (= $02D6 + byte), where programs
               expect the ROM to have left it

What programs rely on:
  $C601 $C603 $C605 $C607 = $20 $00 $03 $3C and $C6FF = 0: a 16-sector
    Disk II (the autostart ROM, ProDOS). The opcodes between are the usual
    ones, as some programs compare all eight bytes.
  $C65C: read sector $3D of track $41 to ($26), X = slot * 16; count $27
    and $3D up; more while $3D is below the byte at $0800, then JMP $0801
    with X = slot * 16, Y = 0 and the carry set.
  $C65E: the same with one byte (P) on the stack already; some loaders do
    the CLC and PHP of $C65C / $C65D themselves.
  $C663-$C6EA: the ProDOS boot block copies these bytes to $09F7, changes
    seven of them ($C666's to $F4) and enters the copy at its first byte,
    carry clear, with one byte (P) on the stack. An older one copies
    $C65E-$C6EA to $09F2 and enters there. Wanted is sector $3D of track $41 at ($26), then RTS with
    the carry clear and X = slot * 16; or, if the head is over another
    track, $40 = that track and JMP $09BC (its seek). So all the
    copy has to hold is the way to a JMP to a routine of ours; the changed
    byte of $C666 tells the older copy from the ROM itself.
  $2B = slot * 16. $3C, $40 and $0300-$0355 are work space.
"""
import os, sys

NIB, FOUR, SIX = 0xC02A, 0xC029, 0xC028
PTR, SLOT, TMP, SEC, TRK, WANT = 0x26, 0x2B, 0x3C, 0x3D, 0x40, 0x41
TWOS = 0x0300
OPS = {                                  # (mnemonic, mode): opcode
    ('LDA', '#'): 0xA9, ('LDA', 'z'): 0xA5, ('LDA', 'a'): 0xAD, ('LDA', 'ax'): 0xBD,
    ('LDA', 'iy'): 0xB1, ('STA', 'z'): 0x85, ('STA', 'a'): 0x8D, ('STA', 'ax'): 0x9D,
    ('STA', 'iy'): 0x91, ('STY', 'z'): 0x84, ('STY', 'a'): 0x8C, ('PHP', ''): 0x08, ('LDX', '#'): 0xA2, ('LDX', 'z'): 0xA6, ('STX', 'z'): 0x86,
    ('LDY', '#'): 0xA0, ('CMP', '#'): 0xC9, ('CMP', 'z'): 0xC5, ('CMP', 'a'): 0xCD,
    ('CPX', '#'): 0xE0, ('EOR', 'a'): 0x4D, ('AND', '#'): 0x29, ('ORA', 'z'): 0x05,
    ('INC', 'z'): 0xE6, ('LSR', 'ax'): 0x5E, ('JMP', 'a'): 0x4C, ('JSR', 'a'): 0x20,
    ('BNE', 'r'): 0xD0, ('BEQ', 'r'): 0xF0, ('BPL', 'r'): 0x10, ('BMI', 'r'): 0x30,
    ('BCC', 'r'): 0x90, ('BCS', 'r'): 0xB0, ('EOR', 'z'): 0x45,
    ('CLC', ''): 0x18, ('SEC', ''): 0x38, ('PLP', ''): 0x28,
    ('ASL', ''): 0x0A, ('LSR', ''): 0x4A, ('INX', ''): 0xE8, ('INY', ''): 0xC8,
    ('DEX', ''): 0xCA, ('TXA', ''): 0x8A, ('RTS', ''): 0x60,
}
SIZE = {'': 0, '#': 1, 'z': 1, 'iy': 1, 'r': 1, 'a': 2, 'ax': 2}

PAGE = [
    # ---- start: $C600
    ('LDX', '#', 0x20), ('LDY', '#', 0x00), ('LDX', '#', 0x03), ('STX', 'z', TMP),   # the ID bytes
    ('LDX', '#', 8),
    'title', ('LDA', 'ax', 'name'), ('STA', 'ax', 0x040F), ('DEX', ''), ('BPL', 'r', 'title'),
    ('LDA', '#', 0x60), ('STA', 'z', SLOT),
    ('LDA', 'a', 0xC0EA), ('LDA', 'a', 0xC0E9),          # drive 1, motor on
    ('LDA', 'a', 0xC0EE),                                # read mode
    ('LDA', '#', 0x90), ('STA', 'a', SIX),               # the table at $036C
    ('LDA', '#', 0x08), ('STA', 'z', PTR + 1),           # track 0, sector 0 to $0800
    ('STY', 'a', SIX),                                   # Y = 0: head to track 0
    ('STY', 'z', PTR), ('STY', 'z', WANT), ('STY', 'z', SEC),
    ('JMP', 'a', 'read'),
    # ---- the next field: past $D5 $AA, A = the third byte
    'field', ('LDA', 'a', NIB),
    'again', ('CMP', '#', 0xD5), ('BNE', 'r', 'field'),
    ('LDA', 'a', NIB), ('CMP', '#', 0xAA), ('BNE', 'r', 'again'),
    ('LDA', 'a', NIB), ('RTS', ''),
    'name', bytes(0x80 | c for c in b'    A2   '),
    # ---- for the ProDOS boot block
    'prodos', ('PLP', ''), ('JSR', 'a', 'sector'), ('LDX', 'z', SLOT), ('BCS', 'r', 'seek'), ('RTS', ''),
    'seek', ('JMP', 'a', 0x09BC),
    0x5C,
    # ---- $C65C: sectors from $3D on, then start them
    'read', ('CLC', ''), ('PHP', ''),
    0x5E, ('BCC', 'r', 'which'),                         # (a loader, or the older ProDOS copy)
    0x63, ('BCC', 'r', 'pro'),                           # (the ProDOS copy)
    'which', ('LDY', '#', 0x00), ('BEQ', 'r', 'load'),   # $F4 in the older copy
    'pro', ('JMP', 'a', 'prodos'),
    'load', ('PLP', ''),
    'retry', ('JSR', 'a', 'sector'), ('BCS', 'r', 'retry'),
    ('INC', 'z', PTR + 1), ('INC', 'z', SEC), ('LDX', 'z', SLOT),
    ('LDA', 'z', SEC), ('CMP', 'a', 0x0800), ('BCC', 'r', 'read'), ('JMP', 'a', 0x0801),
    # ---- sector $3D of track $41 to ($26); carry set: other track ($40)
    'sector', ('JSR', 'a', 'field'), ('CMP', '#', 0x96), ('BNE', 'r', 'sector'),
    ('LDA', 'a', FOUR),                                  # volume: any
    ('LDA', 'a', FOUR), ('STA', 'z', TRK), ('EOR', 'z', WANT), ('SEC', ''), ('BNE', 'r', 'ret'),
    ('LDA', 'a', FOUR), ('CMP', 'z', SEC), ('BNE', 'r', 'sector'),
    ('JSR', 'a', 'field'), ('CMP', '#', 0xAD), ('BNE', 'r', 'sector'),
    # 86 values with the low two bits of three bytes each (n, n+86, n+172);
    # then 256 with the high six. Each is XORed with the one before.
    ('LDX', '#', 0), ('TXA', ''),
    'low', ('EOR', 'a', SIX), ('STA', 'ax', TWOS), ('INX', ''), ('CPX', '#', 86), ('BNE', 'r', 'low'),
    ('LDY', '#', 0),
    'high', ('EOR', 'a', SIX), ('STA', 'iy', PTR), ('INY', ''), ('BNE', 'r', 'high'),
    ('EOR', 'a', SIX), ('BNE', 'r', 'sector'),           # checksum
    # the two bits of a pair are stored the wrong way round: swap all pairs
    ('LDX', '#', 85),
    'swap', ('LDA', 'ax', TWOS), ('AND', '#', 0x15), ('ASL', ''), ('STA', 'z', TMP),
    ('LDA', 'ax', TWOS), ('AND', '#', 0x2A), ('LSR', ''), ('ORA', 'z', TMP),
    ('STA', 'ax', TWOS), ('DEX', ''), ('BPL', 'r', 'swap'),
    # byte = six bits and the lowest pair; the next 86 bytes take the next pair
    'group', ('LDX', '#', 0),
    'byte', ('LDA', 'ax', TWOS), ('AND', '#', 3), ('STA', 'z', TMP),
    ('LDA', 'iy', PTR), ('ASL', ''), ('ASL', ''), ('ORA', 'z', TMP), ('STA', 'iy', PTR),
    ('LSR', 'ax', TWOS), ('LSR', 'ax', TWOS),
    ('INY', ''), ('BEQ', 'r', 'done'), ('INX', ''), ('CPX', '#', 86),
    ('BNE', 'r', 'byte'), ('BEQ', 'r', 'group'),
    'done', ('CLC', ''),
    'ret', ('RTS', ''),
]

def build():
    labels = {}
    for final in (False, True):
        code = bytearray()
        for it in PAGE:
            if isinstance(it, str): labels[it] = 0xC600 + len(code)
            elif isinstance(it, int):
                assert len(code) <= it, 'no room before $C6%02X' % it
                code += bytes(it - len(code))
            elif isinstance(it, bytes): code += it
            else:
                op, mode = it[0], it[1]
                code.append(OPS[op, mode])
                if not SIZE[mode]: continue
                v = it[2] if not isinstance(it[2], str) else labels.get(it[2], 0xC600)
                if mode == 'r':
                    v -= 0xC600 + len(code) + 1
                    assert not final or -128 <= v <= 127, it
                    v &= 255
                code += v.to_bytes(SIZE[mode], 'little') if mode != 'r' else bytes([v])
    assert len(code) <= 255, 'page full: %d' % len(code)
    return bytes(code) + bytes(256 - len(code)), len(code)

def check(page, tries=40):
    """run the page on a small 6502 model with made-up sectors on a track"""
    import random
    rnd = random.Random(1)
    ops = {v: k for k, v in OPS.items()}
    for t in range(tries):
        pro = t % 2                              # odd: one sector, as the ProDOS block asks
        here = 5 if t % 8 == 7 else 0            # the track the head is over
        want = 1 + t // 2 % 16                   # sectors to load
        secs = [bytes([want] + [rnd.randrange(256) for _ in range(255)])] + \
               [bytes(rnd.randrange(256) for _ in range(256)) for _ in range(15)]
        order = list(range(16)); rnd.shuffle(order)
        track = []                               # ('m', byte) / ('4', value) / ('6', value)
        for s in order:
            track += [('m', x) for x in (0xFF, 0xD5, 0xD5, 0xAA, 0x96)]
            track += [('4', 254), ('4', here), ('4', s), ('4', 254 ^ s)] + [('m', x) for x in (0xDE, 0xAA, 0xFF)]
            low = [0] * 86                       # format: pairs of bytes n, n+86, n+172, bits swapped
            for i, v in enumerate(secs[s]):
                low[i % 86] |= ((v & 1) << 1 | (v >> 1) & 1) << (2 * (i // 86))
            vals, last = low + [v >> 2 for v in secs[s]], 0
            track += [('m', x) for x in (0xD5, 0xAA, 0xAD)]
            for v in vals + [0]:
                track.append(('6', v ^ last)); last = v
        pos, mem = rnd.randrange(16) * (len(track) // 16), bytearray(65536)
        mem[0xC600:0xC700] = page
        a = x = y = c = z = neg = 0; pc = 0xC600; st = []; n = 0
        if pro:
            first = 0x5E if t % 4 == 3 else 0x63             # as the two boot blocks do it
            mem[0x994 + first:0x994 + 0xEB] = page[first:0xEB]
            for o, v in zip((0x08, 0x1E, 0x24, 0x3F, 0x45, 0x47, 0x76), (0xF4, 0xD7, 0xD1, 0xB6, 0x4B, 0xB4, 0xAC)):
                mem[0x9F2 + o] = v
            pc = 0x994 + first; st = [0x09AD, 'P']; mem[SLOT] = 0x60; mem[PTR + 1] = 0x0C; mem[SEC] = want - 1
        elif t % 4 == 2:                         # a loader's own entry at $C65E
            pc = 0xC65E; st = ['P']; mem[SLOT] = 0x60; mem[PTR + 1] = 8; mem[0x0800] = want
        while pc not in (0x0801, 0x09AD, 0x09BC):
            n += 1; assert n < 3000000, 'never got to $0801'
            assert 0xC600 <= pc < 0xC700 or pro and 0x9F2 <= pc < 0xA7F, hex(pc)
            op, mode = ops[mem[pc]]; arg = mem[pc + 1] | mem[pc + 2] << 8; pc += 1 + SIZE[mode]
            ad = {'z': arg & 255, 'a': arg, 'ax': arg + x,
                  'iy': (mem[arg & 255] | mem[(arg & 255) + 1] << 8) + y}.get(mode)
            def rd():
                nonlocal pos
                if mode == '#': return arg & 255
                if ad in (NIB, FOUR, SIX):
                    k, v = track[pos]; pos = (pos + 1) % len(track)
                    return v if k == {NIB: 'm', FOUR: '4', SIX: '6'}[ad] else (v | 0x80 if ad == NIB else v)
                return 0 if 0xC000 <= ad < 0xC600 else mem[ad]
            r = None
            if op == 'LDA': a = r = rd()
            elif op == 'LDX': x = r = rd()
            elif op == 'LDY': y = r = rd()
            elif op == 'STA': mem[ad] = a
            elif op == 'STX': mem[ad] = x
            elif op in ('CMP', 'CPX'): q = a if op == 'CMP' else x; v = rd(); c = q >= v; r = (q - v) & 255
            elif op == 'EOR': a = r = a ^ rd()
            elif op == 'AND': a = r = a & rd()
            elif op == 'ORA': a = r = a | rd()
            elif op == 'INC': mem[ad] = r = (mem[ad] + 1) & 255
            elif op == 'LSR' and ad is not None: c = mem[ad] & 1; mem[ad] = r = mem[ad] >> 1
            elif op == 'LSR': c = a & 1; a = r = a >> 1
            elif op == 'ASL': c = a >> 7; a = r = a * 2 & 255
            elif op == 'INX': x = r = (x + 1) & 255
            elif op == 'INY': y = r = (y + 1) & 255
            elif op == 'DEX': x = r = (x - 1) & 255
            elif op == 'TXA': a = r = x
            elif op == 'JMP': pc = arg
            elif op == 'JSR': st.append(pc); pc = arg
            elif op == 'RTS': pc = st.pop(); assert pc != 'P'
            elif op == 'PLP': assert st.pop() == 'P'
            elif op == 'PHP': st.append('P')
            elif op == 'STY': mem[ad] = y
            elif op == 'CLC': c = 0
            elif op == 'SEC': c = 1
            elif {'BNE': not z, 'BEQ': z, 'BPL': not neg, 'BMI': neg, 'BCC': not c, 'BCS': c}[op]:
                pc += (arg & 255) - 256 * (arg >> 7 & 1)
            if r is not None: z, neg = r == 0, r > 127
        if pro and here:
            assert (pc, x, mem[TRK], st) == (0x09BC, 0x60, here, [0x09AD]), 'wrong track'
            continue
        if pro:
            assert (pc, x, bool(c), mem[TRK], st) == (0x09AD, 0x60, False, 0, []), 'ProDOS return'
            assert mem[0xC00:0xD00] == secs[want - 1], 'wrong data (ProDOS)'
            continue
        assert mem[0x800:0x800 + 256 * want] == b''.join(secs[:want]), 'wrong data'
        assert (x, y, bool(c), mem[SLOT], mem[SEC], mem[PTR + 1], st) == (0x60, 0, True, 0x60, want, 8 + want, [])
    print('checked: %d made-up tracks, all three entries' % tries)

def main():
    page, used = build()
    assert page[1:8:2] == bytes([0x20, 0, 3, 0x3C]) and page[0x66] == 0 and page[255] == 0
    check(page)
    out = ["* A2's boot page for slot 6, $C600-$C6FF (built by tools/bootfw.py, GPL v3+)\n", 'MyDiskRom:\n']
    for i in range(0, 256, 16):
        out.append('\tdc.b\t' + ','.join('$%02X' % b for b in page[i:i + 16]) + '\n')
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    open(os.path.join(root, 'src', 'BootFw.i'), 'w', newline='\n').writelines(out)
    if len(sys.argv) > 1: open(sys.argv[1], 'wb').write(page)
    print('src/BootFw.i: %d bytes used' % used)

if __name__ == '__main__':
    main()

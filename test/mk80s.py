#!/usr/bin/env python3
"""80STORE + HIRES banking check for A2's //e (PAGE2 vs RAMRD, lazy mode).

    mk80s.py OUT.bin       then: A2 -c OUT.bin or A2 -e OUT.bin

A DOS 3.3 binary at $0800 (copied to aux memory too, for RAMRD) that prints
PASS, or FAIL and the letter of the first failing test, at the top left of
the text screen. With 80STORE and HIRES on, $0400 and $2000-$3FFF follow
PAGE2 whatever RAMRD says; $6000 follows RAMRD. Main and aux hold their own
markers ($0400 $33/$44, $2000 $11/$22, $2001 $10/$20, $6000 $55/$66).

  A  PAGE1, RAMRD off: main's markers
  B  RAMRD on: $6000 aux, $2000 / $0400 still main's
  C  PAGE2: aux's $2000 / $0400, also with RAMRD on and after RAMRD flips
  D  a write with PAGE2 on goes to aux $2001 only, read back both ways
  E  PAGE2 / RAMRD flipped in turn, then read
  F  code in the pages: JSR $2010 and an RTS to $2010 with RAMRD on run
     main's routine (PAGE1)
  G  the same with PAGE2: aux's routine
The tests run twice: as they come, then in A2's lazy mode (after quick
RAMWRT / RAMRD flips: the 80STORE pages are exchanged when read, v1.0) as
H-N.

GPL v3+ (part of A2).
"""
import sys
ORG=0x0800; code=bytearray(); labels={}; fix=[]
def b(*x): code.extend(x)
def here(): return ORG+len(code)
def L(n): labels[n]=here()
def ab(op,lab): b(op); fix.append((len(code),lab)); b(0,0)
tn=[0]
def test():
    tn[0]+=1; b(0xA9,0xC0+tn[0],0x8D,0xF0,0x03)
def wr(a): b(0x8D,a&0xFF,a>>8)
def rd(a): b(0xAD,a&0xFF,a>>8)
def isv(a,v): rd(a); b(0xC9,v,0xF0,3); ab(0x4C,'fail')
def put(a,v): b(0xA9,v); wr(a)
S80ON,S80OFF,RDOFF,RDON,WROFF,WRON=0xC001,0xC000,0xC002,0xC003,0xC004,0xC005
P1,P2,GR,HIR,FULL=0xC054,0xC055,0xC050,0xC057,0xC052
b(0xD8,0x78)
# copy program pages $08-$0F to aux (RAMRD on fetches code from aux)
wr(WRON); b(0xA0,0x00)
for pg in range(0x08,0x10): b(0xB9,0,pg,0x99,0,pg)
b(0xC8,0xD0,(256-(2+6*8+1+2)+2)&0xFF); wr(WROFF)
# markers: main/aux $0400 $2000 $2001, $6000
wr(S80OFF)
put(0x0400,0x33); put(0x2000,0x11); put(0x2001,0x10); put(0x6000,0x55)
for i,v in enumerate((0xA9,0x31,0x60)): put(0x2010+i,v)       # main $2010: LDA #$31 / RTS
wr(WRON); put(0x0400,0x44); put(0x2000,0x22); put(0x2001,0x20); put(0x6000,0x66)
for i,v in enumerate((0xA9,0x32,0x60)): put(0x2010+i,v)       # aux $2010: LDA #$32 / RTS
wr(WROFF)
rd(GR); rd(FULL); rd(HIR); rd(P1); wr(S80ON)
def body():
    test(); isv(0x2000,0x11); isv(0x0400,0x33); isv(0x6000,0x55)
    test(); wr(RDON); isv(0x6000,0x66); isv(0x2000,0x11); isv(0x0400,0x33); wr(RDOFF); isv(0x2000,0x11)
    test(); rd(P2); isv(0x2000,0x22); isv(0x0400,0x44); wr(RDON); isv(0x2000,0x22); isv(0x6000,0x66)
    wr(RDOFF); isv(0x2000,0x22); wr(RDON); wr(RDOFF); wr(RDON); isv(0x0400,0x44); wr(RDOFF); rd(P1)
    test(); rd(P2); put(0x2001,0x77); rd(P1); isv(0x2001,0x10); wr(RDON); isv(0x2001,0x10); rd(P2)
    isv(0x2001,0x77); wr(RDOFF); isv(0x2001,0x77); rd(P1); put(0x2001,0x10); rd(P2); put(0x2001,0x20); rd(P1)
    test(); wr(RDON); rd(P2); wr(RDOFF); wr(RDON); isv(0x2000,0x22); rd(P1); wr(RDOFF); isv(0x2000,0x11)
    wr(RDON); wr(RDOFF); isv(0x6000,0x55)
    # code in the pages: JSR $2010 / RTS to $2010 with RAMRD flipped
    test(); wr(RDON); b(0xA9,0x00,0x20,0x10,0x20,0xC9,0x31,0xF0,3); ab(0x4C,'fail')
    b(0xA9,0x00); ab(0x20,'viarts'); b(0xC9,0x31,0xF0,3); ab(0x4C,'fail'); wr(RDOFF)
    test(); rd(P2); wr(RDON); b(0xA9,0x00,0x20,0x10,0x20,0xC9,0x32,0xF0,3); ab(0x4C,'fail')
    wr(RDOFF); b(0xA9,0x00); ab(0x20,'viarts'); b(0xC9,0x32,0xF0,3); ab(0x4C,'fail'); rd(P1)
body()
for _ in range(10): wr(WRON); wr(WROFF)          # lazy mode
for _ in range(10): wr(RDON); wr(RDOFF)
body()
L('pass'); wr(S80OFF); rd(0xC051)
for i,ch in enumerate(b'PASS '): b(0xA9,ch|0x80); wr(0x400+i)
L('st'); ab(0x4C,'st')
L('fail'); wr(RDOFF); wr(WROFF); wr(S80OFF); rd(P1); rd(0xC051)
for i,ch in enumerate(b'FAIL '): b(0xA9,ch|0x80); wr(0x400+i)
rd(0x03F0); wr(0x405)
L('st2'); ab(0x4C,'st2')
L('viarts'); b(0xA9,0x20,0x48,0xA9,0x0F,0x48,0x60)            # push $200F, RTS -> $2010
for pos,lab in fix: a=labels[lab]; code[pos]=a&0xFF; code[pos+1]=a>>8
open(sys.argv[1],'wb').write(bytes([ORG&0xFF,ORG>>8,len(code)&0xFF,len(code)>>8])+code)
print(len(code),'bytes',tn[0],'tests')

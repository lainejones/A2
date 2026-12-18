*-------------------------------------------------------------------------*
* Undoc.s - undocumented NMOS 6502 opcodes (v1.0)
*
* Up to v1.3 every undocumented opcode went to UND00 (stop with a message).
* The Apple ][+ has an NMOS 6502, and some programs (mostly copy protection
* and later demos/games) use these. Same conventions as AppleII.s:
*   entry: PCount -> opcode+2, d1.b = first operand byte, d0 high word = 0
*   MEM_xxx macros build the effective address in d0
*   flags via STAT_xx from the 68k CCR
* The JAM/KIL opcodes ($x2) still stop through UND00, as the real CPU hangs.
* Unstable ones (XAA, LXA, SHA/SHX/SHY/TAS) use the common "magic $EE" /
* "& (H+1)" behaviour.
*-------------------------------------------------------------------------*

	SECTION	APPLEII,CODE
	CNOP	0,4

* Safe memory read for the helpers below (i/o aware). d0 = addr -> d0.b = byte
UGetB:	GETBYTE
	rts

*------------------ read-modify-write families (7 address modes) ---------*
* \1 = name, \2 = even row digit, \3 = odd row digit.  e.g. URMW SLO,0,1
URMW	MACRO
\1\23:	MEM_PreIndx				;xxx ($06,X)
	addq.l	#8,Cycles
	bra	\1_go
\1\27:	MEM_ZP					;xxx $06
	addq.l	#5,Cycles
	bra	\1_go
\1\2F:	MEM_Abs					;xxx $1234
	addq.l	#6,Cycles
	bra	\1_go
\1\33:	MEM_PostIndx				;xxx ($06),Y
	addq.l	#8,Cycles
	bra	\1_go
\1\37:	MEM_ZPIndxX				;xxx $06,X
	addq.l	#6,Cycles
	bra	\1_go
\1\3B:	MEM_AbsIndxY				;xxx $1234,Y
	addq.l	#7,Cycles
	bra	\1_go
\1\3F:	MEM_AbsIndxX				;xxx $1234,X
	addq.l	#7,Cycles
	bra	\1_go
	ENDM

	URMW	SLO,0,1
	URMW	RLA,2,3
	URMW	SRE,4,5
	URMW	RRA,6,7
	URMW	DCP,C,D
	URMW	ISC,E,F

	CNOP	0,4
SLO_go:	move.w	d0,-(sp)			;SLO: ASL mem, ORA mem
	bsr	UGetB
	move.b	d0,d1
	lsl.b	#1,d1
	scs.b	StatusCV			;C = bit 7 out
	or.b	d1,AReg
	STAT_SZ
	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

	CNOP	0,4
RLA_go:	move.w	d0,-(sp)			;RLA: ROL mem, AND mem
	bsr	UGetB
	move.b	d0,d1
	lsr.b	#C_BIT+1,StatusCV		;X = C
	roxl.b	#1,d1
	scs.b	StatusCV
	and.b	d1,AReg
	STAT_SZ
	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

	CNOP	0,4
SRE_go:	move.w	d0,-(sp)			;SRE: LSR mem, EOR mem
	bsr	UGetB
	move.b	d0,d1
	lsr.b	#1,d1
	scs.b	StatusCV
	eor.b	d1,AReg
	STAT_SZ
	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

	CNOP	0,4
RRA_go:	move.w	d0,-(sp)			;RRA: ROR mem, ADC mem
	bsr	UGetB
	move.b	d0,d1
	lsr.b	#C_BIT+1,StatusCV		;X = C
	roxr.b	#1,d1
	scs.b	StatusCV			;new C feeds the ADC
	btst.l	#D_BIT,StatusSZ
	bne.b	.bcd
	lsr.b	#8,StatusCV			;X = C, Z set (addx only clears Z)
	addx.b	d1,AReg
	STAT_SVZC
	bra.b	.st
.bcd	lsr.b	#8,StatusCV
	abcd.b	d1,AReg
	STAT_SZC
.st	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

	CNOP	0,4
DCP_go:	move.w	d0,-(sp)			;DCP: DEC mem, CMP mem
	bsr	UGetB
	move.b	d0,d1
	subq.b	#1,d1
	cmp.b	d1,AReg
	STAT_SZiC
	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

	CNOP	0,4
ISC_go:	move.w	d0,-(sp)			;ISC: INC mem, SBC mem
	bsr	UGetB
	move.b	d0,d1
	addq.b	#1,d1
	eor.b	#C_HEX,StatusCV			;6502 C is "not borrow"
	btst.l	#D_BIT,StatusSZ
	bne.b	.bcd
	lsr.b	#8,StatusCV
	subx.b	d1,AReg
	STAT_SVZiC
	bra.b	.st
.bcd	lsr.b	#8,StatusCV
	sbcd.b	d1,AReg
	STAT_SZiC
.st	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

*-------------------------- LAX / SAX ------------------------------------*
LAXA3:	MEM_PreIndx				;LAX ($06,X)
	addq.l	#6,Cycles
	bra	LAX_go
LAXA7:	MEM_ZP					;LAX $06
	addq.l	#3,Cycles
	bra	LAX_go
LAXAF:	MEM_Abs					;LAX $1234
	addq.l	#4,Cycles
	bra	LAX_go
LAXB3:	MEM_PostIndx				;LAX ($06),Y
	addq.l	#5,Cycles
	bra	LAX_go
LAXB7:	MEM_ZPIndxY				;LAX $06,Y
	addq.l	#4,Cycles
	bra	LAX_go
LAXBF:	MEM_AbsIndxY				;LAX $1234,Y
	addq.l	#4,Cycles				;(falls through)
LAX_go:	bsr	UGetB				;A = X = mem
	move.b	d0,XReg
	move.b	d0,AReg
	STAT_SZ
	DOCYCLE

SAX83:	MEM_PreIndx				;SAX ($06,X)
	addq.l	#6,Cycles
	bra	SAX_go
SAX87:	MEM_ZP					;SAX $06
	addq.l	#3,Cycles
	bra	SAX_go
SAX8F:	MEM_Abs					;SAX $1234
	addq.l	#4,Cycles
	bra	SAX_go
SAX97:	MEM_ZPIndxY				;SAX $06,Y
	addq.l	#4,Cycles				;(falls through)
SAX_go:	move.b	AReg,d1				;mem = A & X, no flags
	and.b	XReg,d1
	PUTBYTE_DOCYCLE

*-------------------------- immediate ops --------------------------------*
	CNOP	0,4
ANC0B:	addq.l	#2,Cycles			;ANC #imm ($0B, $2B): AND, C = N
	and.b	d1,AReg
	STAT_SZ
	smi.b	StatusCV
	DOCYCLE

	CNOP	0,4
ALR4B:	addq.l	#2,Cycles			;ALR #imm: AND, LSR A
	and.b	d1,AReg
	lsr.b	#1,AReg
	STAT_SZC
	DOCYCLE

	CNOP	0,4
ARR6B:	addq.l	#2,Cycles			;ARR #imm: AND, ROR A
	and.b	d1,AReg				;  C = bit 6, V = bit 6 ^ bit 5
	lsr.b	#C_BIT+1,StatusCV		;X = C
	roxr.b	#1,AReg
	STAT_SZ
	btst	#6,AReg
	sne.b	StatusCV			;C (V lives in bit 8, untouched)
	move.b	AReg,d1
	add.b	d1,d1				;bit 5 -> bit 6
	eor.b	AReg,d1
	btst	#6,d1
	beq.b	.nov
	bset.l	#V_BIT,StatusCV
	DOCYCLE
.nov	bclr.l	#V_BIT,StatusCV
	DOCYCLE

	CNOP	0,4
AXSCB:	addq.l	#2,Cycles			;AXS #imm: X = (A & X) - imm, C/Z/N like CMP
	move.b	AReg,d0
	and.b	XReg,d0
	sub.b	d1,d0
	STAT_SZiC
	move.b	d0,XReg
	moveq.l	#0,d0
	DOCYCLE

	CNOP	0,4
XAA8B:	addq.l	#2,Cycles			;XAA #imm (unstable): A = (A|$EE) & X & imm
	or.b	#$ee,AReg
	and.b	XReg,AReg
	and.b	d1,AReg
	STAT_SZ
	DOCYCLE

	CNOP	0,4
LXAAB:	addq.l	#2,Cycles			;LXA #imm (unstable): A = X = (A|$EE) & imm
	or.b	#$ee,AReg
	and.b	d1,AReg
	move.b	AReg,XReg
	STAT_SZ
	DOCYCLE

*-------------------------- NOPs with operands ---------------------------*
	CNOP	0,4
NOPIMM:	addq.l	#2,Cycles			;NOP #imm ($80 $82 $89 $C2 $E2)
	DOCYCLE

	CNOP	0,4
NOPZP:	addq.l	#3,Cycles			;NOP $06 ($04 $44 $64)
	DOCYCLE

	CNOP	0,4
NOPZPX:	addq.l	#4,Cycles			;NOP $06,X ($14 $34 $54 $74 $D4 $F4)
	DOCYCLE

NOPABS:	MEM_Abs					;NOP $1234 ($0C) - still reads (i/o!)
	addq.l	#4,Cycles
	bsr	UGetB
	DOCYCLE

NOPABX:	MEM_AbsIndxX				;NOP $1234,X ($1C $3C $5C $7C $DC $FC)
	addq.l	#4,Cycles
	bsr	UGetB
	DOCYCLE

*-------------------------- unstable stores ------------------------------*
* value & (H+1), H = high byte of the base address (before indexing)

SHY9C:	MEM_AbsIndxX				;SHY $1234,X: mem = Y & (H+1)
	addq.l	#5,Cycles
	move.b	YReg,d1
	move.w	d0,-(sp)
	sub.w	XReg,d0
	bra	SH_go

SHX9E:	MEM_AbsIndxY				;SHX $1234,Y: mem = X & (H+1)
	addq.l	#5,Cycles
	move.b	XReg,d1
	move.w	d0,-(sp)
	sub.w	YReg,d0
	bra	SH_go

AHX9F:	MEM_AbsIndxY				;AHX $1234,Y: mem = A & X & (H+1)
	addq.l	#5,Cycles
	move.b	AReg,d1
	and.b	XReg,d1
	move.w	d0,-(sp)
	sub.w	YReg,d0
	bra	SH_go

AHX93:	MEM_PostIndx				;AHX ($06),Y: mem = A & X & (H+1)
	addq.l	#6,Cycles
	move.b	AReg,d1
	and.b	XReg,d1
	move.w	d0,-(sp)
	sub.w	YReg,d0
	bra	SH_go

TAS9B:	MEM_AbsIndxY				;TAS $1234,Y: S = A & X, mem = S & (H+1)
	addq.l	#5,Cycles
	move.b	AReg,d1
	and.b	XReg,d1
	swap	Stack
	move.b	d1,Stack
	swap	Stack
	move.w	d0,-(sp)
	sub.w	YReg,d0				;(falls through)
SH_go:	lsr.w	#8,d0				;d0 = H
	addq.b	#1,d0
	and.b	d0,d1
	move.w	(sp)+,d0
	PUTBYTE_DOCYCLE

LASBB:	MEM_AbsIndxY				;LAS $1234,Y: A = X = S = mem & S
	addq.l	#4,Cycles
	bsr	UGetB
	swap	Stack
	and.b	Stack,d0
	move.b	d0,Stack
	swap	Stack
	move.b	d0,AReg
	move.b	d0,XReg
	STAT_SZ
	DOCYCLE

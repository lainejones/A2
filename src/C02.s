*-------------------------------------------------------------------------*
* C02.s - 65C02 for the enhanced Apple //e (v1.0, //e step 5)
*
* The enhanced //e (ROM 342-0349-B) has a 65C02. C02Init patches the
* opcode list (InstJmpTblBkUp, stored at opcode XOR $80) before the 6502
* starts, so the //e runs at the same speed as before:
*   new:  BRA, PHX/PHY/PLX/PLY, STZ, TSB/TRB, INC A/DEC A, BIT #/zp,X/abs,X,
*         JMP (abs,X), (zp) addressing for ORA AND EOR ADC STA LDA CMP SBC
*   JMP ($xxFF) reads the high byte from the next page (NMOS bug fixed)
*   BRK clears D
*   every other undefined opcode is a NOP of the 65C02's length (no
*   NMOS undocumented opcodes, no JAMs; no Rockwell bit opcodes - the
*   enhanced //e's 65C02 has none)
* Decimal ADC/SBC: N and Z from the result, one cycle more (STAT_BCD).
* V in decimal mode: BcdVAdc / BcdVSbc (AppleII.s).
* Not done: 65C02 read-modify-write timing (one write, not two).
* Same conventions as AppleII.s: PCount -> opcode+2, d1.b = first operand
* byte, d0 high word = 0 on entry and at DOCYCLE.
*-------------------------------------------------------------------------*

	SECTION	APPLEII,CODE
	CNOP	0,4

MEM_ZPInd	MACRO				;***  LDA ($xx)  ***
	moveq.l	#0,d0
	move.b	d1,d0
	FGETZPW
	ENDM

ZONLY	MACRO				;Z from the CCR into Status, S/V/C kept
	bne.b	.n\@
	bset.l	#Z_BIT,StatusSZ
	bra.b	.e\@
.n\@	bclr.l	#Z_BIT,StatusSZ
.e\@
	ENDM

*------------------------------- C02Init ---------------------------------
C02Init:
	movem.l	d0-d1/a0-a1,-(sp)
	moveq.l	#1,d0				;decimal ADC/SBC: one cycle more
	move.l	d0,BcdCyc
	lea	InstJmpTblBkUp,a0
	moveq.l	#0,d0				;column 3/7/B/F: 1-byte NOPs
.n1	move.b	d0,d1
	and.b	#3,d1
	cmp.b	#3,d1
	bne.b	.n1n
	move.b	d0,d1
	eor.b	#$80,d1
	and.w	#$ff,d1
	move.l	#C02_NOP1,(a0,d1.w*4)
.n1n	addq.w	#1,d0
	cmp.w	#$100,d0
	blo.b	.n1
	lea	C02List,a1
.ls	move.l	(a1)+,d0
	bmi.b	.pairs
	eor.b	#$80,d0
	move.l	(a1)+,(a0,d0.w*4)
	bra.b	.ls
.pairs	lea	InstPairList,a1			;JMP ($xxFF): no page bug
.pl	move.l	(a1)+,d0
	beq.b	.x
	cmp.l	#$6cff,d0
	beq.b	.fix
	addq.l	#4,a1
	bra.b	.pl
.fix	move.l	#JMP6C,(a1)
.x	movem.l	(sp)+,d0-d1/a0-a1
	rts

*------------------------------- handlers --------------------------------
	CNOP	0,4
C02_NOP1:	subq.w	#1,PCount		;1 byte, 1 cycle
		addq.l	#1,Cycles
		DOCYCLE
C02_NOP2:	addq.l	#2,Cycles		;2 bytes ($02 $22 ... $E2)
		DOCYCLE
C02_NOP23:	addq.l	#3,Cycles		;2 bytes, 3 cycles ($44)
		DOCYCLE
C02_NOP24:	addq.l	#4,Cycles		;2 bytes, 4 cycles ($54 $D4 $F4)
		DOCYCLE
C02_NOP34:	addq.l	#1,PCount		;3 bytes, 4 cycles ($DC $FC)
		addq.l	#4,Cycles
		DOCYCLE
C02_NOP38:	addq.l	#1,PCount		;3 bytes, 8 cycles ($5C)
		addq.l	#8,Cycles
		DOCYCLE

C02_BRA80:					;BRA (+-disp), regulated like BPL
	move.l	d1,a6
	REGULATE
	move.l	a6,d1
	IRQCHK
	ext.w	d1
	add.w	d1,PCount
	addq.l	#3,Cycles
	DOCYCLE

C02_PHX:	PUSH	XReg			;PHX
		subq.w	#1,PCount
		addq.l	#3,Cycles
		DOCYCLE
C02_PHY:	PUSH	YReg			;PHY
		subq.w	#1,PCount
		addq.l	#3,Cycles
		DOCYCLE
C02_PLX:	addq.l	#4,Cycles		;PLX
		PULL	XReg
		tst.b	XReg
		STAT_SZ
		subq.w	#1,PCount
		DOCYCLE
C02_PLY:	addq.l	#4,Cycles		;PLY
		PULL	YReg
		tst.b	YReg
		STAT_SZ
		subq.w	#1,PCount
		DOCYCLE

C02_INA:	subq.w	#1,PCount		;INC A
		addq.b	#1,AReg
		STAT_SZ
		addq.l	#2,Cycles
		DOCYCLE
C02_DEA:	subq.w	#1,PCount		;DEC A
		subq.b	#1,AReg
		STAT_SZ
		addq.l	#2,Cycles
		DOCYCLE

C02_STZ64:	MEM_ZP				;STZ $06
		clr.b	(ZPtr,d0.l)
		addq.l	#3,Cycles
		DOCYCLE
C02_STZ74:	MEM_ZPIndxX			;STZ $06,X
		clr.b	(ZPtr,d0.l)
		addq.l	#4,Cycles
		DOCYCLE
C02_STZ9C:	MEM_Abs				;STZ $1234
		addq.l	#4,Cycles
		moveq.l	#0,d1
		PUTBYTE_DOCYCLE
C02_STZ9E:	MEM_AbsIndxX			;STZ $1234,X
		addq.l	#5,Cycles
		moveq.l	#0,d1
		PUTBYTE_DOCYCLE

C02_TSB04:	MEM_ZP				;TSB $06
		addq.l	#5,Cycles
		move.b	(ZPtr,d0.l),d1
		move.b	d1,d0
		and.b	AReg,d0
		ZONLY
		or.b	AReg,d1
		moveq.l	#0,d0
		move.b	-1(PCount),d0
		move.b	d1,(ZPtr,d0.l)
		DOCYCLE
C02_TRB14:	MEM_ZP				;TRB $06
		addq.l	#5,Cycles
		move.b	(ZPtr,d0.l),d1
		move.b	d1,d0
		and.b	AReg,d0
		ZONLY
		move.b	AReg,d0
		not.b	d0
		and.b	d0,d1
		moveq.l	#0,d0
		move.b	-1(PCount),d0
		move.b	d1,(ZPtr,d0.l)
		DOCYCLE
C02_TSB0C:	MEM_Abs				;TSB $1234
		addq.l	#6,Cycles
		move.w	d0,-(sp)
		GETBYTE
		move.b	d0,d1
		and.b	AReg,d0
		ZONLY
		or.b	AReg,d1
		move.w	(sp)+,d0
		PUTBYTE_DOCYCLE
C02_TRB1C:	MEM_Abs				;TRB $1234
		addq.l	#6,Cycles
		move.w	d0,-(sp)
		GETBYTE
		move.b	d0,d1
		and.b	AReg,d0
		ZONLY
		move.b	AReg,d0
		not.b	d0
		and.b	d0,d1
		move.w	(sp)+,d0
		PUTBYTE_DOCYCLE

C02_BIT89:	move.b	AReg,d0			;BIT #$06: Z only
		and.b	d1,d0
		ZONLY
		addq.l	#2,Cycles
		DOCYCLE
C02_BIT34:	MEM_ZPIndxX			;BIT $06,X
		addq.l	#4,Cycles
		move.b	(ZPtr,d0.l),d0
		move.b	AReg,d1
		and.b	d0,d1
		STAT_SZ
		lsr.b	#6,d0
		bfins	d0,StatusCV{31-V_BIT:1}
		lsr.b	d0
		bfins	d0,StatusSZ{31-S_BIT:1}
		DOCYCLE
C02_BIT3C:	MEM_AbsIndxX			;BIT $1234,X
		addq.l	#4,Cycles
		GETBYTE
		move.b	AReg,d1
		and.b	d0,d1
		STAT_SZ
		lsr.b	#6,d0
		bfins	d0,StatusCV{31-V_BIT:1}
		lsr.b	d0
		bfins	d0,StatusSZ{31-S_BIT:1}
		DOCYCLE

C02_JMP7C:					;JMP ($1234,X)
	move.w	-1(PCount),d0
	ror.w	#8,d0
	add.w	XReg,d0
	cmp.w	#$d000,d0			;v1.0 (pointer may be in the card)
	bhs.b	.lc
	cmp.w	#$01ff,d0			;  or in pages 0-1 (ZPtr)
	bls.b	.zp
	move.w	(Mem_Ptr,d0.l),d0
	bra.b	.g
.zp	cmp.w	#$01ff,d0			;($01FF: high byte from $0200,
	beq.b	.zx				;  the memory RAMRD shows)
	move.w	(ZPtr,d0.l),d0
	bra.b	.g
.zx	move.b	(ZPtr,d0.l),d0
	lsl.w	#8,d0
	move.b	$0200(Mem_Ptr),d0
	bra.b	.g
.lc	move.l	LcBase,a0
	move.w	(a0,d0.l),d0
.g	ror.w	#8,d0
	SETPC	d0
	addq.l	#6,Cycles
	DOCYCLE

*--------------------------- (zp) addressing -----------------------------
C02_ORA12:	MEM_ZPInd			;ORA ($06)
		addq.l	#5,Cycles
		GETBYTE
		or.b	d0,AReg
		STAT_SZ
		DOCYCLE
C02_AND32:	MEM_ZPInd			;AND ($06)
		addq.l	#5,Cycles
		GETBYTE
		and.b	d0,AReg
		STAT_SZ
		DOCYCLE
C02_EOR52:	MEM_ZPInd			;EOR ($06)
		addq.l	#5,Cycles
		GETBYTE
		eor.b	d0,AReg
		STAT_SZ
		DOCYCLE
C02_LDAB2:	MEM_ZPInd			;LDA ($06)
		addq.l	#5,Cycles
		GETBYTE
		move.b	d0,AReg
		STAT_SZ
		DOCYCLE
C02_CMPD2:	MEM_ZPInd			;CMP ($06)
		addq.l	#5,Cycles
		GETBYTE
		cmp.b	d0,AReg
		STAT_SZiC
		DOCYCLE
C02_STA92:	MEM_ZPInd			;STA ($06)
		addq.l	#5,Cycles
		move.b	AReg,d1
		PUTBYTE_DOCYCLE
C02_ADC72:	MEM_ZPInd			;ADC ($06)
		addq.l	#5,Cycles
		GETBYTE
		btst.l	#D_BIT,StatusSZ
		bne.b	.bcd
		lsr.b	#8,StatusCV
		addx.b	d0,AReg
		STAT_SVZC
		DOCYCLE
.bcd		jsr	BcdVAdc			;v1.0: V in decimal mode
		lsr.b	#8,StatusCV
		abcd.b	d0,AReg
		STAT_BCD
		DOCYCLE
C02_SBCF2:	MEM_ZPInd			;SBC ($06)
		addq.l	#5,Cycles
		GETBYTE
		eor.b	#C_HEX,StatusCV
		btst.l	#D_BIT,StatusSZ
		bne.b	.bcd
		lsr.b	#8,StatusCV
		subx.b	d0,AReg
		STAT_SVZiC
		DOCYCLE
.bcd		jsr	BcdVSbc			;v1.0: V in decimal mode
		lsr.b	#8,StatusCV
		sbcd.b	d0,AReg
		STAT_BCDi
		DOCYCLE

*------------------------------- opcode list -----------------------------
	SECTION	TABLES,DATA
	CNOP	0,4
C02List:
	dc.l	$02,C02_NOP2,$22,C02_NOP2,$42,C02_NOP2,$62,C02_NOP2
	dc.l	$82,C02_NOP2,$c2,C02_NOP2,$e2,C02_NOP2
	dc.l	$44,C02_NOP23,$54,C02_NOP24,$d4,C02_NOP24,$f4,C02_NOP24
	dc.l	$5c,C02_NOP38,$dc,C02_NOP34,$fc,C02_NOP34
	dc.l	$12,C02_ORA12,$32,C02_AND32,$52,C02_EOR52,$72,C02_ADC72
	dc.l	$92,C02_STA92,$b2,C02_LDAB2,$d2,C02_CMPD2,$f2,C02_SBCF2
	dc.l	$80,C02_BRA80
	dc.l	$5a,C02_PHY,$7a,C02_PLY,$da,C02_PHX,$fa,C02_PLX
	dc.l	$1a,C02_INA,$3a,C02_DEA
	dc.l	$64,C02_STZ64,$74,C02_STZ74,$9c,C02_STZ9C,$9e,C02_STZ9E
	dc.l	$04,C02_TSB04,$0c,C02_TSB0C,$14,C02_TRB14,$1c,C02_TRB1C
	dc.l	$89,C02_BIT89,$34,C02_BIT34,$3c,C02_BIT3C
	dc.l	$7c,C02_JMP7C
	dc.l	-1

BcdCyc		dc.l	0		;1 on a 65C02: extra cycle in decimal mode
Cpu65C02	dc.b	0		;$ff: enhanced //e ROM, 65C02 table in use
ArgEnh		dc.b	0		;-c / machine 2: load _AppleIIeEnh.Rom
	EVEN

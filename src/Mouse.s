***************************************************************************
* Mouse.s - AppleMouse II card in slot 4 (A2 1.0, new code, GPL v3+).
*
* The card's ROM is our own (MouseFw.i, built by tools/mousefw.py): the ID
* bytes and the entry table at $C412 that programs look for, and short
* 6502 routines that move bytes between the screen holes and the card's
* registers at $C0C0-$C0CF. The 6502 code does the hole accesses itself,
* so they follow whatever memory banking the caller has selected.
*
*   read  $C0C0-$C0C3  data: X low, Y low, X high, Y high
*         $C0C4        status latched by READMOUSE
*         $C0C5        status + interrupt causes; ends the interrupt (SERVEMOUSE)
*         $C0C6        IN#4: next character of "+XXXXX,+YYYYY,+BB" + Return
*   write $C0C0-$C0C3  data (position, or clamp: min low, max low, min high,
*                      max high)
*         $C0C6 latch position and status   $C0C7 set position from data
*         $C0C8 set clamp (0 = X, 1 = Y)    $C0C9 mode
*         $C0CA position 0,0   $C0CB position = clamp minimum   $C0CC init
*         $C0CD PR#4 output: CHR$(1) mouse on, CHR$(0) off
*
* Movement comes from the Amiga mouse counters (JOY0DAT, read only), the
* button from CIA-A. Mode bits: 0 on, 1 interrupt on movement, 2 on button,
* 3 every frame. The interrupt is raised by MouseTick (called from
* RegulateWait, so only while speed regulation is on) and taken by the
* regulated branch / JMP instructions (IRQCHK, IrqTake in AppleII.s).
* Handlers run in the 6502 task: d0/d1/a0/a1 are scratch, keep the rest.
***************************************************************************

MOUSE_FRAME	EQU	17030		;6502 cycles per frame

	SECTION	APPLEII,CODE
	CNOP	0,4

* MouseInstall - once, after the slot ROMs are in Mem and before IIeInit
* copies them. //e only, and only if ticked in the settings window.
MouseInstall:
	movem.l	d0-d1/a0-a1,-(sp)
	sf	MsHave
	tst.b	IIeMode
	beq	.x
	tst.b	PrefCMouse			;settings window, cards page
	beq	.x
	st	MsHave
	lea	MouseFw,a0
	move.l	Mem_PtrVar,a1
	lea	(a1,$c400.l),a1
	moveq.l	#$100/4-1,d0
.cp	move.l	(a0)+,(a1)+
	dbf	d0,.cp
	lea	HardwareReadTbl+$c0*4,a0
	lea	.rd,a1
	moveq.l	#7-1,d0
.r	move.l	(a1)+,(a0)+
	dbf	d0,.r
	lea	HardwareWriteTbl+$c0*4,a0
	lea	.wr,a1
	moveq.l	#14-1,d0
.w	move.l	(a1)+,(a0)+
	dbf	d0,.w
	bsr	MsInit
.x	movem.l	(sp)+,d0-d1/a0-a1
	rts
.rd	dc.l	MsR0,MsR1,MsR2,MsR3,MsR4,MsR5,MsR6
.wr	dc.l	MsW0,MsW1,MsW2,MsW3,0,0,MsLatch,MsSetPos,MsClamp,MsSetMode
	dc.l	MsClear,MsHome,MsInit,MsOut

* MouseReset - 6502 RESET: the card is off again.
MouseReset:
	clr.b	MsMode
	clr.b	MsInt
	bclr.b	#0,IrqLine
	rts

	CNOP	0,4
MsR0	move.b	MsReg,d0
	rts
	CNOP	0,4
MsR1	move.b	MsReg+1,d0
	rts
	CNOP	0,4
MsR2	move.b	MsReg+2,d0
	rts
	CNOP	0,4
MsR3	move.b	MsReg+3,d0
	rts
	CNOP	0,4
MsR4	move.b	MsReg+4,d0
	rts
	CNOP	0,4
MsR5	move.b	MsBtn,d0			;SERVEMOUSE: button bits + causes
	or.b	MsInt,d0
	clr.b	MsInt
	bclr.b	#0,IrqLine
	rts

	CNOP	0,4
MsW0	move.b	d1,MsReg
	rts
	CNOP	0,4
MsW1	move.b	d1,MsReg+1
	rts
	CNOP	0,4
MsW2	move.b	d1,MsReg+2
	rts
	CNOP	0,4
MsW3	move.b	d1,MsReg+3
	rts

* IN#4: the next character of the answer line. A new line is made when the
* last one has been read to its Return: position, then the button state
* (1 down, 2 just pressed, 3 just released, 4 up), negative while a key
* waits.
	CNOP	0,4
MsR6:	moveq.l	#0,d1
	move.b	MsStrIdx,d1
	bne.b	.have
	bsr	MsLatch
	lea	MsStr,a0
	move.w	MsX,d0
	bsr	MsNum
	move.b	#','+$80,(a0)+
	move.w	MsY,d0
	bsr	MsNum
	move.b	#','+$80,(a0)+
	move.b	#'+'+$80,d0
	tst.b	($c000.l,Mem_Ptr)
	bpl.b	.nk
	move.b	#'-'+$80,d0
.nk	move.b	d0,(a0)+
	move.b	#'0'+$80,(a0)+
	move.b	MsReg+4,d0			;bit 7 down now, bit 6 down before
	lsr.b	#6,d0
	and.w	#3,d0
	move.b	.bt(pc,d0.w),(a0)+
	move.b	#$8d,(a0)
	moveq.l	#0,d1
.have	lea	MsStr,a0
	moveq.l	#0,d0
	move.b	(a0,d1.w),d0
	addq.b	#1,d1
	cmp.b	#$8d,d0
	bne.b	.st
	moveq.l	#0,d1
.st	move.b	d1,MsStrIdx
	rts
.bt	dc.b	'4'+$80,'3'+$80,'2'+$80,'1'+$80

* MsNum - d0.w signed -> sign and 5 digits at (a0)+
MsNum:	move.l	d2,-(sp)
	move.b	#'+'+$80,d1
	ext.l	d0
	bpl.b	.p
	neg.l	d0
	move.b	#'-'+$80,d1
.p	move.b	d1,(a0)+
	lea	.tens,a1
	moveq.l	#5-1,d2
.d	divu.w	(a1)+,d0
	add.b	#'0'+$80,d0
	move.b	d0,(a0)+
	clr.w	d0
	swap	d0
	dbf	d2,.d
	move.l	(sp)+,d2
	rts
.tens	dc.w	10000,1000,100,10,1

* PR#4 output: CHR$(1) switches the mouse on, CHR$(0) off.
	CNOP	0,4
MsOut:	and.b	#$7f,d1
	cmp.b	#1,d1
	bhi.b	.x
	clr.b	MsStrIdx
	bra	MsSetMode
.x	rts

* READMOUSE: position and status into the data registers.
	CNOP	0,4
MsLatch:
	bsr	MouseSample
	move.w	MsX,d0
	move.b	d0,MsReg
	lsr.w	#8,d0
	move.b	d0,MsReg+2
	move.w	MsY,d0
	move.b	d0,MsReg+1
	lsr.w	#8,d0
	move.b	d0,MsReg+3
	move.b	MsBtn,d0			;bit 7 -> bit 6: button at the last read
	lsr.b	#1,d0
	and.b	#$40,d0
	btst.b	#6,$bfe001.l			;left button, 0 = down
	bne.b	.up
	or.b	#$80,d0
.up	move.b	d0,MsBtn
	tst.b	MsMoved
	beq.b	.st
	or.b	#$20,d0				;moved since the last read
.st	sf	MsMoved
	move.b	d0,MsReg+4
	rts

	CNOP	0,4
MsSetPos:
	move.b	MsReg+2,d0
	lsl.w	#8,d0
	move.b	MsReg,d0
	move.w	d0,MsX
	move.b	MsReg+3,d0
	lsl.w	#8,d0
	move.b	MsReg+1,d0
	move.w	d0,MsY
	rts

	CNOP	0,4
MsClamp:
	lea	MsMinX,a0
	btst	#0,d1
	beq.b	.ax
	lea	MsMinY,a0
.ax	move.b	MsReg+2,d0			;minimum
	lsl.w	#8,d0
	move.b	MsReg,d0
	move.w	d0,(a0)+
	move.b	MsReg+3,d0			;maximum
	lsl.w	#8,d0
	move.b	MsReg+1,d0
	move.w	d0,(a0)
	bra	MsFit

	CNOP	0,4
MsSetMode:
	move.b	d1,d0
	and.b	#$0f,d0
	btst	#0,d0
	beq.b	.off
	btst.b	#0,MsMode			;switched on: movement counts from now
	bne.b	.set
	move.w	Hardware+joy0dat.l,MsLastJoy
	move.l	Cycles,MsVblCyc
	bra.b	.set
.off	clr.b	MsInt
	bclr.b	#0,IrqLine
.set	move.b	d0,MsMode
	rts

	CNOP	0,4
MsClear	clr.w	MsX
	clr.w	MsY
	rts

	CNOP	0,4
MsHome	move.w	MsMinX,MsX
	move.w	MsMinY,MsY
	rts

	CNOP	0,4
MsInit	clr.b	MsMode
	clr.b	MsInt
	clr.b	MsBtn
	bclr.b	#0,IrqLine
	sf	MsMoved
	sf	MsMovedI
	clr.w	MsX
	clr.w	MsY
	clr.w	MsMinX
	clr.w	MsMinY
	move.w	#1023,MsMaxX
	move.w	#1023,MsMaxY
	move.w	Hardware+joy0dat.l,MsLastJoy
	rts

* MouseSample - add the Amiga mouse's movement since the last call.
* Keeps everything but d0/d1.
MouseSample:
	move.l	d2,-(sp)
	move.w	Hardware+joy0dat.l,d0
	move.w	MsLastJoy,d1
	move.w	d0,MsLastJoy
	move.b	d0,d2				;X counter: low byte
	sub.b	d1,d2
	beq.b	.y
	ext.w	d2
	add.w	d2,MsX
	st	MsMoved
	st	MsMovedI
.y	lsr.w	#8,d0				;Y counter: high byte
	lsr.w	#8,d1
	sub.b	d1,d0
	beq.b	.fit
	ext.w	d0
	add.w	d0,MsY
	st	MsMoved
	st	MsMovedI
.fit	move.l	(sp)+,d2
MsFit:	move.w	MsX,d0				;keep the position inside the clamp
	cmp.w	MsMinX,d0
	bge.b	.x1
	move.w	MsMinX,d0
.x1	cmp.w	MsMaxX,d0
	ble.b	.x2
	move.w	MsMaxX,d0
.x2	move.w	d0,MsX
	move.w	MsY,d0
	cmp.w	MsMinY,d0
	bge.b	.y1
	move.w	MsMinY,d0
.y1	cmp.w	MsMaxY,d0
	ble.b	.y2
	move.w	MsMaxY,d0
.y2	move.w	d0,MsY
	rts

* MouseTick - from RegulateWait (d3 = Cycles): once a frame while the mouse
* is on, follow the movement and raise the interrupts the mode asks for.
* Keeps everything but d0/d1.
MouseTick:
	btst.b	#0,MsMode
	beq.b	.x
	move.l	d3,d0
	sub.l	MsVblCyc,d0
	cmp.l	#MOUSE_FRAME,d0
	blo.b	.x
	move.l	d3,MsVblCyc
	bsr	MouseSample
	moveq.l	#0,d1
	move.b	MsMode,d0
	btst	#3,d0				;every frame
	beq.b	.mv
	or.b	#8,d1
.mv	btst	#1,d0				;movement
	beq.b	.bt
	tst.b	MsMovedI
	beq.b	.bt
	or.b	#2,d1
.bt	sf	MsMovedI
	btst.b	#6,$bfe001.l			;button changed
	seq	d0
	cmp.b	MsBtnI,d0
	beq.b	.go
	move.b	d0,MsBtnI
	btst.b	#2,MsMode
	beq.b	.go
	or.b	#4,d1
.go	tst.b	d1
	beq.b	.x
	or.b	d1,MsInt
	bset.b	#0,IrqLine
.x	rts

	CNOP	0,2
MsX		dc.w	0
MsY		dc.w	0
MsMinX		dc.w	0		;(MsMinX, MsMaxX and MsMinY, MsMaxY: pairs)
MsMaxX		dc.w	1023
MsMinY		dc.w	0
MsMaxY		dc.w	1023
MsLastJoy	dc.w	0
MsVblCyc	dc.l	0
MsReg		dc.b	0,0,0,0,0,0
MsMode		dc.b	0
MsInt		dc.b	0		;interrupt causes waiting for SERVEMOUSE
MsBtn		dc.b	0		;status bits 7 / 6 as of the last READMOUSE
MsBtnI		dc.b	0		;button as MouseTick last saw it
MsMoved		dc.b	0		;since the last READMOUSE
MsMovedI	dc.b	0		;since the last frame
MsHave		dc.b	0		;card fitted
MsStrIdx	dc.b	0		;IN#4: next character in MsStr
MsStr		ds.b	20
IrqLine		dc.b	0		;the 6502's IRQ input: bit 0 mouse, bit 1 serial
	CNOP	0,4
MouseFw:
	include	"MouseFw.i"
	CNOP	0,4

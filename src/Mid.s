*-----------------------------------------------------------------------
* Mid.s - mode changes in the middle of a line (v1.0)
*
* Demos (French Touch's Crazy Cycles: "Super Mixed Mode") find the beam
* with the floating bus (AppleII.s, FloatBus) and then switch TEXT / MIXED
* / PAGE2 / HIRES at fixed cycles of every line, so one line shows text in
* some columns and graphics in others. A2 draws each mode into its own
* bitplanes and shows one set at a time (Split.s: whole lines, by copper),
* which cannot do that.
*
* Here every mode switch is noted with its place on the screen: line * 40
* + column, the column being the line cycle - 25 (0 in the blanking, 40 =
* the line's end). A frame (17030 cycles) with switches inside shown lines
* is a mid-line frame; after two such frames running, A2 shows its own
* picture instead: five planes (pens 0-15 lores, 16-23 hires, 24/25 text),
* drawn byte by byte (7 dots, as the hires planes, from x = 20) in the mode
* in effect at that place - text and lores from Apple memory, hires from
* the hires planes (both pages are kept drawn meanwhile). It is drawn when
* a frame ends, at most every MID_GAP cycles. The switches then do not
* change the display. Four frames without mid-line switches, or 8 without
* any switch (MidTick), and the normal display comes back.
*
* Limits: main-screen modes only (not 80 columns / double hires); text
* does not flash; the drive lights are not drawn while it shows.

MID_FRAME	EQU	17030
MID_MAXEV	EQU	2048
MID_GAP		EQU	17030*2
MID_PL		EQU	LINES*40

	SECTION	APPLEII,CODE
	CNOP	0,4
* MidLog - from ChkVid0, a video switch changed (VidMode is new). Uses
* d0/d1/a0/a1. Z clear: the mid-line picture shows (no mode change).
MidLog:
	tst.b	MidBusy
	bne	.norm
	tst.b	IIe80Disp			;80 columns / double hires: not here
	beq.b	.ok
	tst.b	MidOn
	beq	.norm
	bsr	MidStop
	bra	.norm
.ok	move.l	Cycles,MidLastEv
	bsr	FrameCyc			;d0 = cycle in the frame
	move.l	FbStart,d1
	cmp.l	MidFrame,d1
	beq.b	.same
	move.l	d1,MidFrame
	move.l	d0,-(sp)
	bsr	MidClose			;the frame before is complete
	move.l	(sp)+,d0
	clr.w	MidN
	clr.w	MidCnt
	move.b	MidCurMode,MidStart
.same	lea	MidPos,a0			;place = line * 40 + column (bit
	move.w	(a0,d0.l*2),d0			;  15: inside a shown line)
	bpl.b	.pos
	addq.w	#1,MidCnt
	and.w	#$7fff,d0
.pos	move.w	MidN,d1
	cmp.w	#MID_MAXEV,d1
	bhs.b	.full
	lea	MidEv,a0
	lea	(a0,d1.w*4),a0
	move.w	d0,(a0)+
	move.b	VidMode,d0
	and.b	#$f,d0
	move.b	d0,(a0)
	addq.w	#1,MidN
.full	move.b	VidMode,d0
	and.b	#$f,d0
	move.b	d0,MidCurMode
	tst.b	MidOn				;Z clear: it shows
	rts
.norm	cmp.b	d0,d0				;Z set
	rts

* FrameCyc - d0 = cycles since the frame began (0-17029). The frame's
* start is kept (FbStart): a divide only when a new frame has begun.
* Keeps everything else.
FrameCyc:
	tst.b	FbReady
	bne.b	.r
	bsr	FbInit
.r	move.l	Cycles,d0
	sub.l	FbStart,d0
	cmp.l	#MID_FRAME,d0
	blo.b	.x
	move.l	d1,-(sp)
	move.l	Cycles,d1
	divul.l	#MID_FRAME,d0:d1
	move.l	Cycles,d1
	sub.l	d0,d1
	move.l	d1,FbStart
	move.l	(sp)+,d1
.x	rts

* FbInit - for each cycle of a frame (65 a line, 262 lines): FbTxt / FbHgr
* = what the video counter reads in a text / hires page (offset; FloatBus,
* AppleII.s) and MidPos = line * 40 + column (cycle - 25, 0 in the
* blanking), bit 15 set inside a shown line (line < 192, column > 0).
* The counter: the 25 blanking cycles fetch the 24 bytes before the line's
* (the first twice), each third of the screen 40 bytes on in its 128-byte
* group (Sather, Understanding the Apple IIe, 5-8 and 5-9; AppleWin).
FbInit:
	movem.l	d0-d7/a0-a2,-(sp)
	lea	FbTxt,a0
	lea	FbHgr,a1
	lea	MidPos,a2
	moveq.l	#0,d7				;line
.v	moveq.l	#0,d6				;cycle in it
.h	move.w	d7,d0
	lsr.w	#6,d0
	mulu.w	#40,d0				;third: +0, 40, 80..
	move.w	d6,d1
	sub.w	#25,d1
	bpl.b	.c
	cmp.w	#-25,d1
	bne.b	.c
	moveq.l	#-24,d1
.c	add.w	d1,d0
	and.w	#$7f,d0
	move.w	d7,d1
	lsr.w	#3,d1
	and.w	#7,d1
	lsl.w	#7,d1
	or.w	d1,d0				;+ (line / 8 mod 8) * 128
	move.w	d0,(a0)+
	move.w	d7,d1
	and.w	#7,d1
	moveq.l	#10,d2
	lsl.w	d2,d1
	or.w	d0,d1				;hires: + (line mod 8) * $400
	move.w	d1,(a1)+
	move.w	d6,d1
	sub.w	#25,d1
	bpl.b	.p
	moveq.l	#0,d1
.p	move.w	d7,d0
	mulu.w	#40,d0
	add.w	d1,d0
	cmp.w	#192,d7
	bhs.b	.s
	tst.w	d1
	beq.b	.s
	or.w	#$8000,d0
.s	move.w	d0,(a2)+
	addq.w	#1,d6
	cmp.w	#65,d6
	blo.b	.h
	addq.w	#1,d7
	cmp.w	#262,d7
	blo.b	.v
	st	FbReady
	movem.l	(sp)+,d0-d7/a0-a2
	rts

* MidClose - the frame in MidEv is complete: show / draw / end.
MidClose:
	cmp.w	#2,MidCnt
	blo.b	.quiet
	clr.b	MidQuiet
	tst.b	MidOn
	bne.b	.draw
	addq.b	#1,MidGood
	cmp.b	#2,MidGood
	blo.b	.x
	bsr	MidBegin
	bne.b	.x				;(no memory)
	st	MidOn
	bra.b	.now
.draw	move.l	Cycles,d0
	sub.l	MidLastDraw,d0
	cmp.l	#MID_GAP,d0
	blo.b	.x
.now	move.l	Cycles,MidLastDraw
	bsr	MidRender
.x	rts
.quiet	clr.b	MidGood
	tst.b	MidOn
	beq.b	.x
	addq.b	#1,MidQuiet
	cmp.b	#4,MidQuiet
	blo.b	.draw
	bra	MidStop				;(the caller sets the mode)

* MidTick - from RegulateWait (d3 = Cycles): no switch for 8 frames ends
* the picture. Keeps everything but d0/d1.
MidTick:
	tst.b	MidOn
	beq.b	.x
	move.l	d3,d0
	sub.l	MidLastEv,d0
	cmp.l	#MID_FRAME*8,d0
	blo.b	.x
	movem.l	a0-a1/a5-a6,-(sp)
	bsr	MidStop
	st	MidBusy
	st	SplitBusy
	jsr	ChkVid				;the mode the switches say now
	sf	SplitBusy
	sf	MidBusy
	movem.l	(sp)+,a0-a1/a5-a6
.x	rts

* MidStop - back to the normal display (the caller sets a mode now).
MidStop:
	sf	MidOn
	clr.b	MidGood
	clr.b	MidQuiet
	move.l	d0,-(sp)
	move.l	Cycles,d0			;(SetDone: not "too soon")
	sub.l	#MID_FRAME,d0
	move.l	d0,LastVideoCycle
	move.l	(sp)+,d0
	rts

* MidBegin - planes, colours, both hires pages kept drawn. Z set = ok.
MidBegin:
	movem.l	d2-d7/a2-a6,-(sp)
	tst.l	CompPlanes
	bne.b	.have
	move.w	#320,d0
	move.w	#LINES*5,d1
	CALLGRAF AllocRaster
	move.l	d0,CompPlanes
	beq	.fail
	move.l	d0,a1
	move.l	#MID_PL*5,d0
	moveq.l	#0,d1
	CALLGRAF BltClear
.have	lea	CompColors+2,a0
	lea	GrColorTable+2+16*2,a1		;lores colours -> pens 0-15
	moveq.l	#16-1,d0
.c1	move.w	(a1)+,(a0)+
	dbf	d0,.c1
	lea	HiResColorTable+2+8*2,a1	;hires -> 16-23
	moveq.l	#8-1,d0
.c2	move.w	(a1)+,(a0)+
	dbf	d0,.c2
	clr.w	(a0)+				;text: 24 black, 25-31 white
	move.w	TxtColorTable+2+2,d1
	moveq.l	#7-1,d0
.c3	move.w	d1,(a0)+
	dbf	d0,.c3
	jsr	SplitQuiet
	move.l	#PBHgr1,d0			;both hires pages drawn
	move.l	#PBPageList+$20*4,a0
	jsr	InstallHgrServer
	jsr	RefreshHgr1
	move.l	#PBHgr2,d0
	move.l	#PBPageList+$40*4,a0
	jsr	InstallHgrServer
	jsr	RefreshHgr2
	st	MidApply			;(//e: IIeChkVid applies them)
	movem.l	(sp)+,d2-d7/a2-a6
	cmp.b	d0,d0				;Z set
	rts
.fail	movem.l	(sp)+,d2-d7/a2-a6
	moveq.l	#1,d0				;Z clear
	rts

* MidShow - the screen shows the five planes and their colours.
MidShow:
	movem.l	d0-d7/a0-a6,-(sp)
	moveq.l	#0,d0
	CALLINT	LockIBase
	move.l	d0,IBaseLock
	move.l	MyScreen,a1
	lea	sc_BitMap(a1),a1
	move.b	#5,bm_Depth(a1)
	move.l	CompPlanes,a0
	lea	bm_Planes(a1),a1
	moveq.l	#5-1,d0
.p	move.l	a0,(a1)+
	add.l	#MID_PL,a0
	dbf	d0,.p
	move.l	IBaseLock,a0
	CALLINT	UnlockIBase
	move.l	Cycles,d0			;(SetDone: not "too soon")
	sub.l	#MID_FRAME,d0
	move.l	d0,LastVideoCycle
	lea	CompColors,a1
	jsr	SetDone
	movem.l	(sp)+,d0-d7/a0-a6
	rts

* MidRender - draw the 192 lines of the frame in MidEv (MidStart = the
* mode it began in), then make sure the screen shows them.
* d2 place, d3 bit offset, d4 next switch's place, d5 mode, d6 switches
* left, d7 line; a1 source, a2 glyphs, a3 switches, a5 line in the planes,
* a6 the cell routine.
MidRender:
	movem.l	d0-d7/a0-a6,-(sp)
	move.l	CompPlanes,a5
	moveq.l	#0,d7
	moveq.l	#0,d2
	moveq.l	#0,d5
	move.b	MidStart,d5
	lea	MidEv,a3
	move.w	MidN,d6
	bsr	.next
.line	move.w	d7,d0				;the line's first place, its text
	mulu.w	#40,d0				;  row's offset in a text page
	move.w	d0,MidLP
	move.w	d7,d0
	lsr.w	#3,d0
	move.w	d0,d1
	and.w	#7,d1
	lsl.w	#7,d1
	lsr.w	#3,d0
	mulu.w	#40,d0
	add.w	d1,d0
	move.w	d0,MidRO
	bsr	.kind
	moveq.l	#20,d3
.cell	cmp.w	d4,d2
	blo.b	.draw
.ap	move.b	2(a3),d5			;switches up to here
	addq.l	#4,a3
	subq.w	#1,d6
	bsr	.next
	cmp.w	d4,d2
	bhs.b	.ap
	bsr	.kind
.draw	move.w	MidLP,d1			;a run: to the next switch or the
	add.w	#40,d1				;  line's end
	move.w	d4,d0
	cmp.w	d1,d0
	bls.b	.re
	move.w	d1,d0
.re	sub.w	d2,d0
	ext.l	d0				;d0 = bytes
	add.w	d0,d2
	jsr	(a6)				;(d3 moves on)
	move.w	MidLP,d1
	add.w	#40,d1
	cmp.w	d1,d2
	blo.b	.cell
	lea	40(a5),a5
	addq.w	#1,d7
	cmp.w	#192,d7
	blo.b	.line
	move.l	MyScreen,a0			;not shown (yet, or a redraw put
	move.l	CompPlanes,d0			;  a mode back): show it
	cmp.l	sc_BitMap+bm_Planes(a0),d0
	beq.b	.x
	bsr	MidShow
.x	movem.l	(sp)+,d0-d7/a0-a6
	rts

.next	move.w	#$7fff,d4			;d4 = place of the next switch
	tst.w	d6
	ble.b	.nx
	move.w	(a3),d4
.nx	rts

* .kind - mode d5 on line d7 at place d2: a6 = cell routine, a1 / a2.
.kind	move.w	d2,d0
	sub.w	MidLP,d0			;d0 = column
	moveq.l	#0,d1				;d1 = page 2 shown?
	btst	#2,d5
	beq.b	.p1
	tst.b	IIe80Store
	bne.b	.p1
	moveq.l	#1,d1
.p1	btst	#0,d5
	bne.b	.txt
	btst	#1,d5
	beq.b	.nm
	cmp.w	#160,d7
	bhs.b	.txt				;mixed: the text rows
.nm	btst	#3,d5
	beq.b	.lo
	move.l	HgrDraw1,a1			;hires: from the hires planes
	tst.w	d1				;  (v1.0: the fast copy, HgrFast.s)
	beq.b	.h1
	move.l	HgrDraw2,a1
.h1	moveq.l	#0,d0
	move.w	MidLP,d0
	add.l	d0,a1
	lea	.chr(pc),a6
	rts
.lo	lea	.clo(pc),a6			;lores: top or bottom half
	btst	#2,d7
	beq.b	.row
	lea	.chi(pc),a6
	bra.b	.row
.txt	lea	.ctx(pc),a6
	move.l	TxtSet,a2
	move.w	d7,d1				;(page in d1 still: rebuild)
	and.w	#7,d1
	add.w	d1,a2				;glyph row
	moveq.l	#0,d1
	btst	#2,d5
	beq.b	.row
	tst.b	IIe80Store
	bne.b	.row
	moveq.l	#1,d1
.row	add.w	MidRO,d0			;text row address + column
	add.w	#$400,d0
	tst.w	d1
	beq.b	.r1
	add.w	#$400,d0			;d0 = address of the byte
.r1
	move.l	Mem_PtrVar,a1			;main memory (//e: may be in the
	tst.b	IIeMode				;  other buffer)
	beq.b	.m
	move.w	d0,d1
	lsr.w	#8,d1
	lea	IIePageR,a0
	tst.b	(a0,d1.w)
	beq.b	.m
	move.l	IIeOther,a1
.m	and.l	#$ffff,d0
	add.l	d0,a1
	rts

* runs: d0 bytes (7 dots each) from bit d3 of line a5, in each of the five
* planes; d3 moves past them. Free: d0/d1/a0 (a1 moves on for text/lores).
.ctx	move.l	d3,-(sp)			;text: 24 + glyph dot
	move.l	d0,-(sp)
.t	moveq.l	#0,d1
	move.b	(a1)+,d1
	move.b	(a2,d1.w*8),d1
	lsr.b	#1,d1
	bfins	d1,(a5){d3:7}
	addq.l	#7,d3
	subq.l	#1,d0
	bne.b	.t
	move.l	(sp)+,d0
	move.l	(sp)+,d3
	mulu.w	#7,d0				;dots
	moveq.l	#0,d1
	lea	MID_PL(a5),a0
	bsr	.fill
	lea	MID_PL*2(a5),a0
	bsr	.fill
	moveq.l	#-1,d1
	lea	MID_PL*3(a5),a0
	bsr	.fill
	lea	MID_PL*4(a5),a0
	bsr	.fill
	add.l	d0,d3
	rts
.chi	move.l	d3,-(sp)			;lores, lines 4-7: high nibble
	move.l	d0,-(sp)
.hl	move.b	(a1)+,d1
	lsr.b	#4,d1
	bsr.b	.lc
	subq.l	#1,d0
	bne.b	.hl
	bra.b	.l4
.clo	move.l	d3,-(sp)			;lores: colour = pen
	move.l	d0,-(sp)
.ll	move.b	(a1)+,d1
	bsr.b	.lc
	subq.l	#1,d0
	bne.b	.ll
.l4	move.l	(sp)+,d0
	move.l	(sp)+,d3
	mulu.w	#7,d0
	moveq.l	#0,d1
	lea	MID_PL*4(a5),a0
	bsr	.fill
	add.l	d0,d3
	rts
.lc	move.l	d0,-(sp)			;one lores byte: colour d1
	btst	#0,d1
	sne	d0
	bfins	d0,(a5){d3:7}
	btst	#1,d1
	sne	d0
	bfins	d0,(MID_PL,a5){d3:7}
	btst	#2,d1
	sne	d0
	bfins	d0,(MID_PL*2,a5){d3:7}
	btst	#3,d1
	sne	d0
	bfins	d0,(MID_PL*3,a5){d3:7}
	addq.l	#7,d3
	move.l	(sp)+,d0
	rts
.chr	mulu.w	#7,d0				;hires: 16 + the hires pen
	move.l	a1,a0				;3 planes copied, 32 dots a go
	bsr.b	.copy
	lea	MID_PL(a1),a0
	lea	MID_PL(a5),a5
	bsr.b	.copy
	lea	MID_PL*2(a1),a0
	lea	MID_PL(a5),a5
	bsr.b	.copy
	lea	-MID_PL*2(a5),a5
	moveq.l	#0,d1
	lea	MID_PL*3(a5),a0
	bsr.b	.fill
	moveq.l	#-1,d1
	lea	MID_PL*4(a5),a0
	bsr.b	.fill
	add.l	d0,d3
	rts
* .copy - d0 dots from bit d3 of a0 to a5. .fill - d0 dots of d1 at a0.
* Both keep d0/d3.
.copy	movem.l	d0/d3,-(sp)
.cp	cmp.l	#32,d0
	bls.b	.cl
	bfextu	(a0){d3:32},d1
	bfins	d1,(a5){d3:32}
	add.l	#32,d3
	sub.l	#32,d0
	bra.b	.cp
.cl	bfextu	(a0){d3:d0},d1
	bfins	d1,(a5){d3:d0}
	movem.l	(sp)+,d0/d3
	rts
.fill	movem.l	d0/d3,-(sp)
.fp	cmp.l	#32,d0
	bls.b	.fe
	bfins	d1,(a0){d3:32}
	add.l	#32,d3
	sub.l	#32,d0
	bra.b	.fp
.fe	bfins	d1,(a0){d3:d0}
	movem.l	(sp)+,d0/d3
	rts

* MidFree - exit: the planes back.
MidFree:
	move.l	CompPlanes,d0
	beq.b	.x
	move.l	d0,a0
	move.w	#320,d0
	move.w	#LINES*5,d1
	CALLGRAF FreeRaster
	clr.l	CompPlanes
.x	rts

	CNOP	0,4
CompPlanes	dc.l	0
MidFrame	dc.l	0
MidLastEv	dc.l	0
MidLastDraw	dc.l	0
MidN		dc.w	0
MidCnt		dc.w	0
CompColors	dc.w	32
		ds.w	32
MidOn		dc.b	0
MidBusy		dc.b	0
MidGood		dc.b	0
MidQuiet	dc.b	0
MidApply	dc.b	0
MidCurMode	dc.b	1
MidStart	dc.b	1
FbReady		dc.b	0
	EVEN
FbStart		dc.l	0
MidLP		dc.w	0		;(MidRender: the line's first place,
MidRO		dc.w	0		;  its text row's offset in the page)
	SECTION	A2KBSS,BSS
MidEv		ds.l	MID_MAXEV	;place (word), mode (byte), -
FbTxt		ds.w	MID_FRAME	;per cycle of a frame: text page offset,
FbHgr		ds.w	MID_FRAME	;  hires page offset,
MidPos		ds.w	MID_FRAME	;  place (+ $8000 inside a line)
	SECTION	APPLEII,CODE

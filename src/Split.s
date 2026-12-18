*-----------------------------------------------------------------------
* Split.s - mid-screen mode changes (v1.0)
*
* A program that changes the video switches at the same lines of every
* frame (it finds the frame with $C019 and counts cycles) shows two or
* more modes at once. A2 draws when memory is written and switches modes
* by giving the screen other bitplanes, so by itself it would show only
* the mode switched to last.
*
* Here every mode switch is noted with the line the beam is on
* (Cycles / 17030: the rest / 65 = line, 0-191 shown). When the same
* bands come three frames running, the split is shown: the screen gets
* the first band's mode as usual, and a user copper list gives it the
* bitplanes, depth and colours of each later band at that band's first
* line. All bands' pages get their drawing handlers. While a split shows,
* the switches do not change the display; it ends when the frames stop
* matching, or no switch comes for 8 frames (SplitTick, so only with
* speed regulation on).
*
* Limits: main-screen modes only (40-column text, lores, hires, either
* page; not 80 columns / double hires / mono hires); whole lines; text
* and lores of the same page cannot share a frame (they use the same
* planes); flashing text below the first band does not flash; up to
* SPL_MAXB bands. Needs a native screen mode (the bitplane pointers are
* taken from the screen's copper list).

SPL_MAXB	EQU	4
SPL_FRAME	EQU	17030
SPL_RAWB	EQU	8

	CNOP	0,4
* SplitLog - from ChkVid0, a video switch changed (VidMode is new).
* Uses d0/d1/a0/a1. Returns Z clear when a split shows (no mode change).
SplitLog:
	tst.b	SplitBusy
	bne	.norm
	move.l	Cycles,d1
	move.l	d1,SpEvCyc
	divul.l	#SPL_FRAME,d0:d1		;d1 = frame, d0 = cycle in it
	cmp.l	SpCurFrame,d1
	beq.b	.same
	movem.l	d0-d1,-(sp)
	sub.l	SpCurFrame,d1
	move.l	d1,SpGap
	bsr	SpClose				;the frame before is complete
	movem.l	(sp)+,d0-d1
	move.l	d1,SpCurFrame
	lea	SpCur,a0			;new frame: starts in the mode
	move.w	#1,(a0)+			;  shown before this switch
	clr.w	(a0)+
	moveq.l	#0,d1
	move.b	SpPrevMode,d1
	move.w	d1,(a0)
	sf	SpBad
.same	add.l	#32,d0
	divu.w	#65,d0				;d0.w = line
	moveq.l	#0,d1
	move.b	VidMode,d1
	and.w	#$f,d1
	cmp.w	#192,d0				;in the blanking: next frame's start
	bhs.b	.vbl
	lea	SpCur,a0
	move.w	(a0),a1				;(a1 = band count)
	move.l	d2,-(sp)
	move.w	a1,d2
	lea	2-4(a0,d2.w*4),a1		;a1 -> last band (line, mode)
	cmp.w	(a1),d0
	bne.b	.new
	move.w	d1,2(a1)			;same line: that band's mode
	cmp.w	#1,d2
	beq.b	.dn
	cmp.w	-2(a1),d1			;now the same as the one before?
	bne.b	.dn
	subq.w	#1,(a0)
	bra.b	.dn
.new	cmp.w	2(a1),d1
	beq.b	.dn
	cmp.w	#SPL_RAWB,d2
	blo.b	.app
	st	SpBad
	bra.b	.dn
.app	move.w	d0,4(a1)
	move.w	d1,6(a1)
	addq.w	#1,(a0)
.dn	move.l	(sp)+,d2
.vbl	move.b	d1,SpPrevMode
	tst.b	SplitActive
	rts
.norm	cmp.b	d0,d0				;Z set
	rts

* SpClose - SpCur is a whole frame: make the bands (mixed mode becomes a
* text band from line 160), then show / keep / end the split.
SpClose:
	movem.l	d2-d7/a2-a3,-(sp)
	lea	SpCur,a2
	lea	SpNew,a3
	clr.w	(a3)
	move.w	(a2)+,d7			;raw bands
	subq.w	#1,d7
	bmi	.miss
	tst.b	SpBad
	bne	.miss
.bd	move.w	(a2)+,d2			;start
	move.w	(a2)+,d3			;raw mode
	move.w	#192,d4				;end
	tst.w	d7
	beq.b	.e
	move.w	(a2),d4
.e	move.w	d3,d5
	and.w	#4,d5
	or.w	#1,d5				;d5 = this page's text
	btst	#0,d3
	bne.b	.one				;text
	move.w	d3,d6
	and.w	#$c,d6				;d6 = the graphics mode
	btst	#1,d3
	beq.b	.gfx
	cmp.w	#160,d4
	bls.b	.gfx				;mixed, but ends above the text
	cmp.w	#160,d2
	bhs.b	.one				;starts in the text rows
	move.w	d6,d0
	bsr	.emit
	move.w	#160,d2
	bra.b	.one
.gfx	move.w	d6,d5
.one	move.w	d5,d0
	bsr	.emit
	dbf	d7,.bd
	move.l	SpEvCyc,d3			;(d3 is Cycles again)
	tst.b	SpBad
	bne	.miss
	cmp.w	#2,SpNew
	blo	.miss
	tst.b	SpNoGood			;no bitplane pointers found before
	bne	.miss
	tst.b	IIe80Disp			;the 640-wide screen shows
	bne	.miss
	move.l	Cycles,d0			;SplitTick must be running
	sub.l	SpTickCyc,d0
	cmp.l	#SPL_FRAME*4,d0
	bhs	.miss
	tst.b	SplitActive
	beq.b	.cand
	lea	SpAct,a0
	bsr	.cmp
	bne.b	.cand
	clr.b	SpMiss				;the split shown, d1 = lines moved
	tst.b	d1
	beq	.x
	bsr	.toact				;other lines: new copper list only
	bsr	SpCopper
	bra	.x
.cand	lea	SpCand,a0
	bsr	.cmp
	bne.b	.ncand
	tst.b	d1
	bne.b	.ncand
	addq.b	#1,SpCandCnt
	cmp.b	#3,SpCandCnt
	blo.b	.cmiss
	clr.b	SpCandCnt
	bsr	.toact
	bsr	SplitOn
	bra	.x
.ncand	lea	SpNew,a0
	lea	SpCand,a1
	moveq.l	#(2+SPL_MAXB*4)/2-1,d0
.cc	move.w	(a0)+,(a1)+
	dbf	d0,.cc
	move.b	#1,SpCandCnt
.cmiss	moveq.l	#1,d0
	bra.b	.ms
.miss	clr.b	SpCandCnt
	move.l	SpGap,d0			;frames without a switch count too
	cmp.l	#100,d0
	bls.b	.ms
	moveq.l	#100,d0
.ms	tst.b	SplitActive
	beq.b	.x
	add.b	SpMiss,d0
	move.b	d0,SpMiss
	cmp.b	#6,d0
	blo.b	.x
	bsr	SplitQuiet			;(this switch then sets its mode)
.x
	movem.l	(sp)+,d2-d7/a2-a3
	rts

* .emit - add band (d2 = line, d0 = mode) to SpNew
.emit	move.w	(a3),d1
	beq.b	.put
	lea	2-4(a3,d1.w*4),a0
	cmp.w	2(a0),d0
	beq.b	.er				;same mode as the band above
	cmp.w	#SPL_MAXB,d1
	blo.b	.put
	st	SpBad
.er	rts
.put	lea	2(a3,d1.w*4),a0
	move.w	d2,(a0)+
	move.w	d0,(a0)
	addq.w	#1,(a3)
	rts

* .cmp - SpNew against layout a0: Z set = same modes; d1 = $ff if a
* line differs by more than 1.
.cmp	lea	SpNew,a1
	moveq.l	#0,d1
	move.w	(a1)+,d0
	cmp.w	(a0)+,d0
	bne.b	.cr
	subq.w	#1,d0
.cl	move.w	(a1)+,d2
	sub.w	(a0)+,d2
	addq.w	#1,d2
	cmp.w	#2,d2
	bls.b	.cm
	st	d1
.cm	cmpm.w	(a0)+,(a1)+
	bne.b	.cr
	dbf	d0,.cl
	cmp.w	d0,d0				;Z set
.cr	rts

.toact	lea	SpNew,a0
	lea	SpAct,a1
	moveq.l	#(2+SPL_MAXB*4)/2-1,d0
.ta	move.w	(a0)+,(a1)+
	dbf	d0,.ta
	rts

* SplitOn - show the split in SpAct. 6502 context (inside ChkVid0).
SplitOn:
	movem.l	d2-d4/a2,-(sp)
	lea	SpAct,a2
	move.w	(a2)+,d2
	subq.w	#1,d2
	moveq.l	#0,d4				;modes used (d3 stays Cycles)
	move.l	a2,a0
.m	move.w	2(a0),d0
	bset	d0,d4
	addq.l	#4,a0
	dbf	d2,.m
	move.w	d4,d0				;text and lores of one page share
	and.w	#3,d0				;  their planes: not as a split
	cmp.w	#3,d0
	beq	.no
	move.w	d4,d0
	and.w	#$30,d0
	cmp.w	#$30,d0
	beq	.no
	st	SplitBusy
	move.l	Cycles,d0			;(SetDone: not "too soon")
	sub.l	#SPL_FRAME,d0
	move.l	d0,LastVideoCycle
	move.w	2(a2),d0			;band 0: the screen's mode
	lea	VideoDispatchTbl,a0
	move.l	(a0,d0.w*4),a0
	jsr	(a0)
	bsr	SpScan				;its bitplane pointers
	bne.b	.bad
	move.w	SpAct,d2
	subq.w	#2,d2
	addq.l	#4,a2
.b	move.w	2(a2),d0
	bsr	SpPrep
	addq.l	#4,a2
	dbf	d2,.b
	sf	SplitBusy
	st	SplitActive
	clr.b	SpMiss
	bsr	SpCopper
	bra.b	.x
.bad	st	SpNoGood
	sf	SplitBusy
	sf	SplitActive
	st	SplitBusy			;back to the mode switched to
	bsr	SpSetNow
	sf	SplitBusy
	bra.b	.x
.no	tst.b	SplitActive
	beq.b	.x
	bsr	SplitQuiet
.x	movem.l	(sp)+,d2-d4/a2
	rts

* SpSetNow - set the mode VidMode says, at once (SplitBusy set).
SpSetNow:
	move.l	Cycles,d0
	sub.l	#SPL_FRAME,d0
	move.l	d0,LastVideoCycle
	moveq.l	#0,d0
	move.b	VidMode,d0
	and.w	#$f,d0
	lea	VideoDispatchTbl,a0
	move.l	(a0,d0.w*4),a0
	jmp	(a0)

* SpPrep - a later band's mode d0: its page's handlers, and drawn.
SpPrep:
	cmp.w	#1,d0
	bne.b	.n1
	move.l	#PBTxt1,d0
	bsr.b	.t1
	jmp	RefreshTxt1
.n1	tst.w	d0
	bne.b	.n0
	move.l	#PBGr1,d0
	bsr.b	.t1
	jmp	RefreshTxt1
.n0	cmp.w	#5,d0
	bne.b	.n5
	move.l	#PBTxt2,d0
	bsr.b	.t2
	jmp	RefreshTxt2
.n5	cmp.w	#4,d0
	bne.b	.n4
	move.l	#PBGr2,d0
	bsr.b	.t2
	jmp	RefreshTxt2
.n4	cmp.w	#8,d0
	bne.b	.n8
	move.l	#PBHgr1,d0
	move.l	#PBPageList+$20*4,a0
	jsr	InstallHgrServer
	jmp	RefreshHgr1
.n8	move.l	#PBHgr2,d0
	move.l	#PBPageList+$40*4,a0
	jsr	InstallHgrServer
	jmp	RefreshHgr2
.t1	lea	PBPageList+16,a0
	bra.b	.t
.t2	lea	PBPageList+32,a0
.t	move.l	d0,(a0)+
	move.l	d0,(a0)+
	move.l	d0,(a0)+
	move.l	d0,(a0)+
	rts

* SpScan - from the screen's copper list (just made for band 0): the
* BPLCON0 value and how far BPL1PT is from the first bitplane. Z set = ok.
SpScan:
	movem.l	d2-d5/a2,-(sp)
	moveq.l	#0,d3				;BPL1PT
	moveq.l	#0,d4				;found: bit 0 PTH, 1 PTL, 2 BPLCON0
	move.l	MyScreen,a0
	move.l	sc_ViewPort+vp_DspIns(a0),d0
.cl	beq.b	.end
	move.l	d0,a2
	move.l	cl_CopIns(a2),d0
	beq.b	.nl
	move.l	d0,a1
	move.w	cl_Count(a2),d2
	bra.b	.in
.lp	move.w	ci_OpCode(a1),d0
	and.w	#3,d0
	bne.b	.nx				;not a MOVE
	move.w	ci_DestAddr(a1),d0
	and.w	#$1fe,d0
	move.w	ci_DestData(a1),d1
	cmp.w	#bplpt,d0
	bne.b	.n1
	swap	d3
	move.w	d1,d3
	swap	d3
	bset	#0,d4
.n1	cmp.w	#bplpt+2,d0
	bne.b	.n2
	move.w	d1,d3
	bset	#1,d4
.n2	cmp.w	#bplcon0,d0
	bne.b	.nx
	move.w	d1,SpCon0
	bset	#2,d4
.nx	addq.l	#ci_SIZEOF,a1
.in	dbf	d2,.lp
.nl	move.l	cl_Next(a2),d0
	bra.b	.cl
.end	cmp.b	#7,d4
	bne.b	.x
	move.l	MyScreen,a0
	sub.l	sc_BitMap+bm_Planes(a0),d3
	move.l	d3,SpDelta
	add.l	#4096,d3			;anything else: not a native screen
	cmp.l	#8192,d3
	bhs.b	.f
	cmp.w	d0,d0
	bra.b	.x
.f	moveq.l	#1,d0
.x	movem.l	(sp)+,d2-d5/a2
	rts

* SplitQuiet - take the split away (the caller sets a mode after it).
* Keeps all registers.
SplitQuiet:
	tst.b	SplitActive
	beq.b	.x
	sf	SplitActive
	clr.b	SpMiss
	clr.b	SpCandCnt
	bsr	SpCopper
.x	rts

* SplitTick - from RegulateWait (d3 = Cycles). A split whose program
* stopped switching ends here. Keeps everything but d0/d1.
SplitTick:
	move.l	d3,SpTickCyc
	tst.b	SplitActive
	beq.b	.x
	move.l	d3,d0
	sub.l	SpEvCyc,d0
	cmp.l	#SPL_FRAME*8,d0
	blo.b	.x
	movem.l	a0-a1/a5-a6,-(sp)
	bsr	SplitQuiet
	st	SplitBusy
	jsr	ChkVid				;the mode the switches say now
	sf	SplitBusy
	movem.l	(sp)+,a0-a1/a5-a6
.x	rts

* SpCopper - the screen's user copper list: every band after the first
* (if a split shows), then the drive lights' colour (System.s). The list
* before is freed.
SpCopper:
	movem.l	d0-d7/a0-a3/a6,-(sp)
	move.l	#ucl_SIZEOF,d0
	move.l	#MEMF_PUBLIC!MEMF_CLEAR,d1
	CALLEXEC AllocMem
	tst.l	d0
	beq	.x
	move.l	d0,a3
	move.l	a3,a0
	moveq.l	#SPL_MAXB*30+4,d0
	CALLGRAF UCopperListInit
	tst.b	SplitActive
	beq	.led
	lea	SpAct,a2
	move.w	(a2)+,d7
	subq.w	#2,d7
	bmi	.led
	addq.l	#4,a2
.band	moveq.l	#0,d0
	move.w	(a2)+,d0			;first line
	move.l	d0,d6
	moveq.l	#0,d1
	move.l	a3,a1
	CALLGRAF CWait
	bsr	.bump
	move.w	(a2)+,d0			;mode -> planes, depth, colours
	lea	.modes,a0
.fm	cmp.w	(a0),d0
	beq.b	.got
	lea	12(a0),a0
	bra.b	.fm
.got	move.w	2(a0),d5			;depth
	move.l	8(a0),-(sp)			;colours
	move.l	4(a0),a0
	move.l	(a0),d4				;first plane
	mulu.w	#40,d6
	add.l	d6,d4
	add.l	SpDelta,d4
	move.l	#$dff000+bplpt,d6
	move.w	d5,d3
	subq.w	#1,d3
.pl	move.l	d4,d1
	swap	d1
	and.l	#$ffff,d1
	move.l	d6,d0
	bsr	.move
	move.l	d4,d1
	and.l	#$ffff,d1
	move.l	d6,d0
	addq.l	#2,d0
	bsr	.move
	add.l	#LINES*40,d4
	addq.l	#4,d6
	dbf	d3,.pl
	moveq.l	#0,d1				;depth
	move.w	SpCon0,d1
	and.w	#$8fff,d1
	move.w	d5,d0
	ror.w	#4,d0
	or.w	d0,d1
	move.l	#$dff000+bplcon0,d0
	bsr	.move
	move.l	(sp)+,a0			;colours 0 .. 2^depth - 1
	moveq.l	#1,d3
	lsl.w	d5,d3
	subq.w	#1,d3
	move.l	#$dff000+color,d6
.col	moveq.l	#0,d1
	move.w	(a0)+,d1
	move.l	d6,d0
	move.l	a0,-(sp)
	bsr	.move
	move.l	(sp)+,a0
	addq.l	#2,d6
	dbf	d3,.col
	dbf	d7,.band
.led	move.l	#LED_ROW,d0
	moveq.l	#0,d1
	move.l	a3,a1
	CALLGRAF CWait
	bsr	.bump
	move.l	#$dff182,d0
	move.l	#LED_GREEN,d1
	bsr	.move
	move.l	#10000,d0
	move.l	#255,d1
	move.l	a3,a1
	CALLGRAF CWait
	bsr	.bump
	move.l	MyScreen,a2
	CALLEXEC Forbid
	move.l	sc_ViewPort+vp_UCopIns(a2),d7
	move.l	a3,sc_ViewPort+vp_UCopIns(a2)
	move.l	a3,LedUcl
	CALLEXEC Permit
	moveq.l	#0,d0
	CALLINT	LockIBase
	move.l	d0,d6
	move.l	a2,a0
	CALLINT	MakeScreen
	CALLINT	RethinkDisplay
	move.l	d6,a0
	CALLINT	UnlockIBase
	tst.l	d7				;the list before
	beq.b	.x
	move.l	d7,a2
	move.l	ucl_FirstCopList(a2),d0
	beq.b	.fr
	move.l	d0,a0
	CALLGRAF FreeCopList
.fr	move.l	a2,a1
	move.l	#ucl_SIZEOF,d0
	CALLEXEC FreeMem
.x	movem.l	(sp)+,d0-d7/a0-a3/a6
	rts
.move	move.l	a3,a1				;d0 = register, d1 = value
	CALLGRAF CMove
.bump	move.l	a3,a1
	CALLGRAF CBump
	rts
* mode, depth, planes, colours (the graphics colours are the upper half
* of their tables: the screen shows them through its backdrop plane)
.modes	dc.w	1,2
	dc.l	Gr1_Planes,TxtColorTable+2
	dc.w	5,2
	dc.l	Gr2_Planes,TxtColorTable+2
	dc.w	0,4
	dc.l	Gr1_Planes,GrColorTable+2+16*2
	dc.w	4,4
	dc.l	Gr2_Planes,GrColorTable+2+16*2
	dc.w	8,3
	dc.l	Hgr1_Planes,HiResColorTable+2+8*2
	dc.w	12,3
	dc.l	Hgr2_Planes,HiResColorTable+2+8*2

	CNOP	0,4
SpCurFrame	dc.l	0
SpEvCyc		dc.l	0
SpTickCyc	dc.l	0
SpGap		dc.l	0
SpDelta		dc.l	0
SpCon0		dc.w	0
SpCur		dc.w	1,0,1			;frame being built: n, (line, raw mode)..
		ds.w	SPL_RAWB*2
SpNew		ds.w	1+SPL_MAXB*2+2		;its bands: n, (line, mode)..
SpCand		ds.w	1+SPL_MAXB*2+2
SpAct		ds.w	1+SPL_MAXB*2+2		;the split shown
SplitActive	dc.b	0
SplitBusy	dc.b	0
SpBad		dc.b	0
SpPrevMode	dc.b	1
SpCandCnt	dc.b	0
SpMiss		dc.b	0
SpNoGood	dc.b	0
	EVEN

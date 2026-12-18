***************************************************************************
* HgrFast.s (v1.0) - hires drawn in fast RAM, copied to chip once a frame
*
* PBHgr1/PBHgr2 (HiResMap.s) used to put every Apple byte into the chip
* RAM planes with three bit-field inserts: each a read and a write of slow
* chip memory. On a 16-bit chip bus (A2000, A500) that was most of the
* cost of a program that draws in hires. Now they draw into a copy of the
* three planes in ordinary memory (HgrF1/HgrF2, BSS, so fast RAM when
* there is some) and set the row's flag; HgrFlush (HgrTick: once a frame
* from RegulateWait; and before every video mode change) copies the flagged rows -
* 30 longwords each - to the chip planes the screen shows.
*
* Only rows 0-191 and only the four PBHgr routines and Hgr1Refresh/
* Hgr2Refresh go through the copy. Text in the mixed-mode rows, the status
* line and the drive lights are still drawn straight into the chip planes:
* in mixed mode the PBHgrxTop routines leave rows 160-191 alone (and do
* not flag them), and pending rows are flushed before every mode change,
* so the copy never writes over them.
*
* Without speed regulation RegulateWait is not called: HgrPick then makes
* the routines draw straight into chip RAM again (HgrDraw1/HgrDraw2).
***************************************************************************

HGR_ROWS	EQU	192

	SECTION	APPLEII,CODE
	CNOP	0,4

* HgrFlush - copy the flagged rows of both pages to chip. Keeps all
* registers.
HgrFlush:
	cmp.l	#HgrF1,HgrDraw1
	beq.b	.fast
	rts					;drawing straight into chip RAM (HgrPick)
.fast	movem.l	d0-d2/a0-a6,-(sp)
	lea	HgrRow1,a0			;(no "anything flagged" byte: one store
	lea	HgrF1,a1			;  less in the PBHgr routines - the
	move.l	Hgr1_Planes,a2			;  68030's 256-byte cache feels it)
	lea	HgrM1,a5
	bsr.b	.page
	lea	HgrRow2,a0
	lea	HgrF2,a1
	move.l	Hgr2_Planes,a2
	lea	HgrM2,a5
	bsr.b	.page
.x	movem.l	(sp)+,d0-d2/a0-a6
	rts

* A flagged row: each longword that differs from the mirror (what chip
* RAM holds) is written to chip and the mirror - a scroll or a sprite
* changes only part of a row.
.page	cmp.l	#0,a2
	beq	.pdone
	moveq.l	#0,d0				;row * 40
.row	tst.b	(a0,d0.l)
	beq.b	.nx
	sf	(a0,d0.l)
	lea	(a1,d0.l),a3			;the fast copy
	lea	(a2,d0.l),a4			;chip
	lea	(a5,d0.l),a6			;the mirror
	moveq.l	#10-1,d1
.cp	move.l	(a3),d2
	cmp.l	(a6),d2
	beq.b	.s1
	move.l	d2,(a6)
	move.l	d2,(a4)
.s1	move.l	LINES*40(a3),d2
	cmp.l	LINES*40(a6),d2
	beq.b	.s2
	move.l	d2,LINES*40(a6)
	move.l	d2,LINES*40(a4)
.s2	move.l	LINES*40*2(a3),d2
	cmp.l	LINES*40*2(a6),d2
	beq.b	.s3
	move.l	d2,LINES*40*2(a6)
	move.l	d2,LINES*40*2(a4)
.s3	addq.l	#4,a3
	addq.l	#4,a4
	addq.l	#4,a6
	dbf	d1,.cp
.nx	add.w	#40,d0
	cmp.w	#HGR_ROWS*40,d0
	blo.b	.row
.pdone	rts

* HgrTick - from RegulateWait (d3 = Cycles), which runs every 150 or so
* Apple cycles: flush once a frame (17030 cycles). Uses d0.
HgrTick:
	move.l	d3,d0
	sub.l	HgrLastCyc,d0
	cmp.l	#17030,d0
	blo.b	.x
	move.l	d3,HgrLastCyc
	bra	HgrFlush
.x	rts

* HgrAll - flag every row of both pages (after a full redraw).
HgrAll:
	movem.l	d0/a0-a1,-(sp)
	lea	HgrRow1,a0
	lea	HgrRow2,a1
	moveq.l	#0,d0
.lp	st	(a0,d0.l)
	st	(a1,d0.l)
	add.w	#40,d0
	cmp.w	#HGR_ROWS*40,d0
	blo.b	.lp
	movem.l	(sp)+,d0/a0-a1
	rts

* HgrInit - once, after the chip planes are allocated: with no fast RAM
* the copy is in chip RAM too and would only add work - draw straight into
* the planes then.
HgrInit:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	lea	HgrF1,a1
	CALLEXEC TypeOfMem
	btst	#1,d0				;MEMF_CHIP
	beq.b	.x
	st	HgrNoFast
	move.l	Hgr1_Planes,HgrDraw1
	move.l	Hgr2_Planes,HgrDraw2
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

* HgrPick - after a speed change (STOP_INST): with regulation the routines
* draw into the fast copy, without it straight into chip RAM. Switching
* back to the copy first fills it from the chip planes.
HgrPick:
	movem.l	d0-d1/a0-a1,-(sp)
	tst.b	HgrNoFast
	bne.b	.chip
	tst.l	WaitCycPerFrame
	bmi.b	.chip
	cmp.l	#HgrF1,HgrDraw1
	beq.b	.x				;already
	move.l	Hgr1_Planes,a0
	lea	HgrF1,a1
	bsr.b	.fill
	move.l	Hgr2_Planes,a0
	lea	HgrF2,a1
	bsr.b	.fill
	move.l	#HgrF1,HgrDraw1
	move.l	#HgrF2,HgrDraw2
	bra.b	.x
.chip	bsr	HgrFlush
	move.l	Hgr1_Planes,HgrDraw1
	move.l	Hgr2_Planes,HgrDraw2
.x	movem.l	(sp)+,d0-d1/a0-a1
	rts
.fill	cmp.l	#0,a0
	beq.b	.fx
	move.l	a2,-(sp)
	move.l	a1,a2				;HgrM1/2 = HgrF1/2 + two pages
	add.l	#LINES*40*3*2,a2
	move.w	#LINES*40*3/4-1,d0
.fl	move.l	(a0)+,d1			;chip -> the copy and the mirror
	move.l	d1,(a2)+
	move.l	d1,(a1)+
	dbf	d0,.fl
	move.l	(sp)+,a2
.fx	rts

* HgrMClr1/2 - RefreshHgr1/2 cleared chip rows 160-191 (mixed-mode text):
* the mirror follows. Keeps all registers.
HgrMClr1:
	move.l	a0,-(sp)
	lea	HgrM1+160*40,a0
	bra.b	HgrMClr
HgrMClr2:
	move.l	a0,-(sp)
	lea	HgrM2+160*40,a0
HgrMClr	move.l	d0,-(sp)
	move.w	#32*40/4-1,d0
.c	clr.l	LINES*40*2(a0)
	clr.l	LINES*40(a0)
	clr.l	(a0)+
	dbf	d0,.c
	move.l	(sp)+,d0
	move.l	(sp)+,a0
	rts

	SECTION	A2KBSS,BSS
HgrF1		ds.b	LINES*40*3	;page 1's three planes, as in chip RAM
HgrF2		ds.b	LINES*40*3
HgrM1		ds.b	LINES*40*3	;what the chip planes hold (HgrFlush)
HgrM2		ds.b	LINES*40*3
HgrRow1		ds.b	HGR_ROWS*40	;flag at row*40: row changed
HgrRow2		ds.b	HGR_ROWS*40
HgrNoFast	ds.b	1		;the copy is in chip RAM: not used
	SECTION	TABLES,DATA
	CNOP	0,4
HgrDraw1	dc.l	HgrF1		;where PBHgr1 draws (HgrPick)
HgrDraw2	dc.l	HgrF2
HgrLastCyc	dc.l	0		;Cycles at the last HgrTick flush
	SECTION	APPLEII,CODE

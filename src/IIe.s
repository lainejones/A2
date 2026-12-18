***************************************************************************
* IIe.s - Apple //e hardware (A2 1.0, new code, GPL v3+).
*
* Step 1 (this file): the //e ROM runs on a 64K //e.
*   - A 16K ROM file ($C000-$FFFF) selects //e mode (ROM loader, OpenClose).
*     $C100-$CFFF of it is the internal ROM (IIeIntRom).
*   - INTCXROM / SLOTC3ROM choose, per page, between the internal ROM and
*     the slot ROMs (IIeSlotRom: empty slots plus the Disk II ROM at $C600);
*     the chosen pages are copied into Mem like Kralian's language card.
*     $C800-$CFFF always shows the internal ROM (no slot card here has one).
*   - Write switches $C000-$C00F and status reads $C011-$C01F, $C010 with
*     the any-key-down bit.
* Step 2: 128K. Aux memory for $0000-$BFFF and an aux language card.
*   Reads stay direct from Mem, so Mem holds, page by page, the bank the
*   6502 reads (IIePageR: 0 main, 1 aux). There are two 64K buffers
*   (IIeBuf0 = Kralian's Mem, IIeBuf1); each page has main in one and aux
*   in the other (IIeXch: which way round). Mem_Ptr / Mem_PtrVar point at
*   the buffer the 6502 reads (IIeView = RAMRD), so a RAMRD flip only
*   switches buffers (IIeSwapView); pages that do not follow RAMRD (zero
*   page, 80STORE) are exchanged. $C000-$FFFF is kept the same in both.
*   IIeRemap works out read and write bank per page from RAMRD, RAMWRT,
*   ALTZP and 80STORE (+PAGE2, +HIRES), exchanges pages the view shows
*   wrongly, then IIeApplyPB sets the write table: Kralian's own entry when
*   both are main (remembered in IIeSaved, as ChkVid keeps changing them),
*   direct writes when both are aux, else a handler that writes the other
*   buffer (main writes still go through the video plot routines, run with
*   Mem_Ptr pointing at the other buffer). ChkVid / RefreshVideo read video
*   memory from Mem, so in //e mode they run with all-main mapping when any
*   video page is mapped to aux (IIeChkVid, IIeRefresh).
*   ALTZP also selects the aux language card: Bank_PtrVar points at the main
*   or the aux set of bank buffers, and the visible bank is copied in again.
*   80COL / ALTCHARSET are only remembered: no 80 columns yet (step 3).
* Handlers run inside the 6502 task: d0/d1/a0/a1 are scratch, keep the rest.
***************************************************************************

IIEBUFSIZE	EQU	65545		;as OpenClose's Mem (+9 for PCount overflow)

	SECTION	APPLEII,CODE
	CNOP	0,4

* IIeInit - once, before the 6502 starts, if IIeMode. Patches the I/O
* tables, saves the slot ROM view of $C100-$CFFF, maps $Cx pages.
IIeInit:
	movem.l	d0-d2/a0-a2/a6,-(sp)
	move.l	Mem_PtrVar,a0
	lea	($c000.l,a0),a0
	lea	IIeSlotRom,a1
	move.w	#$1000/4-1,d0
.cp	move.l	(a0)+,(a1)+
	dbf	d0,.cp

	tst.b	PrefCRam			;(settings window, cards page)
	beq.b	.norw
	move.l	#IIeW_C073,HardwareWriteTbl+$73*4	;RamWorks bank register
.norw
	lea	HardwareWriteTbl,a0		;$C000-$C00F writes: soft switches
	lea	IIeWrSw,a1
	moveq.l	#16-1,d0
.w	move.l	(a1)+,(a0)+
	dbf	d0,.w
	lea	HardwareReadTbl+$10*4,a0	;$C010-$C01F reads: status
	lea	IIeRdSw,a1
	moveq.l	#16-1,d0
.r	move.l	(a1)+,(a0)+
	dbf	d0,.r

	lea	HardwareReadTbl+$54*4,a0	;$C054-$C057: PAGE2 / HIRES also
	lea	HardwareWriteTbl+$54*4,a1	;  steer 80STORE banking
	move.l	#IIe_C054,(a0)+
	move.l	#IIe_C054,(a1)+
	move.l	#IIe_C055,(a0)+
	move.l	#IIe_C055,(a1)+
	move.l	#IIe_C056,(a0)+
	move.l	#IIe_C056,(a1)+
	move.l	#IIe_C057,(a0)+
	move.l	#IIe_C057,(a1)+
	move.l	#IIe_C05E,HardwareReadTbl+$5e*4	;double hires on / off (step 4)
	move.l	#IIe_C05E,HardwareWriteTbl+$5e*4
	move.l	#IIe_C05F,HardwareReadTbl+$5f*4
	move.l	#IIe_C05F,HardwareWriteTbl+$5f*4

	move.l	Bank_PtrVar,IIeBankMain
	move.l	Mem_PtrVar,IIeBuf0
	move.l	#LCSETSIZE,d0			;aux language card (+ ROM copy)
	move.l	#MEMF_PUBLIC!MEMF_CLEAR,d1
	CALLEXEC AllocMem
	move.l	d0,IIeBankAux
	beq.b	.noaux
	move.l	IIeBankMain,a0
	add.l	#LC_ROM,a0			;ROM backup is needed in both sets
	move.l	d0,a1
	add.l	#LC_ROM,a1
	move.w	#$3000/4-1,d0
.rom	move.l	(a0)+,(a1)+
	dbf	d0,.rom
	move.l	#IIEBUFSIZE,d0			;second buffer last: it switches aux on
	move.l	#MEMF_PUBLIC!MEMF_CLEAR,d1
	CALLEXEC AllocMem
	move.l	d0,IIeOther
	move.l	d0,IIeBuf1			;(0: no memory, a 64K //e then)
	st	IIeCxDirty			;its $C000-$CFFF: copied at the
						;  first view swap
.noaux

	lea	PBPageList,a0			;write table as Kralian set it up
	lea	IIeSaved,a1
	lea	IIeInst,a2
	move.w	#$c0-1,d0
.pb	move.l	(a0),(a1)+
	move.l	(a0)+,(a2)+
	dbf	d0,.pb
	btst.b	#2,VidMode
	sne	IIePage2

	tst.l	IIeBuf1				;second opcode table (deferred PAGE2)
	beq.b	.noalt
	move.l	#65536*4,d0
	moveq.l	#0,d1
	CALLEXEC AllocMem
	move.l	d0,IIeAltTbl
.noalt
	bsr	IIeReset
	movem.l	(sp)+,d0-d2/a0-a2/a6
	rts

* IIeOpenWin - a window on the 640-wide screen (main task, after A2's own
* window is open). A click there would otherwise leave A2 without an
* active window: no keys, and the Workbench pointer over the picture
* (mouse card programs get clicked on). It shares the main window's
* message port, so the main loop sees its keys and buttons.
IIeOpenWin:
	movem.l	d0-d3/a0-a2/a6,-(sp)
	tst.l	T80Screen
	beq.b	.x
	tst.l	MyWindow
	beq.b	.x
	lea	T80NewWin,a0
	move.l	T80Screen,nw_Screen(a0)
	CALLINT	OpenWindow
	move.l	d0,T80Window
	beq.b	.x
	move.l	d0,a0
	move.l	MyWindow,a1
	move.l	wd_UserPort(a1),wd_UserPort(a0)
	move.l	#RAWKEY!MOUSEBUTTONS!INTUITICKS,d0
	CALLINT	ModifyIDCMP
	move.l	T80Window,a0			;no pointer there either
	lea	SpriteImage,a1
	moveq.l	#4,d0
	moveq.l	#16,d1
	moveq.l	#0,d2
	moveq.l	#0,d3
	CALLINT	SetPointer
.x	movem.l	(sp)+,d0-d3/a0-a2/a6
	rts

* IIeCloseWin - before the main window closes: take our messages off the
* shared port, give the port back, close.
IIeCloseWin:
	movem.l	d0-d2/a0-a3/a6,-(sp)
	move.l	T80Window,d0
	beq.b	.x
	move.l	d0,a3
	CALLEXEC Forbid
	move.l	wd_UserPort(a3),a0
	move.l	MP_MSGLIST+LH_HEAD(a0),a2
.lp	move.l	LN_SUCC(a2),d2			;next (0: a2 was the tail node)
	beq.b	.done
	cmp.l	im_IDCMPWindow(a2),a3
	bne.b	.nx
	move.l	a2,a1
	CALLEXEC Remove
	move.l	a2,a1
	CALLEXEC ReplyMsg
.nx	move.l	d2,a2
	bra.b	.lp
.done	clr.l	wd_UserPort(a3)
	move.l	a3,a0
	moveq.l	#0,d0
	CALLINT	ModifyIDCMP
	CALLEXEC Permit
	move.l	a3,a0
	CALLINT	CloseWindow
	clr.l	T80Window
.x	movem.l	(sp)+,d0-d2/a0-a3/a6
	rts

T80Window	dc.l	0
T80NewWin:
	dc.w	0,0,640,LINES			;x/y/w/h
	dc.b	0,1				;detail/block pens
	dc.l	0				;IDCMP: set once the port is shared
	dc.l	SMART_REFRESH!NOCAREREFRESH!BACKDROP!RMBTRAP!BORDERLESS
	dc.l	0,0				;gadget,checkmark
	dc.l	0				;title
	dc.l	0				;screen (filled in)
	dc.l	0				;super bitmap
	dc.w	40,40,-1,-1			;min w/h, max w/h
	dc.w	CUSTOMSCREEN

* IIeFree - from the exit path.
IIeFree:
	movem.l	d0-d2/a0-a2/a6,-(sp)
	bsr	IIeCloseWin
	bsr	IIeRwFree
	move.l	T80Screen,d0			;80-column screen
	beq.b	.ns
	move.l	d0,a0
	lea	sc_ViewPort(a0),a1		;its own planes back first (it may
	move.l	vp_RasInfo(a1),a1		;  show double hires page 2's)
	move.l	ri_BitMap(a1),a1
	lea	bm_Planes(a1),a1
	lea	DHSet1,a2
	moveq.l	#4-1,d1
.op	move.l	(a2)+,(a1)+
	dbf	d1,.op
	CALLINT	CloseScreen
	clr.l	T80Screen
.ns	move.l	DHMem,d0			;double hires page 2's planes
	beq.b	.nd
	move.l	d0,a1
	move.l	DHMemSize,d0
	CALLEXEC FreeMem
	clr.l	DHMem
.nd	move.l	IIeAltTbl,d0
	beq.b	.na
	move.l	d0,a1
	move.l	#65536*4,d0
	CALLEXEC FreeMem
	clr.l	IIeAltTbl
.na	tst.l	IIeBankMain			;put the main language card back
	beq.b	.nb
	move.l	IIeBankMain,Bank_PtrVar
.nb	tst.l	IIeBuf1
	beq.b	.nm
	move.l	IIeBuf0,Mem_PtrVar		;OpenClose frees the first buffer
	clr.l	IIeOther
.nm	lea	IIeBuf1,a2
	move.l	#IIEBUFSIZE,d2
	bsr.b	.one
	lea	IIeBankAux,a2
	move.l	#LCSETSIZE,d2
	bsr.b	.one
	movem.l	(sp)+,d0-d2/a0-a2/a6
	rts
.one	move.l	(a2),d0
	beq.b	.x
	move.l	d0,a1
	move.l	d2,d0
	CALLEXEC FreeMem
	clr.l	(a2)
.x	rts

* IIeReset - power-on / RESET state of the //e switches.
IIeReset:
	clr.b	RgbMode				;RGB card: 140 colours
	move.b	IIeAltZp,d0
	clr.l	IIeSw				;80STORE RAMRD RAMWRT INTCXROM
	clr.l	IIeSw+4				;ALTZP SLOTC3ROM 80COL ALTCHARSET
	tst.b	d0
	beq.b	.zp
	bsr	IIeSwapLC			;back to the main language card
.zp	tst.b	IIeXch				;v1.0: pages 0-1 back in their own
	beq.b	.nx				;  buffers (IIeZpCode; 6502 task -
	movem.l	d2/a0,-(sp)			;  never set before it starts)
	moveq.l	#0,d2
	bsr	IIeXchPage
	moveq.l	#1,d2
	bsr	IIeXchPage
	bsr	IIeZpPtr
	move.l	a0,ZPtr
	movem.l	(sp)+,d2/a0
.nx	move.l	#IIeCharSet,TxtSet		;ALTCHARSET off: primary set
	move.l	#IIeCharSet2,TxtSet2		;  (the text redraws below)
	bsr	Sl7Pl2
	bsr	IIeMapCx
	bsr	IIePage2Upd
	tst.b	IIeView				;RAMRD is off: back to the first
	beq.b	.v				;  buffer (6502 task, or before it)
	bsr	IIeSwapView
.v	bsr	IIeRemap
	bra	IIe80Upd			;80COL is off now

*------------------------------- aux banking -----------------------------
* IIeRemap - read/write bank per page $00-$BF, swap pages, set the table.
IIeRemap:
	move.w	#0,IIeRmLo			;all pages
	move.w	#$c0,IIeRmHi
	sf	IIeVidAux
* IIeRemapR - the same for pages IIeRmLo .. IIeRmHi-1 only.
IIeRemapR:
	tst.b	IIeLazy				;lazy RAMWRT pages: leave that
	beq.b	IIeRemapK			;  mode, all pages again
	sf	IIeLazy
	clr.b	IIeWrCnt
	move.w	#0,IIeRmLo
	move.w	#$c0,IIeRmHi
* IIeRemapK (v1.0) - the same, lazy mode stays on: for pages that are not
* lazy (IIeRemapP2: the 80STORE pages, which follow PAGE2).
IIeRemapK:
	tst.l	IIeBuf1
	beq	.none				;not set up yet
	tst.b	P2Pend				;a deferred PAGE2 flip: done by
	beq.b	.np				;  this remap, all pages
	tst.b	IIeLazy				;(lazy: all pages means leaving
	bne	IIeRemapR			;  lazy mode first)
	sf	P2Pend
	move.w	#0,IIeRmLo
	move.w	#$c0,IIeRmHi
.np
	movem.l	d0-d4/a0-a1/a5,-(sp)
	moveq.l	#0,d2
	move.w	IIeRmLo,d2			;page
.lp	moveq.l	#0,d3				;read bank
	moveq.l	#0,d4				;write bank
	tst.b	IIeForceMain
	bne.b	.have
	cmp.w	#2,d2
	blo.b	.zp
	tst.b	IIe80Store
	beq.b	.rw
	cmp.w	#4,d2
	blo.b	.rw
	cmp.w	#8,d2
	blo.b	.p2				;text page 1 follows PAGE2
	cmp.w	#$20,d2
	blo.b	.rw
	cmp.w	#$40,d2
	bhs.b	.rw
	btst.b	#3,VidMode			;hires page 1 too, if HIRES
	beq.b	.rw
.p2	move.b	IIePage2,d3
	move.b	d3,d4
	bra.b	.have
.zp	move.b	IIeAltZp,d3
	move.b	d3,d4
	bra.b	.have
.rw	move.b	IIeRamRd,d3
	move.b	IIeRamWrt,d4
.have	and.b	#1,d3
	and.b	#1,d4
	lea	IIePageR,a0
	move.b	d3,(a0,d2.w)
	cmp.w	#2,d2				;pages 0-1 stay in their bank's
	blo.b	.same				;  buffer (ZPtr, IIeZpSet)
	move.b	IIeView,d0			;the view must show bank d3 here:
	eor.b	d3,d0				;  exchanged if they differ
	lea	IIeXch,a0
	cmp.b	(a0,d2.w),d0
	beq.b	.same
	bsr	IIeXchPage
.same	lea	IIePageW,a0
	move.b	d4,(a0,d2.w)
	or.b	d4,d3				;aux in use on a video page?
	beq.b	.nx
	cmp.w	#4,d2
	blo.b	.nx
	cmp.w	#$0c,d2
	blo.b	.vid
	cmp.w	#$20,d2
	blo.b	.nx
	cmp.w	#$60,d2
	bhs.b	.nx
.vid	st	IIeVidAux
.nx	addq.w	#1,d2
	cmp.w	IIeRmHi,d2
	blo	.lp
	movem.l	(sp)+,d0-d4/a0-a1/a5
	bra	IIeApplyPBR
.none	rts

* IIeZpSet (v1.0) - ZPtr = pages 0-1 (zero page, stack) of the ALTZP
* bank. They never move: main's are in IIeBuf0, aux's in IIeBuf1, and the
* 6502 reaches them through ZPtr (zero page / stack instructions, GETBYTE,
* PBZp), so an ALTZP or RAMRD flip exchanges nothing there. ][+ / no
* aux memory: Mem. Runs in the 6502 task (ZPtr is a5 there).
* Code in the stack page: PCount must be in the view's buffer (Mem_Ptr),
* or a branch or the next instruction past $01FF would go on in the other
* buffer's page 2. So when the 6502 enters page 1 and ZPtr is not the
* view (SETPC, here, IIeSwapView) IIeZpCode exchanges pages 0-1 between
* the buffers (IIeXch) and ZPtr becomes the view. Code in page 0 stays
* with ZPtr, no exchange: ProDOS and AppleWorks run zero page routines
* that flip RAMRD all the time (10% of AppleWorks' speed), and it would
* have to run through all of page 1 to get out. Not catered for: a
* branch back from page 2 into page 1 while the two differ.
IIeZpSet:
	movem.l	d0/a0,-(sp)
	move.l	PCount,d0			;running in pages 0-1? (d0 = its
	sub.l	ZPtr,d0				;  offset in the old bank's)
	bsr.b	IIeZpPtr
	move.l	a0,ZPtr
	cmp.l	#$0200,d0			;yes: go on at the same address in
	bhs.b	.x				;  the new bank's
	lea	(ZPtr,d0.l),PCount
	cmp.l	Mem_Ptr,ZPtr
	beq.b	.x
	bsr.b	IIeZpCode
.x	movem.l	(sp)+,d0/a0
	rts

* IIeZpPtr - a0 = the buffer that holds the ALTZP bank's pages 0-1: the
* bank's own, or the other one if they are exchanged (IIeZpCode).
IIeZpPtr:
	move.l	Mem_PtrVar,a0
	tst.l	IIeBuf0
	beq.b	.s
	move.l	IIeBuf0,a0
	tst.l	IIeBuf1
	beq.b	.s
	move.l	d0,-(sp)
	move.b	IIeAltZp,d0
	and.b	#1,d0
	tst.b	IIeXch
	beq.b	.n
	eor.b	#1,d0
.n	tst.b	d0
	beq.b	.m
	move.l	IIeBuf1,a0
.m	move.l	(sp)+,d0
.s	rts

* IIeZpCode - PCount is in pages 0-1 of ZPtr, which is not the view:
* exchange pages 0-1, go on in the view's buffer. 6502 task.
IIeZpCode:
	movem.l	d0/d2,-(sp)
	move.l	PCount,d0
	sub.l	ZPtr,d0
	cmp.l	#$0100,d0			;page 0: left alone (see above)
	blo.b	.x
	moveq.l	#0,d2
	bsr	IIeXchPage
	moveq.l	#1,d2
	bsr	IIeXchPage
	move.l	Mem_Ptr,ZPtr
	lea	(ZPtr,d0.l),PCount
.x	movem.l	(sp)+,d0/d2
	rts

* PBZp (v1.0) - write to pages 0-1 (a0 address, d1 byte)
	CNOP	0,4
PBZp	move.b	d1,(ZPtr,a0.l)
	rts

* IIeRemapP2 - PAGE2 flipped with 80STORE on: only the text pages, and the
* hires pages if HIRES (the 80-column firmware flips PAGE2 per character).
* v1.0: lazy mode stays on (IIeRemapK): those pages are not lazy ones
* (IIeLazyOn leaves out the 80STORE pages, and a HIRES change ends lazy
* mode in IIe_Hr). Thexder flips PAGE2 and RAMRD in turn: each PAGE2 flip
* ended lazy mode, and the next 8 RAMRD flips were full remaps.
IIeRemapP2:
	move.w	#4,IIeRmLo
	move.w	#8,IIeRmHi
	bsr	IIeRemapK
	btst.b	#3,VidMode
	beq.b	.x
	move.w	#$20,IIeRmLo
	move.w	#$40,IIeRmHi
	bra	IIeRemapK
.x	rts
IIeRemapHr:					;HIRES changed: hires page 1
	move.w	#$20,IIeRmLo
	move.w	#$40,IIeRmHi
	bra	IIeRemapR

* IIeXchPage - exchange page d2 between the two buffers (IIeXch flips).
IIeXchPage:
	movem.l	d0-d1/a0-a1,-(sp)
	lea	IIeXch,a0
	eor.b	#1,(a0,d2.w)
	move.l	d2,d0
	lsl.l	#8,d0
	move.l	IIeBuf0,a0
	add.l	d0,a0
	move.l	IIeBuf1,a1
	add.l	d0,a1
	moveq.l	#256/4-1,d1
.ex	move.l	(a0),d0
	move.l	(a1),(a0)+
	move.l	d0,(a1)+
	dbf	d1,.ex
	movem.l	(sp)+,d0-d1/a0-a1
	rts

* IIeSwapView - the 6502 reads the other buffer from now on (RAMRD flip,
* RESET). $C000-$CFFF is the same in both: page $C0 (I/O bytes the main
* task writes too) is copied over every time, $C100-$CFFF only when
* changed since (IIeCxDirty). ($D000-$FFFF: the language card images,
* LcBase.) Runs in the 6502 task (PCount and Mem_Ptr move with it) or
* before the 6502 starts.
IIeSwapView:
	tst.l	IIeBuf1
	beq	.none
	movem.l	d0-d1/a0-a1/a6,-(sp)
	CALLEXEC Forbid				;(main task: keys into $C000)
	move.l	Mem_PtrVar,a0			;old view
	move.l	IIeOther,a1			;new view
	move.l	#$c000,d0
	moveq.l	#256/4-1,d1
	bsr.b	IIeCopyRange
	tst.b	IIeCxDirty
	beq.b	.c
	sf	IIeCxDirty
	move.l	#$c100,d0
	move.w	#$f00/4-1,d1
	bsr.b	IIeCopyRange
.c	move.l	a1,Mem_PtrVar		;(v1.0: $D000-$FFFF is not in Mem)
	move.l	a0,IIeOther
	CALLEXEC Permit
	move.l	PCount,d0			;v1.0: running in main memory (not
	sub.l	ZPtr,d0				;  the language card image)? In
	cmp.l	#$0200,d0			;  pages 0-1 (ZPtr = the old view,
	bhs.b	.nz				;  IIeZpCode): they are exchanged
	cmp.l	#$0100,d0			;  so that the new view holds them
	blo.b	.pc				;  (page 1 only; page 0: with ZPtr)
	cmp.l	a0,ZPtr
	bne.b	.pc
	movem.l	d2,-(sp)
	moveq.l	#0,d2
	bsr	IIeXchPage
	moveq.l	#1,d2
	bsr	IIeXchPage
	movem.l	(sp)+,d2
	move.l	a1,ZPtr
.nz	move.l	PCount,d0
	sub.l	a0,d0
	cmp.l	#$d000,d0
	bhs.b	.pc
	sub.l	a0,PCount
	add.l	a1,PCount
.pc	move.l	a1,Mem_Ptr
	eor.b	#1,IIeView
	movem.l	(sp)+,d0-d1/a0-a1/a6
.none	rts

* IIeCopyRange - d1+1 longs from a0+d0 to a1+d0 (keeps a0/a1)
IIeCopyRange:
	movem.l	a0-a1,-(sp)
	add.l	d0,a0
	add.l	d0,a1
.cp	move.l	(a0)+,(a1)+
	dbf	d1,.cp
	movem.l	(sp)+,a0-a1
	rts

* IIeXchFixed - lazy mode, after IIeSwapView: the pages that do not follow
* RAMRD (the 80STORE pages) must keep their bank, so they change buffers
* too. (v1.0: zero page / stack never move - ZPtr, IIeZpSet.)
* v1.0: deferred as for PAGE2 (P2Defer) when it can be: no exchange - the
* pages now show the other bank (IIePageR flips), and P2Check sends reads
* of them through P2Stub, which exchanges a page when it is read (writes
* look at IIePageR / IIePageW anyway). Thexder flips RAMRD ~450 times a
* second with 80STORE + HIRES on: 36 pages exchanged each time.
IIeXchFixed:
	movem.l	d2,-(sp)
	tst.b	IIe80Store
	beq	.x
	tst.l	IIeAltTbl
	beq	.now
	tst.b	IIeForceMain
	bne	.now
	move.l	PCount,d2			;running in those pages: exchange
	sub.l	Mem_Ptr,d2			;  now
	cmp.l	#$0400,d2
	blo.b	.dfr
	cmp.l	#$0800,d2
	blo.b	.now
	btst.b	#3,VidMode
	beq.b	.dfr
	cmp.l	#$2000,d2
	blo.b	.dfr
	cmp.l	#$4000,d2
	blo.b	.now
.dfr	movem.l	d0/a0,-(sp)
	st	IIeVidAux			;(they may show aux now)
	lea	IIePageR+4,a0
	eor.l	#$01010101,(a0)
	btst.b	#3,VidMode
	beq.b	.dt
	lea	IIePageR+$20,a0
	moveq.l	#$20/4-1,d0
.df	eor.l	#$01010101,(a0)+
	dbf	d0,.df
.dt	bsr.b	.p2c
	movem.l	(sp)+,d0/a0
	bra.b	.x
.p2c	movem.l	d2/a0,-(sp)			;(P2Check's frame, as P2Defer's)
	move.b	IIePage2,d2
	and.b	#1,d2
	bra	P2Check
.now	moveq.l	#4,d2
.t	bsr	IIeXchPage
	addq.w	#1,d2
	cmp.w	#8,d2
	blo.b	.t
	btst.b	#3,VidMode
	beq.b	.x
	moveq.l	#$20,d2
.h	bsr	IIeXchPage
	addq.w	#1,d2
	cmp.w	#$40,d2
	blo.b	.h
.x	movem.l	(sp)+,d2
	bra	IIeLazyUpdR

* IIeApplyPB - write table entries for $00-$BF from IIePageR / IIePageW.
* An entry that differs from what we installed last was changed by
* Kralian's code (ChkVid): that is the new main-bank entry.
IIeApplyPB:
	tst.b	IIeLazy				;IIePageW is stale while lazy
	bne	IIeRemap
	move.w	#0,IIeRmLo			;all pages
	move.w	#$c0,IIeRmHi
IIeApplyPBR:					;pages IIeRmLo .. IIeRmHi-1
	movem.l	d0-d3/a0-a1,-(sp)
	moveq.l	#0,d2
	move.w	IIeRmLo,d2
.lp	lea	PBPageList,a0
	move.l	(a0,d2.w*4),d0
	lea	IIeInst,a1
	cmp.l	(a1,d2.w*4),d0
	beq.b	.kept
	lea	IIeSaved,a1
	move.l	d0,(a1,d2.w*4)
.kept	lea	IIePageR,a1
	move.b	(a1,d2.w),d1
	lea	IIePageW,a1
	move.b	(a1,d2.w),d3
	tst.b	d1
	bne.b	.raux
	tst.b	d3
	bne.b	.wa
	lea	IIeSaved,a1			;main / main: Kralian's entry
	move.l	(a1,d2.w*4),d0
	bra.b	.set
.wa	move.l	#IIePB_AuxBehind,d0		;read main, write aux
	bra.b	.set
.raux	moveq.l	#0,d0				;aux / aux: plain writes
	tst.b	d3
	bne.b	.set
	move.l	#IIePB_MainBehind,d0		;read aux, write main
.set	cmp.w	#2,d2				;v1.0: pages 0-1 - zero page and
	bhs.b	.set2				;  stack of the ALTZP bank
	move.l	#PBZp,d0
	bra	.put
.set2	cmp.b	#3,IIe80Disp			;80 col / coloured 40 col (7) under
	beq.b	.m3				;  the picture: text
	cmp.b	#7,IIe80Disp
	bne.b	.m1				;  page 1 -> IIePB_T80Mix, which
.m3
	cmp.w	#4,d2				;  calls this page's entry first
	blo	.put
	cmp.w	#8,d2
	bhs	.put
	lea	IIeUnder-4*4,a1
	move.l	d0,(a1,d2.w*4)
	move.l	#IIePB_T80Mix,d0
	bra	.put
.m1	cmp.b	#1,IIe80Disp			;80 columns on screen: text page 1
	bne.b	.dh				;  writes go through IIePB_T80
	cmp.w	#4,d2
	blo	.put
	cmp.w	#8,d2
	bhs	.put
	move.l	#IIePB_T80,d0
	bra	.put
.dh	cmp.b	#2,IIe80Disp			;double hires on screen: its page
	bne.b	.m4				;  writes go through IIePB_DH
	tst.b	IIeDHMix			;mixed: text page 1 -> IIePB_T80
	beq.b	.dh2
	cmp.w	#4,d2
	blo.b	.dh2
	cmp.w	#8,d2
	bhs.b	.dh2
	move.l	#IIePB_T80,d0
	bra	.put
.dh2	move.w	IIeDHBase,d1
	lsr.w	#8,d1
	tst.b	DH2On				;both pages kept: both pages
	beq.b	.dh1
	moveq.l	#$20,d1
	cmp.w	d1,d2
	blo	.put
	cmp.w	#$60,d2
	bhs	.put
	move.l	#IIePB_DH,d0
	bra	.put
.dh1	cmp.w	d1,d2
	blo	.put
	add.w	#$20,d1
	cmp.w	d1,d2
	bhs	.put
	move.l	#IIePB_DH,d0
	bra	.put
.m4	cmp.b	#6,IIe80Disp			;F/B hires on screen: its page,
	bne.b	.m4a				;  either bank
	move.w	IIeDHBase,d1
	lsr.w	#8,d1
	cmp.w	d1,d2
	blo.b	.m4t
	add.w	#$20,d1
	cmp.w	d1,d2
	bhs.b	.m4t
	move.l	#IIePB_FB,d0
	bra	.put
.m4a	cmp.b	#5,IIe80Disp			;coloured text on screen: the text
	bne.b	.m40				;  page shown, either bank
.m4t	moveq.l	#4,d1
	cmp.w	#$2000,IIeDHBase
	beq.b	.m5
	moveq.l	#8,d1
.m5	cmp.w	d1,d2
	blo	.put
	addq.w	#4,d1
	cmp.w	d1,d2
	bhs	.put
	move.l	#IIePB_C40,d0
	bra	.put
.m40	cmp.b	#4,IIe80Disp			;mono hires on screen: its page
	bne	.put				;  writes go through IIePB_MH
	tst.b	IIeDHMix			;mixed: text page 1 -> IIePB_T80
	beq.b	.m42				;  (80 columns) or IIePB_M40
	cmp.w	#4,d2
	blo.b	.m42
	cmp.w	#8,d2
	bhs.b	.m42
	move.l	#IIePB_T80,d0
	cmp.b	#2,IIeDHMix
	bne	.put
	move.l	#IIePB_M40,d0
	bra	.put
.m42	move.w	IIeDHBase,d1
	lsr.w	#8,d1
	cmp.w	d1,d2
	blo	.put
	add.w	#$20,d1
	cmp.w	d1,d2
	bhs	.put
	move.l	#IIePB_MH,d0
.put	move.l	d0,(a0,d2.w*4)
	lea	IIeInst,a1
	move.l	d0,(a1,d2.w*4)
	addq.w	#1,d2
	cmp.w	IIeRmHi,d2
	blo	.lp
	movem.l	(sp)+,d0-d3/a0-a1
	rts

* Write handlers (from PUTBYTE: a0 = address, d1 = byte).
	CNOP	0,4
IIePB_AuxBehind:				;aux write, the view shows main
	move.l	IIeOther,a1
	move.b	d1,(a1,a0.l)
	rts

* IIeLazyOn - remap as usual, then give every page that follows RAMRD /
* RAMWRT the IIePB_Lazy entry. Any remap ends it (IIeRemapR).
* Pages shown as 80 columns / double hires keep IIePB_T80 / IIePB_DH; for
* them (and the redraws) IIeLazyUpdR / W keep IIePageR / IIePageW right.
IIeLazyOn:
	move.l	Cycles,IIeLzLast		;(6502 task: a flip just happened)
	bsr	IIeRemap
IIeLazyOnNR:					;(v1.0: IIeChkVid - just remapped)
	movem.l	d0-d2/a0-a1,-(sp)
	lea	IIeLazyRW,a0
	moveq.l	#$c0/4-1,d0
.cl	clr.l	(a0)+
	dbf	d0,.cl
	moveq.l	#2,d2
.lp	tst.b	IIe80Store			;80STORE pages follow PAGE2
	beq.b	.rw
	cmp.w	#4,d2
	blo.b	.rw
	cmp.w	#8,d2
	blo.b	.nx
	cmp.w	#$20,d2
	blo.b	.rw
	cmp.w	#$40,d2
	bhs.b	.rw
	btst.b	#3,VidMode
	bne.b	.nx
.rw	lea	IIeLazyRW,a0
	st	(a0,d2.w)
	lea	IIeInst,a0
	move.l	(a0,d2.w*4),d0
	cmp.l	#IIePB_DH,d0
	beq.b	.nx
	cmp.l	#IIePB_T80,d0
	beq.b	.nx
	cmp.l	#IIePB_T80Mix,d0
	beq.b	.nx
	cmp.l	#IIePB_MH,d0
	beq.b	.nx
	cmp.l	#IIePB_M40,d0
	beq.b	.nx
	cmp.l	#IIePB_C40,d0
	beq.b	.nx
	cmp.l	#IIePB_FB,d0
	beq.b	.nx
	move.l	#IIePB_Lazy,(a0,d2.w*4)
	lea	PBPageList,a0
	move.l	#IIePB_Lazy,(a0,d2.w*4)
.nx	addq.w	#1,d2
	cmp.w	#$c0,d2
	blo	.lp
	st	IIeLazyAll			;v1.0: all video pages lazy?
	lea	IIeLazyRW+4,a0			;  (IIeLazyFill: no masks then)
	moveq.l	#-1,d0
	cmp.l	(a0)+,d0
	bne.b	.ns
	cmp.l	(a0)+,d0
	bne.b	.ns
	lea	IIeLazyRW+$20,a0
	moveq.l	#$40/4-1,d1
.al	cmp.l	(a0)+,d0
	dbne	d1,.al
	beq.b	.as
.ns	sf	IIeLazyAll
.as	st	IIeLazy
	movem.l	(sp)+,d0-d2/a0-a1
	rts

* IIeLazyUpdR / IIeLazyUpdW - lazy flip: IIePageR (RAMRD flipped) or
* IIePageW (RAMWRT) of the pages that follow it, only needed while 80
* columns / double hires show. Each flip changes one of the two; IIeRemap
* set both when lazy began. Four pages at a time (IIeLazyRW bytes are $FF
* or 0); all four lazy is the usual case.
IIeLazyUpdR:
	tst.b	IIe80Disp
	beq	IIeLazyX
	movem.l	d1/a1,-(sp)
	move.b	IIeRamRd,d1
	lea	IIePageR,a1
	bra.b	IIeLazyFill
IIeLazyUpdW:
	tst.b	IIe80Disp
	beq	IIeLazyX
	movem.l	d1/a1,-(sp)
	move.b	IIeRamWrt,d1
	lea	IIePageW,a1
IIeLazyFill:					;v1.0: only the video pages
	and.l	#1,d1				;  ($04-$0B, $20-$5F): nothing
	mulu.l	#$01010101,d1			;  reads the others' entries while
	tst.b	IIeLazyAll			;  lazy, and leaving lazy mode
	beq.b	.some				;  (IIeRemapR) sets them all again
	move.l	d1,4(a1)			;all of them lazy (the usual case):
	move.l	d1,8(a1)			;  no masks
	lea	$20(a1),a1
	REPT	$40/4
	move.l	d1,(a1)+
	ENDR
	movem.l	(sp)+,d1/a1
	moveq.l	#0,d0
	rts
.some	movem.l	d3-d4/a0,-(sp)
	lea	IIeLazyRW+4,a0
	addq.l	#4,a1
	moveq.l	#8/4-1,d0
	bsr.b	IIeLazyRun
	lea	IIeLazyRW+$20,a0
	lea	$20-$0c(a1),a1
	moveq.l	#$40/4-1,d0
	bsr.b	IIeLazyRun
	movem.l	(sp)+,d3-d4/a0
	movem.l	(sp)+,d1/a1
	moveq.l	#0,d0
	rts
IIeLazyRun:					;d0+1 groups of four pages
.lp	move.l	(a0)+,d3			;mask: the lazy pages
	beq.b	.nx
	cmp.l	#$ffffffff,d3
	bne.b	.part
	move.l	d1,(a1)
	bra.b	.nx
.part	move.l	d3,d4
	not.l	d4
	and.l	d4,(a1)
	and.l	d1,d3
	or.l	d3,(a1)
.nx	addq.l	#4,a1
	dbf	d0,.lp
	rts
IIeLazyX
	moveq.l	#0,d0
	rts

* IIePB_Lazy - the write table entry IIeApplyPB would pick, chosen per write.
	CNOP	0,4
* (Only on pages that follow RAMRD / RAMWRT: there the view shows RAMRD's
* bank, IIePageR is stale while lazy.)
IIePB_Lazy:
	tst.b	IIeRamRd
	bne.b	.raux
	tst.b	IIeRamWrt
	bne	IIePB_AuxBehind			;read main, write aux
	move.l	a0,d0				;main / main: Kralian's entry
	lsr.w	#8,d0
	lea	IIeSaved,a1
	move.l	(a1,d0.w*4),d0
	beq.b	.direct
	move.l	d0,a1
	jmp	(a1)
.raux	tst.b	IIeRamWrt
	beq.b	IIePB_MainBehind		;read aux, write main
.direct	move.b	d1,(Mem_Ptr,a0.l)
	rts

* IIePB_MainBehind - main write while the view shows aux there: main is in
* the other buffer.
	CNOP	0,4
IIePB_MainBehind:
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIeSaved,a1
	move.l	(a1,d0.w*4),d0			;Kralian's entry for this page
	bne.b	.vid
	move.l	IIeOther,a1
	move.b	d1,(a1,a0.l)
	rts
.vid	move.l	Mem_Ptr,-(sp)			;video page: plot it, with Mem_Ptr
	move.l	IIeOther,Mem_Ptr		;  on the other buffer
	move.l	d0,a1
	jsr	(a1)
	move.l	(sp)+,Mem_Ptr
	rts

* IIeChkVid - ChkVid in //e mode (AppleII.s branches here).
* v1.0: lazy mode is back on at once afterwards (IIeLazyOn). It used to
* stay off until 8 more quick RAMRD / RAMWRT flips, each a full remap:
* Airheart switches video modes several times a second and flips RAMRD /
* RAMWRT thousands of times - ~100 full remaps a second.
IIeChkVid:
	tst.b	IIeLazy
	beq.b	IIeChkVidN
	bsr.b	IIeChkVidN			;(ends lazy mode: IIeRemap; the
	tst.b	IIeLazy				;  video pages' entries are set
	bne.b	.x				;  again after ChkVid0, so no
	move.l	Cycles,d0			;  second remap is needed)
	sub.l	IIeLzLast,d0			;Only while the program still flips
	cmp.l	#LZ_KEEP,d0			;  (the last lazy flip is recent):
	bhs.b	.x0				;  else every later video switch
	bra	IIeLazyOnNR			;  would be a full remap for good
.x0	moveq.l	#0,d0
.x	rts
LZ_KEEP	EQU	200000				;Apple cycles, 0.2 s (Wings of Fury
						;  needs more than a frame)
IIeChkVidN:
	tst.b	IIeLazy				;lazy: IIeVidAux / IIePageR stale
	beq.b	.nl
	bsr	IIeRemap
.nl	tst.b	IIeForceMain			;already all-main (inside a redraw)
	bne.b	.in
	tst.b	IIeVidAux
	bne.b	.force
.in
	bsr	ChkVid0
	tst.b	MidOn				;mid-line picture: no mode set, no
	beq.b	.nm				;  entry changed (but when it began:
	tst.b	MidApply			;  both hires pages' entries)
	beq.b	.mid
	sf	MidApply
.nm	tst.b	IIeLazy
	bne.b	.all
	move.w	#4,IIeRmLo			;ChkVid0 changes the video pages'
	move.w	#$60,IIeRmHi			;  entries only ($04-$0B, $20-$5F;
	bsr	IIeApplyPBR			;  demos switch hundreds of times
	bra	IIe80Upd			;  a frame)
.all	bsr	IIeApplyPB
.mid	bra	IIe80Upd
.force	st	IIeForceMain
	bsr	IIeRemap
	bsr	ChkVid0
	sf	IIeForceMain
	bsr	IIeRemap
	bra	IIe80Upd

* IIeRefresh - RefreshVideo in //e mode: all-main while it redraws.
IIeRefresh:
	tst.b	IIeLazy
	beq.b	.nl
	bsr	IIeRemap
.nl	tst.b	IIeVidAux
	beq.b	.plain
	st	IIeForceMain
	bsr	IIeRemap
	bsr	RefreshVideo0
	sf	IIeForceMain
	bsr	IIeRemap
	bra.b	.t80
.plain	bsr	RefreshVideo0
.t80	st	IIe80Redo			;(the main screen came to the front)
	bra	IIe80Upd

*------------------------------- 80 columns ------------------------------
* Step 3. 80-column text lives on its own screen: 640x200, 1 bitplane,
* opened behind the main one (IIeOpen80, main task). IIe80Upd brings it to
* the front while 80COL is on in text mode; the keyboard stays with A2's
* window. Even columns come from aux memory, odd ones from main, at the
* same text page 1 address. While it shows, writes to $0400-$07FF in either
* bank go through IIePB_T80, which stores the byte and draws the cell.
* $40-$7F show inverse (ALTCHARSET lowercase; flashing shown steady).

IIeOpen80:
	movem.l	d0-d3/a0-a2/a6,-(sp)
	tst.l	IIeBuf1
	beq	.x				;no aux memory: no 80 columns
	move.l	MyScreen,a0
	lea	sc_ViewPort(a0),a0
	CALLGRAF GetVPModeID
	cmp.l	#INVALID_ID,d0
	bne.b	.id
	moveq.l	#0,d0
.id	and.l	#MONITOR_ID_MASK,d0
	or.l	#HIRES_KEY,d0			;hires on the same monitor
	move.l	d0,.tags+4
	sub.l	a0,a0
	lea	.tags,a1
	CALLINT	OpenScreenTagList
	move.l	d0,T80Screen
	beq	.x
	lea	T80Cols,a1
	bsr	HiPalette
	move.l	T80Screen,a0
	move.l	sc_RastPort+rp_BitMap(a0),a0
	move.w	bm_BytesPerRow(a0),T80Bpr
	move.l	bm_Planes(a0),T80Plane
	lea	bm_Planes(a0),a0		;v1.0 step 4: all four planes
	lea	HiPlanes,a1
	lea	DHSet1,a2
	moveq.l	#4-1,d1
.hp	move.l	(a0),(a1)+
	move.l	(a0)+,(a2)+
	dbf	d1,.hp
	moveq.l	#0,d0				;double hires page 2's own planes
	move.w	T80Bpr,d0			;  (none: page flips redraw, as
	mulu.w	#LINES,d0			;  before)
	move.l	d0,d2
	lsl.l	#2,d0
	move.l	d0,DHMemSize
	move.l	#MEMF_CHIP!MEMF_CLEAR,d1
	CALLEXEC AllocMem
	move.l	d0,DHMem
	beq.b	.nod
	lea	DHSet2,a1
	moveq.l	#4-1,d1
.d2	move.l	d0,(a1)+
	add.l	d2,d0
	dbf	d1,.d2
.nod

	move.l	T80Screen,a0			;drive lights green there too
	jsr	LedCopperFor
	bsr	MHBuild				;mono hires pixel table
	lea	T80Tbl,a0			;text page offset -> cell offset
	moveq.l	#0,d2				;offs $000-$3FF
.tb	move.w	d2,d0
	and.w	#$7f,d0				;position in its 128-byte group
	cmp.w	#120,d0
	bhs.b	.hole
	ext.l	d0
	divu.w	#40,d0				;d0 = third (row/8), hi = k
	move.l	d0,d1
	swap	d1				;d1 = k (column pair)
	mulu.w	#8,d0
	move.w	d2,d3
	lsr.w	#7,d3				;group 0-7
	add.w	d3,d0				;d0 = text row 0-23
	mulu.w	#8,d0
	mulu.w	T80Bpr,d0			;first raster line of the row
	add.w	d1,d1				;two columns per pair
	add.w	d1,d0
	move.w	d0,(a0)+
	bra.b	.tn
.hole	move.w	#-1,(a0)+			;screen holes: not shown
.tn	addq.w	#1,d2
	cmp.w	#$400,d2
	blo.b	.tb
.x	movem.l	(sp)+,d0-d3/a0-a2/a6
	rts
.tags	dc.l	SA_DisplayID,0
	dc.l	SA_Width,640,SA_Height,LINES,SA_Depth,4
	dc.l	SA_Behind,1,SA_Quiet,1,SA_ShowTitle,0
	dc.l	SA_Type,CUSTOMSCREEN,SA_Draggable,0
	dc.l	TAG_END

* HiPalette - a1 -> 16 RGB4 words for the hires screen
HiPalette:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	move.l	T80Screen,a0
	lea	sc_ViewPort(a0),a0
	moveq.l	#16,d0
	CALLGRAF LoadRGB4
	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

* IIe80Upd - which hires-screen mode to show (IIe80Disp):
*   1 = 80-column text   (80COL, TEXT)
*   2 = double hires     (80COL, HIRES, graphics, DHIRES - $C05E)
*   0 = neither: the main screen
IIe80Upd:
	tst.b	IIeLazy				;(redraws read IIePageR)
	beq.b	.nl
	bsr	IIeRemap
.nl	movem.l	d0-d1/a0-a1/a6,-(sp)
	moveq.l	#0,d0
	tst.l	T80Screen
	beq	.w
	tst.b	IIe80Col
	beq.b	.mh
	moveq.l	#1,d0
	btst.b	#0,VidMode			;text mode?
	bne	.w
	moveq.l	#0,d0
	btst.b	#3,VidMode			;hires?
	beq.b	.m3
	tst.b	IIeDHires
	beq.b	.m3
	moveq.l	#2,d0
	bra	.w
.m3	btst.b	#1,VidMode			;80 col + mixed lores / hires:
	beq.b	.mh				;  the text rows under the picture
	moveq.l	#3,d0
.mh	tst.b	PrefCRgb			;RGB card, 80COL off, double
	beq.b	.mh0				;  hires switched on:
	tst.b	IIe80Col			;  (80 columns keep modes 0-3)
	bne.b	.mh0
	tst.b	IIeDHires
	beq.b	.mh0
	moveq.l	#5,d0				;text: coloured text, mode 5
	btst.b	#0,VidMode
	bne	.w
	moveq.l	#6,d0				;hires: foreground/background
	btst.b	#3,VidMode			;  hires, mode 6
	bne	.w
	moveq.l	#0,d0				;lores + MIXED on page 1: the
	btst.b	#1,VidMode			;  text rows in colour under
	beq.b	.mh0				;  the picture, mode 7
	btst.b	#2,VidMode
	bne.b	.mh0
	moveq.l	#7,d0
	bra	.w
.mh0	tst.b	PrefMono			;Monochrome + hires: mode 4
	beq.b	.w
	btst.b	#0,VidMode
	bne.b	.w
	btst.b	#3,VidMode
	beq.b	.w
	btst.b	#1,VidMode			;(mixed on page 2: as before)
	beq.b	.m4
	btst.b	#2,VidMode
	bne.b	.w
.m4	moveq.l	#4,d0
.w	move.w	#$2000,d1			;double hires page shown
	btst.b	#2,VidMode
	beq.b	.pg
	move.w	#$4000,d1
.pg	clr.b	IIeMixN				;double hires / mono hires + MIXED?
	cmp.b	#6,d0
	bne.b	.pg6
	btst.b	#1,VidMode
	beq.b	.pm
	move.b	#3,IIeMixN			;3: coloured 40-column text rows
	bra.b	.pm
.pg6	cmp.b	#2,d0
	beq.b	.mq
	cmp.b	#4,d0
	bne.b	.pm
.mq	btst.b	#1,VidMode
	beq.b	.pm
	st	IIeMixN				;$ff: 80-column text rows
	cmp.b	#4,d0
	bne.b	.pm
	tst.b	IIe80Col
	bne.b	.pm
	move.b	#2,IIeMixN			;2: 40-column text rows (M40Plot)
.pm	exg	d0,a0				;(exg keeps the flags)
	move.b	IIeMixN,d0
	cmp.b	IIeDHMix,d0
	exg	d0,a0
	bne.b	.chg
	tst.b	IIe80Redo
	bne.b	.chg
	cmp.b	IIe80Disp,d0
	bne.b	.chg
	cmp.b	#2,d0				;same mode: a page flip?
	beq.b	.pf
	cmp.b	#5,d0
	beq.b	.pf
	cmp.b	#6,d0
	beq.b	.pf
	cmp.b	#4,d0
	bne	.x
.pf	cmp.w	IIeDHBase,d1
	beq	.x
	tst.b	DH2On				;both double hires pages kept:
	bne	.flip				;  show the other set
.chg	sf	IIe80Redo
	tst.b	d0				;the 640-wide screen: no split
	beq.b	.ns
	jsr	SplitQuiet
.ns
	move.b	IIeMixN,IIeDHMix
	move.b	IIe80Disp,d1
	move.b	d0,IIe80Disp
	move.w	#$2000,IIeDHBase
	btst.b	#2,VidMode
	beq.b	.pg2
	move.w	#$4000,IIeDHBase
.pg2	bsr	T80Place			;mode 3: below the main screen
	sf	DHOk1				;(both sets drawn again from now)
	sf	DHOk2
	sf	DH2On
	cmp.b	#2,d0				;double hires, full screen: keep
	bne.b	.n2				;  both pages (DH2On), show the
	tst.b	IIeDHMix			;  set of the page shown
	bne.b	.n2
	tst.l	DHMem
	beq.b	.n2
	st	DH2On
	bsr	DHPageSet
	bsr	DHShow
	st	(a0)				;(.dh draws it now)
.n2	tst.b	d0
	beq	.off
	cmp.b	#3,d0
	beq	.mx
	cmp.b	#7,d0
	beq	.mx
	cmp.b	#2,d0
	beq.b	.dh
	cmp.b	#4,d0
	beq	.mh4
	cmp.b	#5,d0
	beq	.c40
	cmp.b	#6,d0
	beq	.c40
	bsr	HiClear				;80 columns: planes 1-3 empty
	lea	T80TxtCols,a1			;(text: SL7 colour in entry 1)
	bsr	HiPalette
	bsr	T80Redraw
	bra.b	.front
.dh	lea	DHCols,a1
	bsr	HiPalette
	bsr	HiClear				;(the right 80 pixels stay black)
	move.l	HiPlanes,a0
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c0	clr.l	(a0)+
	dbf	d0,.c0
	bsr	DHRedraw
	tst.b	IIeDHMix
	beq.b	.front
	bsr	T80MixRedraw			;mixed: 80-column text rows 20-23
.front	jsr	DrawLeds			;(the clears wiped them)
	move.l	T80Screen,a0
	CALLINT	ScreenToFront
	bsr	IIeApplyPB			;page writes -> IIePB_T80 / IIePB_DH
	bra.b	.x
.off	move.l	MyScreen,a0
	CALLINT	ScreenToFront
	bsr	IIeApplyPB			;back to the main-screen handlers
	st	IIeForceMain			;and redraw the main screen from main
	bsr	IIeRemap
	jsr	RefreshVideo0
	sf	IIeForceMain
	bsr	IIeRemap
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts
.flip	move.w	d1,IIeDHBase			;double hires page flip, both
	bsr	DHPageSet			;  pages kept: the other set (drawn
	bsr	DHShow				;  in full first if it may be out of
	tst.b	(a0)				;  date)
	bne.b	.fl
	st	(a0)
	bsr	DHFull
.fl	jsr	DrawLeds
	bra.b	.x
.mx	bsr	HiClear				;mode 3: plane 0 = text rows 20-23
	move.l	HiPlanes,a0			;  at its lines 0-31
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c3	clr.l	(a0)+
	dbf	d0,.c3
	lea	T80TxtCols,a1
	cmp.b	#7,IIe80Disp			;mode 7: coloured 40 columns,
	bne.b	.c3p				;  all four planes
	bsr	HiClear
	lea	DHCols,a1
.c3p	bsr	HiPalette
	bsr	IIeApplyPB			;pages $04-$07 -> IIePB_T80Mix
	st	IIeForceMain			;main screen: the picture
	bsr	IIeRemap
	jsr	RefreshVideo0
	sf	IIeForceMain
	bsr	IIeRemap
	cmp.b	#7,IIe80Disp
	bne.b	.c3r
	bsr	C40Redraw			;the coloured text rows
	bra.b	.c3l
.c3r	bsr	T80MixRedraw			;both banks' text columns
.c3l	jsr	DrawLeds
	move.l	T80Screen,a0
	CALLINT	ScreenToFront
	bra	.x
.mh4	bsr	HiClear				;mode 4: 560 hires pixels, plane 0
	move.l	HiPlanes,a0
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c4	clr.l	(a0)+
	dbf	d0,.c4
	lea	T80Cols,a1
	bsr	HiPalette
	bsr	DHRedraw
	tst.b	IIeDHMix
	beq	.front
	bsr	T80MixRedraw			;mixed: text rows 20-23
	bra	.front
.c40	lea	DHCols,a1			;mode 5: coloured 40-column text
	bsr	HiPalette
	bsr	HiClear
	move.l	HiPlanes,a0
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c5	clr.l	(a0)+
	dbf	d0,.c5
	cmp.b	#6,IIe80Disp			;mode 6: the picture, then its
	bne.b	.c5t				;  text rows if mixed
	bsr	FBRedraw
.c5t	bsr	C40Redraw
	bra	.front

* T80Place - the 640-wide screen at the main screen's top, or (mode 3,
* d0 = 3) 160 lines lower so the main screen's picture shows above it.
T80Place:
	movem.l	d0-d4/a0-a1/a6,-(sp)
	tst.l	T80Screen
	beq.b	.x
	move.l	MyScreen,a0
	move.w	sc_TopEdge(a0),d2
	cmp.b	#3,d0
	beq.b	.lo
	cmp.b	#7,d0
	bne.b	.t
.lo	add.w	#160,d2
.t	move.l	T80Screen,a0
	cmp.w	sc_TopEdge(a0),d2
	beq.b	.x
	ext.l	d2
	moveq.l	#0,d1
	move.w	sc_LeftEdge(a0),d1
	ext.l	d1
	moveq.l	#1+4,d0				;SPOS_ABSOLUTE + SPOS_FORCEDRAG
	moveq.l	#0,d3
	moveq.l	#0,d4
	CALLINT	ScreenPosition
.x	movem.l	(sp)+,d0-d4/a0-a1/a6
	rts

* IIePB_T80Mix - text page 1 write in mode 3: the main screen's handler
* (lores graphics / its text rows), then the 80-column cell.
	CNOP	0,4
IIePB_T80Mix:
	move.l	a0,d0
	lsr.w	#8,d0
	movem.l	d1/a0,-(sp)
	lea	IIeUnder-4*4,a1
	move.l	(a1,d0.w*4),d0
	bne.b	.call
	move.b	d1,(Mem_Ptr,a0.l)		;aux / aux: plain
	bra.b	.pl
.call	move.l	d0,a1
	jsr	(a1)
.pl	movem.l	(sp)+,d1/a0
	cmp.b	#7,IIe80Disp			;mode 7: the coloured 40-column cell
	beq	C40Plot
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),d0			;0 main -> odd column, 1 aux -> even
	eor.b	#1,d0
	and.l	#1,d0
	bra	T80Plot

* HiClear - clear bitplanes 1-3 of the hires screen
HiClear:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	HiPlanes+4,a1
	moveq.l	#3-1,d2
.p	move.l	(a1)+,a0
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c	clr.l	(a0)+
	dbf	d0,.c
	dbf	d2,.p
	movem.l	(sp)+,d0-d2/a0-a1
	rts

*------------------------------- double hires ----------------------------
* Step 4. 560x192: each memory bit is one hires pixel, bytes in the order
* aux, main, aux, main along a line (7 bits each, bit 0 first); every 4
* bits form one of 16 colours (first bit = colour bit 0), shown 4 pixels
* wide - the usual 140x192 colour picture. One write redraws its group of
* 4 bytes (2 columns = 28 pixels = 7 colours) with BFINS into 4 planes.

* DHByte - d0 = address, d1 = 0 main / 1 aux -> d0 = that bank's byte
DHByte:
	bsr.b	DHByteR
	and.l	#$7f,d0
	rts
DHByteR:					;the same, all 8 bits
	movem.l	d2/a0,-(sp)
	move.l	d0,d2
	lsr.w	#8,d2
	lea	IIePageR,a0
	cmp.b	(a0,d2.w),d1
	bne.b	.sh
	move.l	Mem_PtrVar,a0
	bra.b	.rd
.sh	move.l	IIeOther,a0			;the other bank: other buffer
.rd	move.b	(a0,d0.l),d0
	and.l	#$ff,d0
	movem.l	(sp)+,d2/a0
	rts

* DHAddr - a0 = address in the shown page -> d0 = line 0-191,
* d1 = column pair 0-19, a0 = address of the pair. Carry set: not shown.
* (uses d2-d3 too; DHGroup saves them)
DHAddr:
	moveq.l	#0,d0
	move.w	a0,d0
	tst.b	DH2On				;both pages kept: either page,
	bne.b	.two				;  into its own set (DHDraw)
	move.l	#HiPlanes,DHDraw
	sub.w	IIeDHBase,d0			;offset in the page
	cmp.w	#$2000,d0
	bhs.b	.no
	bra.b	.in
.two	sub.w	#$2000,d0
	cmp.w	#$4000,d0
	bhs.b	.no
	move.l	#DHSet1,DHDraw
	cmp.w	#$2000,d0
	blo.b	.in
	sub.w	#$2000,d0
	move.l	#DHSet2,DHDraw
.in	moveq.l	#0,d1
	move.w	d0,d1
	and.w	#$7f,d1				;position in its 128-byte group
	cmp.w	#120,d1
	bhs.b	.no				;screen hole
	divu.w	#40,d1				;d1.w = third, high word = column
	move.l	d1,d2
	swap	d2
	and.l	#$ffff,d2			;d2 = column 0-39
	and.l	#$ffff,d1
	lsl.w	#6,d1				;third * 64
	move.w	d0,d3
	lsr.w	#7,d3
	and.w	#7,d3
	lsl.w	#3,d3				;+ group * 8
	add.w	d3,d1
	lsr.w	#8,d0
	lsr.w	#2,d0
	and.w	#7,d0				;+ offset >> 10
	add.w	d1,d0				;d0 = line 0-191
	move.l	d2,d1
	and.w	#1,d1
	sub.w	d1,a0				;a0 = address of the even column
	move.l	d2,d1
	lsr.w	#1,d1				;d1 = column pair 0-19
	andi.b	#$fe,ccr			;carry clear
	rts
.no	ori.b	#1,ccr
	rts

* DHGroup - redraw the group containing address a0
DHGroup:
	movem.l	d0-d7/a0-a2,-(sp)
	bsr	DHAddr
	bcs	.x
	cmp.w	#160,d0				;mixed: rows 20-23 are text
	blo.b	.ln
	tst.b	IIeDHMix
	bne	.x
.ln	move.l	d0,d6				;line
	move.l	d1,d7				;pair
	move.l	a0,a2				;address of the pair
	lea	DHRaw,a1			;the 4 bytes: aux, main, aux, main
	move.l	a2,d0
	moveq.l	#1,d1
	bsr	DHByteR
	move.b	d0,(a1)+
	move.l	a2,d0
	moveq.l	#0,d1
	bsr	DHByteR
	move.b	d0,(a1)+
	move.l	a2,d0
	addq.l	#1,d0
	moveq.l	#1,d1
	bsr	DHByteR
	move.b	d0,(a1)+
	move.l	a2,d0
	addq.l	#1,d0
	moveq.l	#0,d1
	bsr	DHByteR
	move.b	d0,(a1)+
	moveq.l	#0,d2				;28-bit stream, first pixel = bit 0
	moveq.l	#4-1,d1
.pk	lsl.l	#7,d2
	moveq.l	#0,d0
	move.b	-(a1),d0
	and.b	#$7f,d0
	or.l	d0,d2
	dbf	d1,.pk
	sf	DHMixF
	tst.b	PrefMono			;Monochrome: 560 pixels, each bit
	bne.b	.mono				;  one white pixel (Mouse Desk,
	tst.b	PrefCRgb			;  GEOS, Publish It!)
	beq	.col
	move.b	RgbMode,d0			;RGB card: 0 = 140 colours,
	beq	.col				;  1 = 160, 2 = mixed, 3 = 560 b/w
	cmp.b	#3,d0
	beq.b	.mono
	cmp.b	#1,d0
	beq.b	.m160
	st	DHMixF				;mixed: colour first, then the
	bra	.col				;  bytes with bit 7 clear as b/w
.mono	moveq.l	#0,d3
	moveq.l	#28-1,d1
.rv	lsr.l	#1,d2				;first pixel -> bit 27
	addx.l	d3,d3
	dbf	d1,.rv
	move.l	d3,d4				;pen 15 = white
	move.l	d3,d5
	move.l	d3,a1
	bra	.put
* 160 colours a line: two 4-bit pixels a byte, 3 and 4 dots wide in turn
.m160	movem.l	d6-d7,-(sp)
	moveq.l	#0,d3
	moveq.l	#0,d4
	moveq.l	#0,d5
	sub.l	a1,a1
	lea	DHRaw,a2
	moveq.l	#0,d2
	moveq.l	#8-1,d7
.q	btst	#0,d7
	beq.b	.qh
	move.b	(a2)+,d2			;low nibble first
	moveq.l	#3,d6
	bra.b	.qc
.qh	lsr.b	#4,d2
	moveq.l	#4,d6
.qc	move.w	d2,d0
	and.w	#$f,d0				;160 mode: the nibble is the
	moveq.l	#1,d1				;  colour number itself
	lsl.w	d6,d1
	subq.w	#1,d1				;d1 = the pixel's dots
	lsl.l	d6,d3
	btst	#0,d0
	beq.b	.q1
	or.b	d1,d3
.q1	lsl.l	d6,d4
	btst	#1,d0
	beq.b	.q2
	or.b	d1,d4
.q2	lsl.l	d6,d5
	btst	#2,d0
	beq.b	.q3
	or.b	d1,d5
.q3	exg	d3,a1
	lsl.l	d6,d3
	btst	#3,d0
	beq.b	.q4
	or.b	d1,d3
.q4	exg	d3,a1
	dbf	d7,.q
	movem.l	(sp)+,d6-d7
	bra	.put
.col	moveq.l	#0,d3				;planes 0..3, 28 bits each,
	moveq.l	#0,d4				;  leftmost pixel = bit 27
	moveq.l	#0,d5
	sub.l	a1,a1
	moveq.l	#7-1,d1				;7 colours
.k	lsl.l	#4,d3
	lsl.l	#4,d4
	lsl.l	#4,d5
	move.l	a1,d0
	lsl.l	#4,d0
	move.l	d0,a1
	move.l	d2,d0
	and.w	#$f,d0
	lea	DHMap,a0
	move.b	(a0,d0.w),d0			;colour -> palette pen
	btst	#0,d0
	beq.b	.b1
	or.b	#$f,d3
.b1	btst	#1,d0
	beq.b	.b2
	or.b	#$f,d4
.b2	btst	#2,d0
	beq.b	.b3
	or.b	#$f,d5
.b3	btst	#3,d0
	beq.b	.b4
	move.l	a1,d0
	or.b	#$f,d0
	move.l	d0,a1
.b4	lsr.l	#4,d2
	dbf	d1,.k
	tst.b	DHMixF
	beq.b	.put
	movem.l	d6-d7,-(sp)			;mixed: d2 = the 28 dots as b/w,
	lea	DHRaw,a0			;  d0 = which of them are b/w
	moveq.l	#0,d2
	moveq.l	#0,d0
	moveq.l	#4-1,d7
.mb	move.b	(a0)+,d1
	lsl.l	#7,d0
	tst.b	d1
	bmi.b	.mc				;bit 7 set: a colour byte
	or.b	#$7f,d0
.mc	moveq.l	#7-1,d6
.mw	lsr.b	#1,d1
	addx.l	d2,d2
	dbf	d6,.mw
	dbf	d7,.mb
	movem.l	(sp)+,d6-d7
	and.l	d0,d2
	not.l	d0
	and.l	d0,d3
	or.l	d2,d3
	and.l	d0,d4
	or.l	d2,d4
	and.l	d0,d5
	or.l	d2,d5
	move.l	a1,d1
	and.l	d0,d1
	or.l	d2,d1
	move.l	d1,a1
.put	move.w	T80Bpr,d0			;line address in each plane
	mulu.w	d6,d0
	mulu.w	#28,d7				;bit offset of the group
	move.l	DHDraw,a2			;(the shown planes, or the page's
						;  own set: DHAddr)
	move.l	(a2)+,a0
	add.l	d0,a0
	bfins	d3,(a0){d7:28}
	move.l	(a2)+,a0
	add.l	d0,a0
	bfins	d4,(a0){d7:28}
	move.l	(a2)+,a0
	add.l	d0,a0
	bfins	d5,(a0){d7:28}
	move.l	(a2)+,a0
	add.l	d0,a0
	move.l	a1,d1
	bfins	d1,(a0){d7:28}
.x	movem.l	(sp)+,d0-d7/a0-a2
	rts

* DHShow - a1 -> a set of four planes: show it on the 640-wide screen (its
* viewport's bitmap, ScrollVPort) and draw there from now on (HiPlanes,
* T80Plane). Double hires page flips with both pages kept (DH2On).
DHShow:
	movem.l	d0-d1/a0-a2/a6,-(sp)
	lea	HiPlanes,a0
	move.l	T80Screen,a2
	lea	sc_ViewPort(a2),a2
	move.l	vp_RasInfo(a2),a6
	move.l	ri_BitMap(a6),a6
	lea	bm_Planes(a6),a6
	move.l	(a1),T80Plane
	moveq.l	#4-1,d1
.c	move.l	(a1),(a0)+
	move.l	(a1)+,(a6)+
	dbf	d1,.c
	move.l	a2,a0
	CALLGRAF ScrollVPort
	movem.l	(sp)+,d0-d1/a0-a2/a6
	rts

* DHPageSet - a1 = the set of the page shown (IIeDHBase), a0 = its
* DHOk flag
DHPageSet:
	lea	DHSet1,a1
	lea	DHOk1,a0
	cmp.w	#$2000,IIeDHBase
	beq.b	.x
	lea	DHSet2,a1
	lea	DHOk2,a0
.x	rts

* DHFull - clear the shown planes and draw the shown page into them
DHFull:
	movem.l	d0/a0,-(sp)
	bsr	HiClear
	move.l	HiPlanes,a0
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.c	clr.l	(a0)+
	dbf	d0,.c
	bsr	DHRedraw
	movem.l	(sp)+,d0/a0
	rts

* DHRedraw - every group of the shown page
DHRedraw:
	movem.l	d0-d2/a0,-(sp)
	moveq.l	#0,d2
	move.w	IIeDHBase,d2
.lp	move.l	d2,a0
	move.l	d2,d0
	and.w	#$7f,d0
	cmp.w	#120,d0
	bhs.b	.n				;screen hole
	btst	#0,d2
	bne.b	.n				;one call per pair
	cmp.b	#4,IIe80Disp
	beq.b	.mh
	bsr	DHGroup
	bra.b	.n
.mh	bsr	MHDraw				;(mono hires: 2 columns a call too)
.n	addq.l	#1,d2
	move.w	IIeDHBase,d0
	add.w	#$2000,d0
	cmp.w	d0,d2
	blo.b	.lp
	movem.l	(sp)+,d0-d2/a0
	rts

* IIePB_DH - double hires page write (a0 address, d1 byte)
	CNOP	0,4
IIePB_DH:
	movem.l	d2,-(sp)
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),d2			;write bank
	lea	IIePageR,a1
	cmp.b	(a1,d0.w),d2
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)		;the bank in Mem
	bra.b	.pl
.sh	move.l	IIeOther,a1			;the other bank: other buffer
	move.b	d1,(a1,a0.l)
* The group is drawn at the next tick (DHFlush), once however many of its
* bytes were written - a fill writes each group's 4 bytes, often many
* times. Without speed regulation there is no tick: draw it now.
.pl	tst.l	WaitCycPerFrame
	bmi.b	.now
	move.l	a0,d0
	sub.l	#$2000,d0
	cmp.l	#$4000,d0
	bhs.b	.now				;(not $2000-$5FFF: never)
	lsr.w	#1,d0				;one mark per pair of columns
	lea	DHMark,a1
	tst.b	(a1,d0.w)
	bne.b	.x				;already waiting
	st	(a1,d0.w)
	move.w	DHPend,d2
	lea	DHList,a1
	move.w	d0,(a1,d2.w*2)
	addq.w	#1,d2
	move.w	d2,DHPend
.x	movem.l	(sp)+,d2
	rts
.now	bsr	DHGroup
	movem.l	(sp)+,d2
	rts

* DHFlush - from IIeTick: draw the groups written since the last tick
* (only while double hires is on screen; otherwise forget them).
DHFlush:
	move.w	DHPend,d0
	beq.b	.x
	movem.l	d0-d2/a0-a2,-(sp)
	lea	DHList,a1
	lea	DHMark,a2
	move.w	d0,d2
	subq.w	#1,d2
	clr.w	DHPend
	moveq.l	#0,d1
.lp	move.w	(a1)+,d1
	clr.b	(a2,d1.l)
	cmp.b	#2,IIe80Disp
	bne.b	.n
	move.l	d1,d0
	add.l	d0,d0
	add.l	#$2000,d0
	move.l	d0,a0
	bsr	DHGroup
.n	dbf	d2,.lp
	movem.l	(sp)+,d0-d2/a0-a2
.x	rts

*------------------------------- mono hires ------------------------------
* Monochrome and plain hires (IIe80Disp 4): the picture goes on the
* 640-wide screen as the 560 positions a monochrome monitor shows. Each
* of a byte's 7 bits is 2 pixels wide; a byte with bit 7 set comes out one
* pixel later (the half-dot shift), its first pixel then repeating the
* last one of the byte before it and its last one cut off. Plane 0 only,
* 80-column palette. Mixed: text rows 20-23 from T80Plot (80COL) or
* M40Plot (40 columns, 14 pixels a cell).

* MHBuild - MHTbl: byte -> its 14 pixels (leftmost = bit 13), shifted
MHBuild:
	movem.l	d0-d3/a0,-(sp)
	lea	MHTbl,a0
	moveq.l	#0,d0
.b	moveq.l	#0,d1
	move.w	d0,d2
	moveq.l	#7-1,d3
.i	add.w	d1,d1
	add.w	d1,d1
	lsr.w	#1,d2
	bcc.b	.z
	or.w	#3,d1
.z	dbf	d3,.i
	tst.b	d0
	bpl.b	.s
	lsr.w	#1,d1
.s	move.w	d1,(a0)+
	addq.w	#1,d0
	cmp.w	#256,d0
	blo.b	.b
	movem.l	(sp)+,d0-d3/a0
	rts

* MHDraw - draw the hires byte at address a0 and the one right of it
* (whose first pixel may come from this one).
MHDraw:
	movem.l	d0-d7/a0-a2,-(sp)
	move.l	a0,a2
	bsr	DHAddr
	bcs	.x
	cmp.w	#160,d0				;mixed: rows 20-23 are text
	blo.b	.ln
	tst.b	IIeDHMix
	bne	.x
.ln	move.l	a2,d7
	sub.l	a0,d7
	add.w	d1,d1
	add.w	d1,d7				;d7 = column 0-39
	move.w	T80Bpr,d6
	mulu.w	d0,d6
	move.l	HiPlanes,a1
	add.l	d6,a1				;a1 = the line in plane 0
	moveq.l	#2-1,d5
.c	move.l	a2,d0
	moveq.l	#0,d1
	bsr	DHByteR				;main memory's byte
	lea	MHTbl,a0
	move.w	(a0,d0.w*2),d4
	tst.b	d0
	bpl.b	.nd
	tst.w	d7
	beq.b	.nd
	move.l	a2,d0				;shifted: bit 6 of the byte before
	subq.l	#1,d0
	moveq.l	#0,d1
	bsr	DHByteR
	btst	#6,d0
	beq.b	.nd
	bset	#13,d4
.nd	move.w	d7,d0
	mulu.w	#14,d0
	bfins	d4,(a1){d0:14}
	addq.l	#1,a2
	addq.w	#1,d7
	cmp.w	#40,d7
	bhs.b	.x
	dbf	d5,.c
.x	movem.l	(sp)+,d0-d7/a0-a2
	rts

* IIePB_MH - hires page write while mono hires shows (a0 address, d1 byte)
	CNOP	0,4
IIePB_MH:
	movem.l	d2,-(sp)
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),d2			;write bank
	lea	IIePageR,a1
	cmp.b	(a1,d0.w),d2
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)		;the bank in Mem
	bra.b	.pl
.sh	move.l	IIeOther,a1			;the other bank: other buffer
	move.b	d1,(a1,a0.l)
.pl	tst.b	d2				;only main memory shows
	bne.b	.x
	bsr	MHDraw
.x	movem.l	(sp)+,d2
	rts

* IIePB_M40 - text page 1 write, mono hires mixed with 40-column text
	CNOP	0,4
IIePB_M40:
	movem.l	d2,-(sp)
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),d2
	lea	IIePageR,a1
	cmp.b	(a1,d0.w),d2
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)
	bra.b	.pl
.sh	move.l	IIeOther,a1
	move.b	d1,(a1,a0.l)
.pl	tst.b	d2
	bne.b	.x
	bsr	M40Plot
.x	movem.l	(sp)+,d2
	rts

* MixCell - redraw the text cell(s) at address a0: 80 columns or 40.
MixCell:
	cmp.b	#4,IIe80Disp
	bne	T80Cell
	cmp.b	#2,IIeDHMix
	bne	T80Cell
	move.l	a0,d0				;40 columns: main memory's character
	moveq.l	#0,d1
	bsr	DHByteR
	move.l	d0,d1
* M40Plot - a0 = text page 1 address, d1 = character: rows 20-23 as 40
* columns of 14 pixels, in line with the picture.
M40Plot:
	movem.l	d0-d6/a0-a2,-(sp)
	move.l	a0,d2
	sub.w	#$400,d2
	and.w	#$3ff,d2
	move.w	d2,d3
	and.w	#$7f,d3
	sub.w	#80,d3				;third 2 = rows 16-23
	blo	.x
	cmp.w	#40,d3
	bhs	.x				;screen hole
	lsr.w	#7,d2				;groups 4-7 = rows 20-23
	cmp.w	#4,d2
	blo	.x
	add.w	#16,d2
	lsl.w	#3,d2				;first line of the row
	mulu.w	T80Bpr,d2
	move.l	T80Plane,a2
	add.l	d2,a2
	mulu.w	#14,d3				;bit offset of the cell
	moveq.l	#0,d4
	move.b	d1,d4
	move.l	TxtSet,a1
	lea	(a1,d4.w*8),a1
	move.l	TxtSet2,a0			;flashing character: inverse in
	moveq.l	#0,d5				;  every other phase (IIeTick)
	tst.b	(a0,d4.w)
	beq.b	.nf
	tst.b	T80FlashPh
	bne.b	.nf
	moveq.l	#-1,d5
.nf	move.w	T80Bpr,d6
	ext.l	d6
	moveq.l	#8-1,d4
.ln	move.b	(a1)+,d0
	eor.b	d5,d0
	moveq.l	#0,d1
	moveq.l	#7-1,d2
.db	add.w	d1,d1
	add.w	d1,d1
	add.b	d0,d0
	bcc.b	.z
	or.w	#3,d1
.z	dbf	d2,.db
	bfins	d1,(a2){d3:14}
	add.l	d6,a2
	dbf	d4,.ln
.x	movem.l	(sp)+,d0-d6/a0-a2
	rts

* Coloured 40-column text (IIe80Disp 5, RGB card): 40-column text while
* double hires is switched on. The character comes from main memory, its
* colours from aux memory at the same address: high nibble foreground, low
* nibble background, the 16 lores colours. A cell is 16 pixels of the
* 640-wide screen, drawn into all four planes.

* IIePB_C40 - text page write (either bank) while coloured text shows
	CNOP	0,4
IIePB_C40:
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),-(sp)
	lea	IIePageR,a1
	move.b	(a1,d0.w),d0
	cmp.b	(sp)+,d0
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)		;the bank in Mem
	bra	C40Plot
.sh	move.l	IIeOther,a1			;the other bank: other buffer
	move.b	d1,(a1,a0.l)
* C40Plot - draw the cell at text address a0. Keeps all registers.
C40Plot:
	movem.l	d0-d7/a0-a3,-(sp)
	move.l	a0,a2
	move.l	a0,d2
	and.w	#$3ff,d2
	cmp.b	#7,IIe80Disp			;under lores (mode 7, the screen
	bne.b	.n7				;  160 lines down): rows 20-23,
	move.w	d2,d3				;  16-pixel cells in line with
	and.w	#$7f,d3				;  the lores blocks
	cmp.w	#80,d3
	blo	.x
	cmp.w	#120,d3
	bhs	.x
	move.w	d2,d3
	lsr.w	#7,d3
	cmp.w	#4,d3
	blo	.x
	lea	T80Tbl,a1
	move.w	(a1,d2.w*2),d2
	ext.l	d2
	move.w	T80Bpr,d3
	mulu.w	#160,d3				;row 20 is line 0 there
	sub.l	d3,d2
	move.l	#-1,C40Bit
	bra.b	.go
.n7	cmp.b	#6,IIe80Disp			;under F/B hires: rows 20-23
	bne.b	.m5				;  only, 14-pixel cells like
	tst.b	IIeDHMix			;  the picture
	beq	.x
	move.w	d2,d3
	and.w	#$7f,d3
	sub.w	#80,d3				;third 2 = rows 16-23
	blo	.x
	cmp.w	#40,d3
	bhs	.x				;screen hole
	lsr.w	#7,d2				;groups 4-7 = rows 20-23
	cmp.w	#4,d2
	blo	.x
	add.w	#16,d2
	lsl.w	#3,d2
	mulu.w	T80Bpr,d2			;the row's first line
	mulu.w	#14,d3
	move.l	d3,C40Bit			;bit offset of the cell
	bra.b	.go
.m5	lea	T80Tbl,a1
	move.w	(a1,d2.w*2),d2
	bmi	.x				;screen hole
	ext.l	d2				;d2 = offset of the cell's top line
	move.l	#-1,C40Bit			;(16-pixel cell on a word)
.go	move.l	d2,C40Off
	move.l	a2,d0
	moveq.l	#0,d1
	bsr	DHByteR				;main: the character
	move.l	d0,d4
	move.l	a2,d0
	moveq.l	#1,d1
	bsr	DHByteR				;aux: its colours
	move.l	d0,d7
	move.l	TxtSet,a1
	lea	(a1,d4.w*8),a1
	moveq.l	#0,d5
	move.l	TxtSet2,a0			;flashing: inverse every other phase
	tst.b	(a0,d4.w)
	beq.b	.nf
	tst.b	T80FlashPh
	bne.b	.nf
	moveq.l	#-1,d5
.nf	lea	C40Buf,a0			;the 8 lines, pixels doubled
	moveq.l	#8-1,d4
.ln	move.b	(a1)+,d0
	eor.b	d5,d0
	moveq.l	#0,d1
	moveq.l	#8-1,d3
.db	add.w	d1,d1
	add.w	d1,d1
	add.b	d0,d0
	bcc.b	.z
	or.w	#3,d1
.z	dbf	d3,.db
	move.w	d1,(a0)+
	dbf	d4,.ln
	move.w	T80Bpr,d6
	ext.l	d6
	lea	HiPlanes,a3
	move.l	C40Off,a2
	move.l	C40Bit,d2
	moveq.l	#0,d3				;plane = colour bit
.pl	move.l	(a3)+,a0
	add.l	a2,a0
	lea	C40Buf,a1
	moveq.l	#0,d4				;d4 = background has this bit
	btst	d3,d7
	beq.b	.nb
	moveq.l	#-1,d4
.nb	moveq.l	#0,d5				;d5 = foreground has it
	move.w	d3,d0
	addq.w	#4,d0
	btst	d0,d7
	beq.b	.ng
	moveq.l	#-1,d5
.ng	eor.w	d4,d5				;(glyph and (fg eor bg)) eor bg
	moveq.l	#8-1,d1
.wl	move.w	(a1)+,d0
	and.w	d5,d0
	eor.w	d4,d0
	tst.l	d2
	bmi.b	.w16
	lsr.w	#2,d0				;7 doubled pixels
	bfins	d0,(a0){d2:14}
	bra.b	.wn
.w16	move.w	d0,(a0)
.wn	add.l	d6,a0
	dbf	d1,.wl
	addq.w	#1,d3
	cmp.w	#4,d3
	blo.b	.pl
.x	movem.l	(sp)+,d0-d7/a0-a3
	rts

* C40Redraw - draw all 40x24 cells of the text page shown.
C40Redraw:
	movem.l	d4-d5/a0,-(sp)
	moveq.l	#0,d4
	move.w	IIeDHBase,d4			;$2000 / $4000 -> $400 / $800
	lsr.w	#3,d4
	move.w	#$400-1,d5
.lp	move.l	d4,a0
	bsr	C40Plot
	addq.l	#1,d4
	dbf	d5,.lp
	movem.l	(sp)+,d4-d5/a0
	rts

* Foreground/background hires (IIe80Disp 6, RGB card): hires with double
* hires switched on and 80COL off. A byte's 7 dots come from main memory
* (bit 7 is not used), their two colours from aux memory at the same
* address, as in the coloured text. 14 pixels a byte, like mono hires.

* IIePB_FB - hires page write (either bank) while F/B hires shows
	CNOP	0,4
IIePB_FB:
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),-(sp)
	lea	IIePageR,a1
	move.b	(a1,d0.w),d0
	cmp.b	(sp)+,d0
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)		;the bank in Mem
	bra	FBDraw
.sh	move.l	IIeOther,a1			;the other bank: other buffer
	move.b	d1,(a1,a0.l)
* FBDraw - draw the byte at hires address a0. Keeps all registers.
FBDraw:
	movem.l	d0-d7/a0-a3,-(sp)
	move.l	a0,a2
	bsr	DHAddr
	bcs	.x
	cmp.w	#160,d0				;mixed: rows 20-23 are text
	blo.b	.ln
	tst.b	IIeDHMix
	bne	.x
.ln	move.l	a2,d7
	sub.l	a0,d7
	add.w	d1,d1
	add.w	d1,d7				;column 0-39
	mulu.w	#14,d7				;d7 = bit offset in the line
	move.w	T80Bpr,d6
	mulu.w	d0,d6				;d6 = the line's offset
	move.l	a2,d0
	moveq.l	#0,d1
	bsr	DHByteR				;main: the dots
	and.w	#$7f,d0
	lea	MHTbl,a0
	move.w	(a0,d0.w*2),d4
	move.l	a2,d0
	moveq.l	#1,d1
	bsr	DHByteR				;aux: the colours
	move.l	d0,d5
	lea	HiPlanes,a3
	moveq.l	#0,d3				;plane = colour bit
.pl	move.l	(a3)+,a0
	add.l	d6,a0
	moveq.l	#0,d1				;d1 = background has this bit
	btst	d3,d5
	beq.b	.nb
	moveq.l	#-1,d1
.nb	moveq.l	#0,d2				;d2 = foreground has it
	move.w	d3,d0
	addq.w	#4,d0
	btst	d0,d5
	beq.b	.ng
	moveq.l	#-1,d2
.ng	eor.w	d1,d2
	move.w	d4,d0
	and.w	d2,d0
	eor.w	d1,d0
	bfins	d0,(a0){d7:14}
	addq.w	#1,d3
	cmp.w	#4,d3
	blo.b	.pl
.x	movem.l	(sp)+,d0-d7/a0-a3
	rts

* FBRedraw - draw the whole hires page shown.
FBRedraw:
	movem.l	d4-d5/a0,-(sp)
	moveq.l	#0,d4
	move.w	IIeDHBase,d4
	move.w	#$2000-1,d5
.lp	move.l	d4,a0
	bsr	FBDraw
	addq.l	#1,d4
	dbf	d5,.lp
	movem.l	(sp)+,d4-d5/a0
	rts

*-------------------------- SL7 text colour -----------------------------
* The Video-7 RGB-SL7's switches give plain text a colour: white, green,
* amber or blue on black (PrefCTxt 0-3, lores colours 15, 12, 9, 6), in
* 40 and 80 columns and the text rows of mixed modes; inverse and
* flashing characters (codes below $80) stay white on black (AppleWin's
* rule). Only with the RGB card box ticked, on the //e.
* Main screen: palette entry 1 is the colour; plane 1 (TxtPl2 = Sl7Set2)
* marks every character below $80, entries 2 / 3 black / white; flashing
* is redrawn by Sl7Flash40 instead of the palette swap.
* 640-wide screen: entry 1 the colour, planes 0 + 1 (entry 3 white) for
* characters below $80 (T80Plot).

* Sl7Pl2 - TxtPl2 = the plane 1 table text drawing uses
Sl7Pl2:
	move.l	TxtSet2,TxtPl2
	tst.b	Sl7On
	beq.b	.x
	move.l	#Sl7Set2,TxtPl2
.x	rts

* Sl7Tables - from PrefCRgb / PrefCTxt: Sl7On, the palette entries
Sl7Tables:
	movem.l	d0-d3/a0,-(sp)
	sf	Sl7On
	moveq.l	#0,d0
	tst.b	IIeMode
	beq.b	.c
	tst.b	PrefCRgb
	beq.b	.c
	move.b	PrefCTxt,d0
	beq.b	.c
	st	Sl7On
.c	lea	Sl7Lores,a0
	move.b	(a0,d0.w),Sl7Lo
	lea	Sl7Rgb,a0
	move.w	(a0,d0.w*2),d1			;entry 1: text
	move.w	d1,T80TxtCols+2
	tst.w	d0
	bne.b	.m
	move.w	#$0eee,d1			;(the main screen's white)
.m	moveq.l	#0,d2				;entry 2 / 3: flashing cells, or
	move.w	#$0eee,d3			;  with SL7: inverse + flashing
	lea	TxtColorTable+2+2,a0
	bsr.b	.put
	lea	HiResColorTable+2+2,a0
	bsr.b	.put
	lea	GrColorTable+2+2,a0
	bsr.b	.put
	lea	Flash1ColorTbl+2+2,a0
	bsr.b	.put
	lea	Flash2ColorTbl+2+2,a0
	tst.b	Sl7On				;flash phase 2: 2 / 3 swapped,
	bne.b	.f2				;  but not with SL7 (redrawn)
	exg	d2,d3
.f2	bsr.b	.put
	bsr	Sl7Pl2
	movem.l	(sp)+,d0-d3/a0
	rts
.put	move.w	d1,(a0)+
	move.w	d2,(a0)+
	move.w	d3,(a0)
	rts

* Sl7Apply - settings applied (6502 paused): tables, then show them
Sl7Apply:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	bsr	Sl7Tables
	tst.b	IIeMode
	beq.b	.x
	move.l	MyScreen,d0
	beq.b	.x
	move.l	LastColorTable,d1		;main screen palette
	beq.b	.t
	move.l	d1,a1
	move.l	d0,a0
	lea	sc_ViewPort(a0),a0
	move.w	(a1)+,d0
	CALLGRAF LoadRGB4
.t	bsr	IIeAltUpd			;main screen text again
	st	IIe80Redo			;640-wide screen: all again
	bsr	IIe80Upd
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

* Sl7Flash40 - main screen: draw the flashing characters ($40-$7F) of
* the text shown in the other phase (IIeTick, every 16 frames).
Sl7Flash40:
	movem.l	d2-d7/a0-a3,-(sp)
	moveq.l	#0,d6				;first offset with text
	btst.b	#0,VidMode
	bne.b	.tx
	btst.b	#1,VidMode
	beq	.x				;all graphics: no text
	move.w	#20*320,d6			;mixed: rows 20-23
.tx	move.l	#$400,d7			;text page shown
	btst.b	#2,VidMode
	beq.b	.p1
	move.l	#$800,d7
.p1	move.l	Gr1_Planes,a3			;the planes it is drawn in
	btst.b	#2,VidMode
	beq.b	.p2
	move.l	Gr2_Planes,a3
.p2	btst.b	#0,VidMode
	bne.b	.pl
	btst.b	#3,VidMode			;mixed hires
	beq.b	.pl
	move.l	Hgr1_Planes,a3
	btst.b	#2,VidMode
	beq.b	.pl
	move.l	Hgr2_Planes,a3
.pl	moveq.l	#0,d5				;eor: inverse in the off phase
	tst.b	T80FlashPh
	bne.b	.ph
	moveq.l	#-1,d5
.ph	lea	TxtLookUp,a2
	moveq.l	#0,d4
.lp	move.w	(a2,d4.w*2),d2
	bmi.b	.nx				;screen hole
	cmp.w	d6,d2
	blo.b	.nx
	move.l	d7,d0
	add.l	d4,d0
	moveq.l	#0,d1
	bsr	DHByteR				;main memory's character
	move.l	d0,d1
	sub.b	#$40,d1
	cmp.b	#$40,d1
	bhs.b	.nx
	move.l	TxtSet,a1
	lea	(a1,d0.w*8),a1
	move.l	a3,a0
	and.l	#$ffff,d2
	add.l	d2,a0
	moveq.l	#8-1,d3
.ln	move.b	(a1)+,d1
	eor.b	d5,d1
	move.b	d1,(a0)
	lea	40(a0),a0
	dbf	d3,.ln
.nx	addq.w	#1,d4
	cmp.w	#$400,d4
	blo.b	.lp
.x	movem.l	(sp)+,d2-d7/a0-a3
	rts

Sl7Lores	dc.b	15,12,9,6		;white, green, amber, blue
Sl7Rgb		dc.w	$fff,$1d0,$f60,$22f	;  (DHCols' values)
Sl7On		dc.b	0		;$ff: SL7 text colour in use
Sl7Lo		dc.b	15		;its lores colour
T80PlM		dc.b	0		;(T80Plot: plane gets the glyph)
	EVEN
TxtPl2		dc.l	IIeCharSet2	;plane 1 data for main-screen text
Sl7Set2		dcb.b	128,$ff		;codes below $80: inverse / flashing
		dcb.b	128,0
T80TxtCols	dc.w	$000,$fff,$000,$fff,$000,$000,$000,$000	;80 columns, text
		dc.w	$000,$000,$000,$000,$000,$000,$000,$000

* $C05E / $C05F (annunciator 3): double hires on / off
	CNOP	0,4
IIe_C05E	st	IIeDHires
		bra.b	IIe_Dh
IIe_C05F	tst.b	IIeDHires		;AN3 off -> on: the RGB card shifts
		beq.b	.ns			;  the inverse of 80COL into its
		move.b	RgbMode,d0		;  2-bit mode (Video-7 / AppleColor)
		add.b	d0,d0
		tst.b	IIe80Col
		bne.b	.c
		addq.b	#1,d0
.c		and.b	#3,d0
		move.b	d0,RgbMode
.ns		sf	IIeDHires
IIe_Dh		bsr	IIe80Upd
		moveq.l	#0,d0
		rts

* T80Redraw - draw all 80x24 cells from both banks.
T80Redraw:
	movem.l	d0-d4/a0-a3,-(sp)
	move.l	T80Plane,a0			;clear
	move.w	T80Bpr,d0
	mulu.w	#LINES,d0
	lsr.l	#2,d0
	subq.l	#1,d0
.cl	clr.l	(a0)+
	dbf	d0,.cl
	move.l	#$400,d4			;every text page 1 address
.lp	move.l	d4,a0
	bsr	T80Cell
	addq.w	#1,d4
	cmp.w	#$800,d4
	blo.b	.lp
	jsr	DrawLeds			;(the clear wiped them)
	movem.l	(sp)+,d0-d4/a0-a3
	rts

* IIeTick - from RegulateWait (d3 = Cycles), //e only: 80-column flashing.
* Every 16 frames the cells holding $40-$7F are drawn again in the other
* phase, while text of the primary character set shows on the 640-wide
* screen. Keeps everything but d0/d1.
IIeTick:
	bsr	DHFlush				;double hires groups written
	tst.b	IIe80Disp
	bne.b	.t80
	tst.b	Sl7On				;main screen with SL7 colours:
	beq	.x				;  flashing is redrawn (no
	move.l	d3,d0				;  palette swap)
	sub.l	T80FlashCyc,d0
	cmp.l	#17030*16,d0
	blo	.x
	move.l	d3,T80FlashCyc
	tst.b	IIeAltChr
	bne	.x
	not.b	T80FlashPh
	bra	Sl7Flash40
.t80	move.l	d3,d0
	sub.l	T80FlashCyc,d0
	cmp.l	#17030*16,d0
	blo	.x
	move.l	d3,T80FlashCyc
	tst.b	IIeAltChr			;no flashing in the alternate set
	bne	.x
	cmp.b	#5,IIe80Disp			;coloured 40 columns
	beq	.c40
	cmp.b	#6,IIe80Disp			;(C40Plot draws nothing unless mixed)
	beq.b	.c40
	cmp.b	#7,IIe80Disp			;(C40Plot: rows 20-23 only)
	beq.b	.c40
	cmp.b	#2,IIe80Disp			;double / mono hires: only with
	beq.b	.mx				;  text rows
	cmp.b	#4,IIe80Disp
	bne.b	.go
.mx	tst.b	IIeDHMix
	beq.b	.x
.go	not.b	T80FlashPh
	movem.l	d2-d4/a0-a3,-(sp)
	move.l	Mem_PtrVar,a2
	move.l	IIeOther,a3
	move.l	#$400,d4
.lp	move.b	(a2,d4.l),d0			;either bank's character flashes?
	sub.b	#$40,d0
	cmp.b	#$40,d0
	blo.b	.cell
	move.b	(a3,d4.l),d0
	sub.b	#$40,d0
	cmp.b	#$40,d0
	bhs.b	.nx
.cell	move.l	d4,a0
	movem.l	a2-a3,-(sp)
	bsr	MixCell
	movem.l	(sp)+,a2-a3
.nx	addq.w	#1,d4
	cmp.w	#$800,d4
	blo.b	.lp
	movem.l	(sp)+,d2-d4/a0-a3
.x	rts
.c40	not.b	T80FlashPh
	movem.l	d2-d4/a0-a3,-(sp)
	moveq.l	#0,d4
	move.w	IIeDHBase,d4
	lsr.w	#3,d4
	move.w	#$400-1,d2
.cl	move.l	d4,d0
	moveq.l	#0,d1
	bsr	DHByteR				;main memory's character flashes?
	sub.b	#$40,d0
	cmp.b	#$40,d0
	bhs.b	.cn
	move.l	d4,a0
	bsr	C40Plot
.cn	addq.l	#1,d4
	dbf	d2,.cl
	movem.l	(sp)+,d2-d4/a0-a3
	rts
T80FlashCyc	dc.l	0
T80FlashPh	dc.b	0		;$ff: flashing characters show normal now
	EVEN

* T80Cell - draw both columns of the pair at text address a0 (redraw).
T80Cell:
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageR,a1
	move.b	(a1,d0.w),d2			;0: main in Mem, 1: aux in Mem
	move.l	Mem_PtrVar,a1
	move.b	(a1,a0.l),d3			;byte of the bank in Mem
	tst.b	d2
	bne.b	.memaux
	move.b	d3,d1				;main = Mem
	moveq.l	#1,d0
	bsr	T80Plot
	move.l	IIeOther,a1			;aux = other buffer
	move.b	(a1,a0.l),d1
	moveq.l	#0,d0
	bra	T80Plot
.memaux	move.b	d3,d1				;aux = Mem
	moveq.l	#0,d0
	bsr	T80Plot
	move.l	IIeOther,a1			;main = other buffer
	move.b	(a1,a0.l),d1
	moveq.l	#1,d0
	bra	T80Plot

* T80Plot - a0 = text address, d1 = character, d0 = 0 aux column, 1 main.
T80Plot:
	movem.l	d0-d7/a0-a3,-(sp)
	move.b	d1,d7				;(the character, for SL7 colours)
	move.l	a0,d2
	sub.w	#$400,d2
	and.w	#$3ff,d2
	cmp.b	#2,IIe80Disp			;double hires mixed / mode 3:
	blo.b	.t				;  text rows 20-23 only
	move.w	d2,d4
	and.w	#$7f,d4
	cmp.w	#80,d4				;third 2 = rows 16-23
	blo	.x
	move.w	d2,d4
	and.w	#$380,d4
	cmp.w	#$200,d4			;groups 4-7 = rows 20-23
	blo	.x
.t	lea	T80Tbl,a1
	move.w	(a1,d2.w*2),d2
	bmi	.x				;screen hole
	ext.l	d2
	add.l	d0,d2				;d2 = offset of the cell's top line
	move.w	T80Bpr,d3
	ext.l	d3
	cmp.b	#3,IIe80Disp			;mode 3: row 20 is line 0 there
	bne.b	.o
	move.l	d3,d4
	mulu.w	#160,d4
	sub.l	d4,d2
.o
	moveq.l	#0,d4
	move.b	d1,d4
	moveq.l	#0,d0				;eor mask
	cmp.b	#$40,d4
	blo.b	.g
	cmp.b	#$80,d4
	bhs.b	.g
	tst.b	IIeAltChr
	bne.b	.alt
	cmp.b	#$60,d4				;primary set: $40-$5F flash upper
	blo.b	.fu				;  case, $60-$7F the symbols $A0-$BF
	sub.b	#$40,d4
.fu	or.b	#$80,d4
	tst.b	T80FlashPh			;(T80Flash: every 16 frames)
	bne.b	.g
	moveq.l	#-1,d0
	bra.b	.g
.alt	or.b	#$80,d4				;ALTCHARSET: inverse of the normal glyph
	moveq.l	#-1,d0
.g	lea	IIeCharSet,a3
	lea	(a3,d4.w*8),a3			;a3 -> glyph
	tst.b	HaveMT				;enhanced //e, ALTCHARSET: $40-$5F
	beq.b	.nmt				;  are MouseText
	tst.b	IIeAltChr
	beq.b	.nmt
	move.b	d1,d4
	sub.b	#$40,d4
	cmp.b	#$20,d4
	bhs.b	.nmt
	and.w	#$1f,d4
	lea	MTCharSet,a3
	lea	(a3,d4.w*8),a3
	moveq.l	#0,d0
.nmt
	moveq.l	#1,d6				;planes that get the glyph (bit n)
	moveq.l	#1-1,d4				;80 columns: plane 0
	cmp.b	#2,IIe80Disp
	bne.b	.n2
	moveq.l	#$f,d6				;double hires: all 4 planes (white)
	moveq.l	#4-1,d4
	tst.b	Sl7On				;SL7 text colour: the colour's
	beq.b	.pp				;  planes (inverse and flashing
	cmp.b	#$80,d7				;  stay white)
	blo.b	.pp
	move.b	Sl7Lo,d6
	bra.b	.pp
.n2	cmp.b	#4,IIe80Disp			;(mono hires: white)
	beq.b	.pp
	tst.b	Sl7On				;80 columns, SL7 colour: planes
	beq.b	.pp				;  0 + 1 (entry 3 white) for
	moveq.l	#2-1,d4				;  inverse and flashing, plane 0
	cmp.b	#$80,d7				;  (entry 1, the colour) else
	bhs.b	.pp
	moveq.l	#3,d6
.pp	lea	HiPlanes,a0
.pl	move.l	(a0)+,a2
	add.l	d2,a2
	move.l	a3,a1
	lsr.b	#1,d6
	scs	T80PlM				;$ff: this plane gets the glyph
	moveq.l	#8-1,d5
.ln	move.b	(a1)+,d1
	eor.b	d0,d1
	and.b	T80PlM,d1
	move.b	d1,(a2)
	add.l	d3,a2
	dbf	d5,.ln
	dbf	d4,.pl
.x	movem.l	(sp)+,d0-d7/a0-a3
	rts

* IIeLoadMT - enhanced //e: MouseText glyphs from _AppleIIeVideo.Rom
* (342-0265-A, 4K) if it is next to A2. Stored inverted, leftmost pixel
* in bit 0; here: lit = 1, leftmost pixel in bit 7 (IIeCharSet format).
IIeLoadMT:
	movem.l	d0-d5/a0-a2/a6,-(sp)
	move.l	#VidRomName,d1
	move.l	#MODE_OLDFILE,d2
	CALLDOS	Open
	move.l	d0,d4
	beq.b	.x
	move.l	d4,d1
	move.l	InstTbl_Var,d2			;scratch (the opcode table is built later)
	move.l	#4096,d3
	CALLDOS	Read
	move.l	d0,d5
	move.l	d4,d1
	CALLDOS	Close
	cmp.l	#4096,d5
	bne.b	.x
	move.l	InstTbl_Var,a0
	lea	$40*8(a0),a0			;MouseText = $40-$5F
	lea	MTCharSet,a1
	move.w	#32*8-1,d2
.b	move.b	(a0)+,d0
	not.b	d0
	moveq.l	#0,d1				;mirror 7 pixels into bits 7..1
	moveq.l	#7-1,d3
.r	lsr.b	#1,d0
	roxl.b	#1,d1
	dbf	d3,.r
	lsl.b	#1,d1
	move.b	d1,(a1)+
	dbf	d2,.b
	st	HaveMT
.x	movem.l	(sp)+,d0-d5/a0-a2/a6
	rts

* IIeBuildAlt - the 40-column alternate character set (ALTCHARSET on):
* $00-$3F inverse and $80-$FF normal as in the primary set; $40-$7F do not
* flash: $40-$5F MouseText (enhanced //e with the video ROM) or inverse
* upper case, $60-$7F inverse lower case. Call after IIeLoadMT.
IIeBuildAlt:
	movem.l	d0-d2/a0-a2,-(sp)
	lea	IIeCharSet,a0
	lea	IIeAltSet,a1
	move.w	#256*8/4-1,d0
.cp	move.l	(a0)+,(a1)+
	dbf	d0,.cp
	lea	IIeCharSet+$c0*8,a0		;normal $C0-$FF
	lea	IIeAltSet+$40*8,a1		;-> inverse at $40-$7F
	move.w	#$40*8/4-1,d0
.inv	move.l	(a0)+,d1
	not.l	d1
	move.l	d1,(a1)+
	dbf	d0,.inv
	tst.b	HaveMT
	beq.b	.x
	lea	MTCharSet,a0
	lea	IIeAltSet+$40*8,a1
	move.w	#$20*8/4-1,d0
.mt	move.l	(a0)+,(a1)+
	dbf	d0,.mt
.x	movem.l	(sp)+,d0-d2/a0-a2
	rts

* IIeAltUpd - ALTCHARSET changed: pick the 40-column set, redraw the text.
IIeAltUpd:
	movem.l	d0-d2/a0-a1/a6,-(sp)
	move.l	#IIeCharSet,TxtSet
	move.l	#IIeCharSet2,TxtSet2
	tst.b	IIeAltChr
	beq.b	.set
	move.l	#IIeAltSet,TxtSet
	move.l	#NoFlashSet,TxtSet2
.set	bsr	Sl7Pl2				;(SL7 text colour: plane 1)
	btst.b	#0,VidMode			;text or mixed shown?
	bne.b	.txt
	btst.b	#1,VidMode
	beq.b	.x
.txt	move.b	IIe80Disp,d0
	beq.b	.c40
	cmp.b	#5,d0				;coloured 40 columns
	blo.b	.n5
	bsr	C40Redraw
	bra.b	.x
.n5	cmp.b	#1,d0
	bne.b	.mix
	bsr	T80Redraw			;80 columns
	bra.b	.x
.mix	cmp.b	#3,d0				;80 col under the picture
	beq.b	.mr
	tst.b	IIeDHMix
	beq.b	.x
.mr	bsr	T80MixRedraw			;double hires mixed / mode 3
	bra.b	.x
.c40	tst.b	IIeLazy
	beq.b	.nl
	bsr	IIeRemap
.nl	tst.b	IIeVidAux			;redraw from main memory
	beq.b	.pl
	st	IIeForceMain
	bsr	IIeRemap
	jsr	RefreshTxt1
	jsr	RefreshTxt2
	sf	IIeForceMain
	bsr	IIeRemap
	bra.b	.x
.pl	jsr	RefreshTxt1
	jsr	RefreshTxt2
.x	movem.l	(sp)+,d0-d2/a0-a1/a6
	rts

* T80MixRedraw - double hires mixed: draw text rows 20-23 (T80Plot
* leaves out the rest).
T80MixRedraw:
	movem.l	d0-d4/a0-a3,-(sp)
	move.l	#$400,d4
.lp	move.l	d4,a0
	bsr	MixCell
	addq.w	#1,d4
	cmp.w	#$800,d4
	blo.b	.lp
	movem.l	(sp)+,d0-d4/a0-a3
	rts

* IIePB_T80 - text page 1 write while 80 columns show (a0 address, d1 byte).
	CNOP	0,4
IIePB_T80:
	movem.l	d2-d3,-(sp)
	move.l	a0,d0
	lsr.w	#8,d0
	lea	IIePageW,a1
	move.b	(a1,d0.w),d2			;write bank
	lea	IIePageR,a1
	cmp.b	(a1,d0.w),d2
	bne.b	.sh
	move.b	d1,(Mem_Ptr,a0.l)		;the bank in Mem
	bra.b	.pl
.sh	move.l	IIeOther,a1			;the other bank: other buffer
	move.b	d1,(a1,a0.l)
.pl	moveq.l	#1,d0				;main: odd column
	tst.b	d2
	beq.b	.p
	moveq.l	#0,d0				;aux: even column
.p	bsr	T80Plot
	movem.l	(sp)+,d2-d3
	rts

* IIeSwapLC - ALTZP changed: other set of language card banks.
IIeSwapLC:
	tst.l	IIeBuf1
	beq.b	.none				;no aux memory
	movem.l	d0-d1/a0-a1,-(sp)
	move.l	IIeBankMain,d0
	tst.b	IIeAltZp
	beq.b	.m
	move.l	IIeBankAux,d0
.m	move.l	d0,Bank_PtrVar
	jsr	LcUpd				;the visible bank's image
	bsr	IIeZpSet			;and its zero page / stack
.x	movem.l	(sp)+,d0-d1/a0-a1
.none	rts

* IIePage2Upd - the display shows page 2 only if PAGE2 and not 80STORE.
IIePage2Upd:
	move.b	IIePage2,d0
	tst.b	IIe80Store
	beq.b	.d
	moveq.l	#0,d0
.d	btst.b	#2,VidMode
	sne	d1
	cmp.b	d0,d1
	beq.b	.x
	tst.b	d0
	beq	HW_C054
	bra	HW_C055
.x	rts

	CNOP	0,4
IIe_C054	sf	IIePage2
		bra.b	IIe_Pg
IIe_C055	st	IIePage2
IIe_Pg		bsr	IIePage2Upd
		tst.b	IIe80Store
		beq.b	.x
		tst.l	IIeAltTbl		;deferred (P2Defer) when it can be
		beq.b	.old			;  (v1.0: in lazy mode too - the
		tst.b	IIeForceMain		;  80STORE pages are not lazy ones)
		bne.b	.old
		bsr	P2Defer
		bra.b	.x
.old		bsr	IIeRemapP2
.x		moveq.l	#0,d0
		rts

*------------------------------- RamWorks --------------------------------
* More auxiliary memory, RamWorks style: a write to $C073 picks which 64K
* bank the auxiliary memory is (0 = the standard one). RWBANKS banks; a
* bank gets its memory (AllocMem) the first time it is switched to, and
* numbers above the last bank mirror the lower ones, which is what the
* sizing routines of AppleWorks and others expect of a smaller card.
* A switch copies the live auxiliary memory out and the other bank in:
* $0000-$BFFF page by page from whichever buffer holds the aux copy
* (IIeXch), and the aux language card's banks (IIeBankAux).
RWBANKS	EQU	16			;1 MB (power of 2)

	CNOP	0,4
IIeW_C073:
	tst.l	IIeBuf1
	beq	.x
	and.w	#RWBANKS-1,d1
	cmp.b	RwCur,d1
	beq	.x
	movem.l	d2-d4/a2-a3/a6,-(sp)
	moveq.l	#0,d4
	move.b	d1,d4				;d4 = new bank
	moveq.l	#0,d0
	move.b	RwCur,d0
	bsr	.store				;a2 = where the current bank is kept
	beq	.out
	move.l	a0,a2
	move.l	d4,d0
	bsr	.store				;a3 = the new bank's
	beq	.out
	move.l	a0,a3
	moveq.l	#0,d2				;pages $00-$BF
.pg	move.l	IIeBuf1,a0			;aux copy: second buffer, or the
	lea	IIeXch,a1			;  first if the page is exchanged
	tst.b	(a1,d2.w)
	beq.b	.b1
	move.l	IIeBuf0,a0
.b1	move.l	d2,d0
	lsl.l	#8,d0
	add.l	d0,a0
	moveq.l	#256/4-1,d1
.cp	move.l	(a0),(a2)+
	move.l	(a3)+,(a0)+
	dbf	d1,.cp
	addq.w	#1,d2
	cmp.w	#$c0,d2
	blo.b	.pg
	move.l	IIeBankAux,a0			;aux language card: bank 2 + 8K,
	move.w	#$3000/4-1,d1			;  then bank 1 (16K)
.lc	move.l	(a0),(a2)+
	move.l	(a3)+,(a0)+
	dbf	d1,.lc
	move.l	IIeBankAux,a0
	add.l	#LC_B1,a0
	move.w	#$1000/4-1,d1
.lc1	move.l	(a0),(a2)+
	move.l	(a3)+,(a0)+
	dbf	d1,.lc1
	move.l	IIeBankAux,a0			;bank 1's image: its copy of the 8K
	lea	LC_8K(a0),a1
	add.l	#LC_8K2,a0
	move.w	#$2000/4-1,d1
.k	move.l	(a1)+,(a0)+
	dbf	d1,.k
	move.b	d4,RwCur
	sf	DHOk1				;(double hires sets: aux changed)
	sf	DHOk2
.out	movem.l	(sp)+,d2-d4/a2-a3/a6
.x	moveq.l	#0,d0
	rts
* .store - d0 = bank -> a0 = its 64K, allocated now if need be (Z: none)
.store	lea	RwStore,a0
	lea	(a0,d0.w*4),a0
	move.l	(a0),d1
	bne.b	.have
	move.l	a0,-(sp)
	move.l	#$10000,d0
	move.l	#MEMF_CLEAR,d1
	CALLEXEC AllocMem
	move.l	(sp)+,a0
	move.l	d0,(a0)
	move.l	d0,d1
.have	move.l	d1,a0
	tst.l	d1
	rts

* IIeRwReset - RESET: back to the standard bank.
IIeRwReset:
	moveq.l	#0,d1
	bra	IIeW_C073

* IIeRwFree - exit: give the banks back.
IIeRwFree:
	movem.l	d0-d2/a0-a2/a6,-(sp)
	lea	RwStore,a2
	moveq.l	#RWBANKS-1,d2
.f	move.l	(a2),d0
	beq.b	.n
	move.l	d0,a1
	move.l	#$10000,d0
	CALLEXEC FreeMem
.n	clr.l	(a2)+
	dbf	d2,.f
	movem.l	(sp)+,d0-d2/a0-a2/a6
	rts

RwStore	ds.l	RWBANKS			;the banks not in use (and room for the one that is)
RwCur	dc.b	0			;bank now in the machine
	EVEN

*---------------------- deferred PAGE2 (80STORE) -------------------------
* With 80STORE on, PAGE2 picks the bank of text page 1 (and hires page 1
* if HIRES). Showing the other bank means exchanging those pages between
* the two buffers: 1K or 9K per flip, and programs flip around every byte
* they store (Mouse Desk's pattern buffer, the 80-column firmware). So the
* flip only changes where writes go (IIePageW, write table) and sets
* P2Pend: Mem still shows the old bank (IIePageR stays true). Until the
* pages are exchanged the 6502 runs from a second opcode table (IIeAltTbl)
* in which every instruction that could read those pages is P2Stub: it
* does the exchange and runs the instruction again from the normal table.
* Stores, zero page, immediate, register, stack and branch instructions
* (P2Safe) carry on. A flip back before any such read costs nothing more.
* (Code running in those pages while PAGE2 flips is not catered for.)
P2Defer:
	movem.l	d2/a0,-(sp)
	move.b	IIePage2,d2
	and.b	#1,d2
	lea	IIePageW,a0
	cmp.b	4(a0),d2
	beq	P2DefX				;writes already go there
	moveq.l	#0,d0				;(v1.0: four pages per store)
	tst.b	d2
	beq.b	.w0
	move.l	#$01010101,d0
.w0	move.l	d0,4(a0)
	btst.b	#3,VidMode
	beq.b	.t
	lea	$20(a0),a0
	REPT	$20/4
	move.l	d0,(a0)+
	ENDR
.t	tst.b	d2
	beq.b	P2Check
	st	IIeVidAux
P2Check:					;(v1.0: also from IIeXchFixed)
	moveq.l	#0,d0				;any page not showing bank d2?
	tst.b	d2				;  (P2Page exchanges them one by
	beq.b	.z				;  one, as they are read; v1.0:
	move.l	#$01010101,d0			;  four pages per compare)
.z	lea	IIePageR+4,a0
	cmp.l	(a0),d0
	bne.b	.pend
	btst.b	#3,VidMode
	beq.b	.ok
	lea	IIePageR+$20,a0
	REPT	$20/4
	cmp.l	(a0)+,d0
	bne.b	.pend
	ENDR
.ok	sf	P2Pend
	bra.b	.norm
.pend	st	P2Pend
	move.l	IIeAltTbl,InstTbl
	bra.b	.tb
.norm	move.l	InstTbl_Var,InstTbl
.tb	add.l	#$20000,InstTbl
	lea	IIeInst,a0			;v1.0: 80 columns shown: the text
	cmp.l	#IIePB_T80,4*4(a0)		;  pages stay IIePB_T80, which
	bne.b	.at				;  reads IIePageW per write too
	cmp.l	#IIePB_T80,7*4(a0)		;  (Mouse Desk flips PAGE2 some
	beq.b	.st				;  15000 times a second)
.at	tst.b	IIe80Disp			;main screen, or full-screen
	beq.b	.fa				;  double hires: the text pages'
	cmp.b	#2,IIe80Disp			;  entries follow from the banks
	bne.b	.ge				;  alone (P2Txt, IIeApplyPBR's
	tst.b	IIeDHMix			;  rules); else the whole thing
	bne.b	.ge
.fa	bsr	P2Txt
	bra.b	.st
.ge	move.w	#4,IIeRmLo
	move.w	#8,IIeRmHi
	bsr	IIeApplyPBR
.st
	btst.b	#3,VidMode
	beq.b	P2DefX
	lea	IIeInst,a0			;double hires shown: the hires pages
	cmp.l	#IIePB_DH,$20*4(a0)		;  stay IIePB_DH, which reads
	bne.b	.ap				;  IIePageW per write - nothing to
	cmp.l	#IIePB_DH,$3f*4(a0)		;  pick again (drawing programs
	beq.b	P2DefX				;  flip PAGE2 around every byte)
.ap	move.w	#$20,IIeRmLo
	move.w	#$40,IIeRmHi
	bsr	IIeApplyPBR
P2DefX	movem.l	(sp)+,d2/a0
	rts

* P2Txt (v1.0) - IIeApplyPBR for pages 4-7 when the main screen or full-
* screen double hires shows (no 80-column / mixed-row handlers there):
* Kralian's entry kept as in IIeApplyPBR, then main/main = his entry,
* main/aux = IIePB_AuxBehind, aux/main = IIePB_MainBehind, aux/aux = 0.
* P2Defer runs it for every PAGE2 flip (Mouse Desk: ~16000 a second).
P2Txt:
	movem.l	d0-d3/a0-a2,-(sp)
	lea	PBPageList,a0
	lea	IIeInst,a1
	lea	IIeSaved,a2
	move.l	IIePageR+4,d1			;all four alike (the usual case):
	beq.b	.r0				;  no per-page tests
	cmp.l	#$01010101,d1
	bne	.slow
.r0	move.l	IIePageW+4,d3
	beq.b	.w0
	cmp.l	#$01010101,d3
	bne	.slow
.w0	moveq.l	#4,d2
.kp	move.l	(a0,d2.w*4),d0			;Kralian's entries kept
	cmp.l	(a1,d2.w*4),d0
	beq.b	.kk
	move.l	d0,(a2,d2.w*4)
.kk	addq.w	#1,d2
	cmp.w	#8,d2
	blo.b	.kp
	tst.l	d1
	bne.b	.fra
	tst.l	d3
	bne.b	.fwa
	move.l	4*4(a2),d0			;main / main: his entries
	move.l	d0,4*4(a0)
	move.l	d0,4*4(a1)
	move.l	5*4(a2),d0
	move.l	d0,5*4(a0)
	move.l	d0,5*4(a1)
	move.l	6*4(a2),d0
	move.l	d0,6*4(a0)
	move.l	d0,6*4(a1)
	move.l	7*4(a2),d0
	move.l	d0,7*4(a0)
	move.l	d0,7*4(a1)
	bra.b	.fx
.fwa	move.l	#IIePB_AuxBehind,d0
	bra.b	.f4
.fra	moveq.l	#0,d0
	tst.l	d3
	bne.b	.f4
	move.l	#IIePB_MainBehind,d0
.f4	move.l	d0,d1				;(d0 four times)
	move.l	d0,d2
	move.l	d0,d3
	movem.l	d0-d3,4*4(a0)
	movem.l	d0-d3,4*4(a1)
.fx	movem.l	(sp)+,d0-d3/a0-a2
	rts
.slow	moveq.l	#4,d2
.lp	move.l	(a0,d2.w*4),d0
	cmp.l	(a1,d2.w*4),d0
	beq.b	.k
	move.l	d0,(a2,d2.w*4)
.k	move.b	(IIePageR,d2.w),d1
	move.b	(IIePageW,d2.w),d3
	tst.b	d1
	bne.b	.ra
	tst.b	d3
	bne.b	.wa
	move.l	(a2,d2.w*4),d0
	bra.b	.put
.wa	move.l	#IIePB_AuxBehind,d0
	bra.b	.put
.ra	moveq.l	#0,d0
	tst.b	d3
	bne.b	.put
	move.l	#IIePB_MainBehind,d0
.put	move.l	d0,(a0,d2.w*4)
	move.l	d0,(a1,d2.w*4)
	addq.w	#1,d2
	cmp.w	#8,d2
	blo.b	.lp
	movem.l	(sp)+,d0-d3/a0-a2
	rts
* P2Stub - an instruction that may read the pages. Its address first: one
* outside them (a table, the I/O switches) runs as it is, the second table
* staying on - drawing code that flips PAGE2 around every store would
* otherwise exchange 9K for each of its other reads. A read of one of
* the pages exchanges that page only (P2Page; reading the screen to merge
* into it is common). Jumps, or an address mode not worked out here:
* exchange them all now.
* (d1.w = opcode, first operand; PCount at the second. d0/a0/a1 free.)
	CNOP	0,4
P2Stub:	moveq.l	#0,d0
	move.w	d1,d0
	lsr.w	#8,d0				;the opcode
	move.l	d0,a1				;(v1.0: the jumps are told apart
	and.b	#$1f,d0				;  after the reads, which are far
	cmp.b	#$0c,d0				;  more common - .c0c, .oth)
	beq	.c0c
	cmp.b	#$0d,d0
	beq.b	.abs
	cmp.b	#$0e,d0
	beq.b	.abs
	cmp.b	#$19,d0
	beq.b	.absy
	cmp.b	#$1c,d0
	beq.b	.absx
	cmp.b	#$1d,d0
	beq.b	.absx
	cmp.b	#$1e,d0
	beq.b	.abs1e
	cmp.b	#$11,d0
	beq.b	.indy
	cmp.b	#$01,d0
	beq.b	.indx
	cmp.b	#$12,d0
	beq.b	.ind
	bra	.oth
.abs1e	cmp.w	#$be,a1				;LDX abs,Y
	beq.b	.absy
.absx	bsr	.op2
	add.w	XReg,d0
	bra.b	.chk
.absy	bsr	.op2
	add.w	YReg,d0
	bra.b	.chk
.abs	bsr	.op2
	bra.b	.chk
.indx	move.w	XReg,d0				;($zp,X)
	add.b	d1,d0
	bra.b	.ptr
.indy	moveq.l	#0,d0				;($zp),Y
	move.b	d1,d0
	move.w	(ZPtr,d0.l),d0
	ror.w	#8,d0
	add.w	YReg,d0
	bra.b	.chk
.ind	moveq.l	#0,d0				;($zp)
	move.b	d1,d0
.ptr	move.w	(ZPtr,d0.l),d0
	ror.w	#8,d0
.chk	lsr.w	#8,d0				;the page
	cmp.w	#4,d0
	blo.b	.run
	cmp.w	#8,d0
	blo.b	.pg				;text page 1
	btst.b	#3,VidMode
	beq.b	.run
	cmp.w	#$20,d0
	blo.b	.run
	cmp.w	#$40,d0
	bhs.b	.run
.pg	lea	IIePageR,a0			;hires / text page 1: this page
	move.b	(a0,d0.w),d1			;  shows PAGE2's bank yet? If not,
	lea	IIePageW,a0			;  exchange this page only (the
	cmp.b	(a0,d0.w),d1			;  others wait for their own read)
	beq.b	.rd
	bsr	P2Page
.rd	move.w	-2(PCount),d1			;(d1 back: opcode, first operand)
.run	move.l	InstTbl_Var,a0			;the instruction, from the normal
	add.l	#$20000,a0			;  table; the next one comes from
	move.l	(a0,d1.w*4),a0			;  this table again
	jmp	(a0)
.op2	moveq.l	#0,d0				;d0 = the absolute address
	move.b	(PCount),d0
	lsl.w	#8,d0
	move.b	d1,d0
	rts
.xch	bra	P2StubX
* JMP / JSR / RTS / RTI (v1.0: not in P2Safe any more): code in the pages?
* Then exchange them all now; else the jump as it is. Indirect jumps and
* anything not worked out: exchange.
.c0c	cmp.w	#$4c,a1
	beq.b	.jabs
	cmp.w	#$6c,a1
	beq.b	.xch
	cmp.w	#$7c,a1
	beq.b	.xch
	bra	.abs
.oth	cmp.w	#$20,a1
	beq.b	.jabs
	cmp.w	#$60,a1
	beq.b	.jrts
	cmp.w	#$40,a1
	beq.b	.jrti
	bra.b	.xch
.jabs	bsr	.op2
	bra.b	.jchk
.jrts	moveq.l	#1,d0				;return address: low byte at S+1
	bra.b	.jstk
.jrti	moveq.l	#2,d0				;  (after the status: S+2)
.jstk	move.l	d0,a1
	swap	Stack
	add.b	Stack,d0
	swap	Stack
	move.w	#$0100,d1
	move.b	d0,d1				;d1 = its place in the stack page
	addq.b	#1,d1
	moveq.l	#0,d0
	move.b	(ZPtr,d1.w),d0			;high
	lsl.w	#8,d0
	subq.b	#1,d1
	move.b	(ZPtr,d1.w),d0			;low
	cmp.w	#1,a1
	bne.b	.jchk
	addq.w	#1,d0				;RTS: + 1
.jchk	lsr.w	#8,d0				;the page
	cmp.w	#4,d0
	blo	.rd
	cmp.w	#8,d0
	blo	.xch				;text page 1
	btst.b	#3,VidMode
	beq	.rd
	cmp.w	#$20,d0
	blo	.rd
	cmp.w	#$40,d0
	blo	.xch				;hires page 1
	bra	.rd

* P2Page - deferred PAGE2: page d0 now shows its write bank (PAGE2's):
* exchanged if need be, and its write table entry picked again.
P2Page:
	movem.l	d0-d2/a0,-(sp)
	move.l	d0,d2
	lea	IIePageW,a0
	move.b	(a0,d2.w),d1
	lea	IIePageR,a0
	move.b	d1,(a0,d2.w)
	move.b	IIeView,d0			;as IIeRemapR: exchanged if the view
	eor.b	d1,d0				;  and the bank differ
	lea	IIeXch,a0
	cmp.b	(a0,d2.w),d0
	beq.b	.same
	bsr	IIeXchPage
.same	move.w	d2,IIeRmLo
	addq.w	#1,d2
	move.w	d2,IIeRmHi
	bsr	IIeApplyPBR
	movem.l	(sp)+,d0-d2/a0
	rts

P2StubX	subq.l	#2,PCount
	move.l	InstTbl_Var,InstTbl
	add.l	#$20000,InstTbl
	tst.b	P2Pend
	beq.b	.go
	sf	P2Pend
	bsr	IIeRemapP2
.go	moveq.l	#0,d0
	DOCYCLE

* P2BuildTbl - from RestoreTable: the second opcode table. Entry order as
* in the first (256 entries per opcode, opcode XOR $80).
P2BuildTbl:
	movem.l	d0-d3/a0-a2,-(sp)
	move.l	IIeAltTbl,d0
	beq.b	.x
	move.l	d0,a1
	lea	InstJmpTblBkUp,a0
	lea	P2Safe,a2
	moveq.l	#0,d1
.op	move.l	(a0)+,d2
	move.w	d1,d0
	eor.w	#$80,d0				;the opcode
	move.w	d0,d3
	lsr.w	#3,d3
	and.w	#7,d0
	btst.b	d0,(a2,d3.w)
	bne.b	.ok
	move.l	#P2Stub,d2
.ok	move.w	#256-1,d0
.f	move.l	d2,(a1)+
	dbf	d0,.f
	addq.w	#1,d1
	cmp.w	#256,d1
	blo.b	.op
.x	movem.l	(sp)+,d0-d3/a0-a2
	rts

* P2FillTbl - a0 = handler: every entry of the second table (PauseCPU,
* reset: the 6502 may be running from it). Keeps a0.
P2FillTbl:
	movem.l	d1/a1,-(sp)
	move.l	IIeAltTbl,d1
	beq.b	.x
	move.l	d1,a1
	move.w	#65536-1,d1
.f	move.l	a0,(a1)+
	dbf	d1,.f
.x	movem.l	(sp)+,d1/a1
	rts

IIeAltTbl	dc.l	0		;second opcode table (256K), 0 = none
P2Pend		dc.b	0		;$ff: the 80STORE pages show the other bank
	EVEN
P2Safe:						;bit per opcode: cannot read those pages
	dc.b	$70,$07,$71,$05,$70,$07,$71,$05,$60,$07,$61,$05,$70,$07,$71,$05	;(v1.0: $20 $40 $4C $60 out)
	dc.b	$73,$77,$77,$77,$75,$07,$71,$05,$71,$07,$61,$05,$71,$07,$61,$05
	CNOP	0,4
IIe_C056	bsr	HW_C056
		bra.b	IIe_Hr
IIe_C057	bsr	HW_C057
IIe_Hr		tst.b	IIe80Store
		beq.b	.x
		bsr	IIeRemapHr
.x		moveq.l	#0,d0
		rts

* IIeMapCx - copy the visible ROM into Mem $C100-$CFFF, page by page.
IIeMapCx:
	movem.l	d0-d2/a0-a2,-(sp)
	moveq.l	#$01,d2				;page $C1 .. $CF
.pg	lea	IIeIntRom,a0			;internal ROM...
	tst.b	IIeIntCx
	bne.b	.go
	cmp.b	#$08,d2
	bhs.b	.go				;$C800-$CFFF: always internal
	cmp.b	#$03,d2
	bne.b	.slot
	tst.b	IIeSlotC3
	beq.b	.go				;$C3 internal unless SLOTC3ROM
.slot	lea	IIeSlotRom,a0
.go	moveq.l	#0,d0
	move.b	d2,d0
	lsl.w	#8,d0				;offset of the page in $C000-$CFFF
	lea	(a0,d0.l),a0
	move.l	Mem_PtrVar,a1
	lea	($c000.l,a1,d0.l),a1
	moveq.l	#256/4-1,d1
.cp	move.l	(a0)+,(a1)+
	dbf	d1,.cp
	addq.b	#1,d2
	cmp.b	#$10,d2
	blo.b	.pg
	st	IIeCxDirty			;the other buffer gets it at the
	movem.l	(sp)+,d0-d2/a0-a2		;  next view swap
	rts

*------------------------------- write switches --------------------------
	CNOP	0,4
* (A write that changes nothing does nothing: loaders write the same
* switch around every byte - California Games.)
IIeW_80StOff	tst.b	IIe80Store
		beq	IIeW_Rts
		clr.b	IIe80Store
		bra.b	IIeW_80St
IIeW_80StOn	tst.b	IIe80Store
		bne	IIeW_Rts
		st	IIe80Store
IIeW_80St	bsr	IIePage2Upd
		bra	IIeRemap
* RAMRD: the 6502 reads the other buffer (IIeSwapView); pages that follow
* RAMRD then show the right bank without copying. Lazy: only the pages
* that do not follow it are exchanged; else a full remap (no copies for
* the RAMRD pages either) sets the write table.
IIeW_RdOff	tst.b	IIeRamRd
		beq	IIeW_Rts
		clr.b	IIeRamRd
		bra.b	IIeW_Rd
IIeW_RdOn	tst.b	IIeRamRd
		bne	IIeW_Rts
		st	IIeRamRd
IIeW_Rd		tst.l	IIeBuf1
		beq	IIeRemap			;64K //e: nothing to swap
		bsr	IIeSwapView
		tst.b	IIeLazy
		beq.b	IIeW_Cnt
		move.l	Cycles,IIeLzLast		;(v1.0: IIeChkVid)
		bra	IIeXchFixed
IIeW_WrOff	tst.b	IIeRamWrt
		beq.b	IIeW_Rts			;no change
		clr.b	IIeRamWrt
		bra.b	IIeW_Wr
IIeW_WrOn	tst.b	IIeRamWrt
		bne.b	IIeW_Rts
		st	IIeRamWrt
* RAMWRT changed. Loaders and plot routines that flip RAMRD / RAMWRT
* around every byte (Marble Madness, Impossible Mission II) would remap
* all pages twice per byte: after 8 quick flips, IIeLazyOn gives those
* pages IIePB_Lazy, which looks at RAMRD / RAMWRT on each write, and a
* flip costs nothing (RAMWRT) or a few pages (RAMRD) until the next remap.
IIeW_Wr		tst.b	IIeLazy
		beq.b	IIeW_Cnt
		move.l	Cycles,IIeLzLast		;(v1.0: IIeChkVid)
		bra	IIeLazyUpdW			;IIePB_Lazy reads RAMWRT itself
IIeW_Cnt	move.l	Cycles,d0
		sub.l	IIeWrLast,d0
		move.l	Cycles,IIeWrLast
		cmp.l	#4000,d0			;(a full remap costs more than
		bhs.b	.slow				;  this many Apple cycles)
		addq.b	#1,IIeWrCnt
		cmp.b	#8,IIeWrCnt
		bhs	IIeLazyOn
		bra	IIeRemap
.slow		clr.b	IIeWrCnt
		bra	IIeRemap
IIeW_Rts	rts
IIeW_CxOff	tst.b	IIeIntCx
		beq	IIeW_Rts
		clr.b	IIeIntCx
		bra	IIeMapCx
IIeW_CxOn	tst.b	IIeIntCx
		bne	IIeW_Rts
		st	IIeIntCx
		bra	IIeMapCx
IIeW_ZpOff	tst.b	IIeAltZp
		beq	IIeW_Rts
		clr.b	IIeAltZp
		bra.b	IIeW_ZpSw
IIeW_ZpOn	tst.b	IIeAltZp
		bne	IIeW_Rts
		st	IIeAltZp
* ALTZP: the other language card set, and zero page / stack (pages 0-1)
* only. Lazy mode stays on: pages 0-1 never get IIePB_Lazy.
IIeW_ZpSw	bsr	IIeSwapLC
		tst.l	IIeBuf1
		beq	IIeRemap
		tst.b	IIeLazy
		bne.b	.lz
		move.w	#0,IIeRmLo
		move.w	#2,IIeRmHi
		bra	IIeRemapR
.lz		move.b	IIeAltZp,d0			;(v1.0: no exchange - ZPtr)
		and.b	#1,d0
		lea	IIePageR,a0
		move.b	d0,(a0)
		move.b	d0,1(a0)
		lea	IIePageW,a0
		move.b	d0,(a0)
		move.b	d0,1(a0)
		moveq.l	#0,d0
		rts
IIeW_C3Off	tst.b	IIeSlotC3
		beq	IIeW_Rts
		clr.b	IIeSlotC3
		bra	IIeMapCx
IIeW_C3On	tst.b	IIeSlotC3
		bne	IIeW_Rts
		st	IIeSlotC3
		bra	IIeMapCx
IIeW_80Off	tst.b	IIe80Col
		beq	IIeW_Rts
		clr.b	IIe80Col
		bra	IIe80Upd
IIeW_80On	tst.b	IIe80Col
		bne	IIeW_Rts
		st	IIe80Col
		bra	IIe80Upd
IIeW_AltOff	tst.b	IIeAltChr
		beq	IIeW_Rts
		clr.b	IIeAltChr
		bra	IIeAltUpd
IIeW_AltOn	tst.b	IIeAltChr
		bne	IIeW_Rts
		st	IIeAltChr
		bra	IIeAltUpd

*------------------------------- status reads ----------------------------
* d0 = keyboard latch low 7 bits + the flag in bit 7.
	CNOP	0,4
IIeKbd7	move.b	($c000.l,Mem_Ptr),d0
	and.b	#$7f,d0
	rts

IIeFlag	MACRO				;\1 = flag byte (0 / $ff)
	bsr	IIeKbd7
	tst.b	\1
	beq.b	.z\@
	or.b	#$80,d0
.z\@	rts
	ENDM

IIeR_C010	bsr	IIeKbd7		;clear strobe, bit 7 = a key is down
		and.b	#$7f,($c000.l,Mem_Ptr)
		jsr	KeyPop		;next typed-ahead key
		tst.b	IIeKeyDown
		beq.b	.x
		or.b	#$80,d0
.x		rts
IIeR_Bank2	bsr	IIeKbd7		;$C011 language card bank 2 selected
		move.l	Last_C08x,d1
		btst	#3,d1
		bne.b	.x
		or.b	#$80,d0
.x		rts
IIeR_LcRam	bsr	IIeKbd7		;$C012 reading language card RAM
		tst.b	CurrentReadBank
		beq.b	.x
		or.b	#$80,d0
.x		rts
IIeR_RamRd	IIeFlag	IIeRamRd		;$C013
IIeR_RamWrt	IIeFlag	IIeRamWrt		;$C014
IIeR_IntCx	IIeFlag	IIeIntCx		;$C015
IIeR_AltZp	IIeFlag	IIeAltZp		;$C016
IIeR_SlotC3	IIeFlag	IIeSlotC3		;$C017
IIeR_80St	IIeFlag	IIe80Store		;$C018
IIeR_Vbl	bsr	IIeKbd7		;$C019 bit 7 = 0 during vertical blank
		move.l	d0,a0
		move.l	Cycles,d1	;17030 cycles a frame, the last
		divul.l	#17030,d0:d1	;  4550 of them in blanking (d0 = rest)
		cmp.l	#12480,d0
		exg	d0,a0		;(exg keeps the flags; a move cleared C)
		bhs.b	.x
		or.b	#$80,d0
.x		rts
IIeR_Text	bsr	IIeKbd7		;$C01A
		btst.b	#0,VidMode
		beq.b	.x
		or.b	#$80,d0
.x		rts
IIeR_Mixed	bsr	IIeKbd7		;$C01B
		btst.b	#1,VidMode
		beq.b	.x
		or.b	#$80,d0
.x		rts
IIeR_Page2	IIeFlag	IIePage2		;$C01C (the switch, not the display)
IIeR_HiRes	bsr	IIeKbd7		;$C01D
		btst.b	#3,VidMode
		beq.b	.x
		or.b	#$80,d0
.x		rts
IIeR_AltChr	IIeFlag	IIeAltChr		;$C01E
IIeR_80Col	IIeFlag	IIe80Col		;$C01F

	SECTION	TABLES,DATA
	CNOP	0,4
IIeWrSw	dc.l	IIeW_80StOff,IIeW_80StOn,IIeW_RdOff,IIeW_RdOn	;$C000-$C003
	dc.l	IIeW_WrOff,IIeW_WrOn,IIeW_CxOff,IIeW_CxOn	;$C004-$C007
	dc.l	IIeW_ZpOff,IIeW_ZpOn,IIeW_C3Off,IIeW_C3On	;$C008-$C00B
	dc.l	IIeW_80Off,IIeW_80On,IIeW_AltOff,IIeW_AltOn	;$C00C-$C00F
IIeRdSw	dc.l	IIeR_C010,IIeR_Bank2,IIeR_LcRam,IIeR_RamRd	;$C010-$C013
	dc.l	IIeR_RamWrt,IIeR_IntCx,IIeR_AltZp,IIeR_SlotC3	;$C014-$C017
	dc.l	IIeR_80St,IIeR_Vbl,IIeR_Text,IIeR_Mixed		;$C018-$C01B
	dc.l	IIeR_Page2,IIeR_HiRes,IIeR_AltChr,IIeR_80Col	;$C01C-$C01F

IIeMode		dc.b	0		;$ff = Apple //e (16K ROM loaded)
IIeKeyDown	dc.b	0		;a key is held (any-key-down, $C010)
IIeSw:
IIe80Store	dc.b	0
IIeRamRd	dc.b	0
IIeRamWrt	dc.b	0
IIeIntCx	dc.b	0
IIeAltZp	dc.b	0
IIeSlotC3	dc.b	0
IIe80Col	dc.b	0
IIeAltChr	dc.b	0
HaveMT		dc.b	0		;MouseText glyphs loaded (enhanced //e)
VidRomName	dc.b	"_AppleIIeVideo.Rom",0
	EVEN
MTCharSet	ds.b	32*8
	CNOP	0,4
IIeUnder	ds.l	4		;mode 3: pages $04-$07 entries (T80Mix)
TxtSet		dc.l	IIeCharSet	;40-column glyphs (TextMap.s), ALTCHARSET
TxtSet2		dc.l	IIeCharSet2	;  picks IIeAltSet / NoFlashSet
IIeAltSet	ds.b	256*8
NoFlashSet	ds.b	256
IIePage2	dc.b	0		;PAGE2 switch (display: VidMode bit 2)
IIe80Disp	dc.b	0		;hires screen: 0 off, 1 80 col, 2 double hires, 3 text under, 4 mono hires, 5 coloured text, 6 F/B hires, 7 coloured text under lores
IIeDHires	dc.b	0		;$C05E/$C05F double hires switch
RgbMode		dc.b	0		;RGB card: 0 140 colours, 1 160, 2 mixed, 3 560 b/w
DHMixF		dc.b	0		;(DHGroup scratch)
DHRaw		dc.b	0,0,0,0		;(DHGroup: the group's bytes)
IIeDHMix	dc.b	0		;double hires shown with 4 text lines
IIeMixN		dc.b	0		;(IIe80Upd scratch)
IIe80Redo	dc.b	0		;redraw it / bring it to front again
	CNOP	0,2
IIeRmLo		dc.w	0		;page range for IIeRemapR / IIeApplyPBR
IIeRmHi		dc.w	$c0
T80Bpr		dc.w	80
IIeDHBase	dc.w	$2000		;double hires page shown
T80Cols		dc.w	$000,$fff,$000,$000,$000,$000,$000,$000	;80 columns
		dc.w	$000,$000,$000,$000,$000,$000,$000,$000
DHCols		dc.w	$000,$d03,$009,$d2d,$072,$555,$22f,$6af	;the 16 lores
		dc.w	$850,$f60,$aaa,$f98,$1d0,$ff0,$4f9,$fff	;  colours
* Double hires: 4 dots (first dot = bit 0) -> lores colour number. The
* first dot alone is dark blue (2), the fourth magenta (1): rotate left
* one bit (Apple IIe Technical Reference, double hires colours; AppleWin).
DHMap		dc.b	0,2,4,6,8,10,12,14,1,3,5,7,9,11,13,15
	CNOP	0,4
HiPlanes	dc.l	0,0,0,0		;the hires screen's four bitplanes
T80Screen	dc.l	0
T80Plane	dc.l	0
* Double hires, both pages kept (DH2On): page 1 is drawn into DHSet1 (the
* screen's own planes), page 2 into DHSet2, and a flip only shows the
* other set (DHShow). DHOk1 / DHOk2: that set is up to date.
DHSet1		dc.l	0,0,0,0
DHSet2		dc.l	0,0,0,0
DHMem		dc.l	0		;DHSet2's memory (0: none, one set only)
DHMemSize	dc.l	0
DHDraw		dc.l	HiPlanes	;the set DHGroup draws into (DHAddr)
DH2On		dc.b	0
DHOk1		dc.b	0
DHOk2		dc.b	0
	CNOP	0,4
IIeForceMain	dc.b	0		;map everything main (video redraws)
IIeVidAux	dc.b	0		;a video page is mapped to aux
IIeLazy		dc.b	0		;RAMWRT pages use IIePB_Lazy
IIeWrCnt	dc.b	0		;quick RAMWRT flips in a row
IIeLazyAll	dc.b	0		;v1.0: lazy, every video page in IIeLazyRW
	CNOP	0,4
IIeWrLast	dc.l	0		;Cycles at the last RAMWRT flip
IIeLzLast	dc.l	0		;v1.0: Cycles at the last flip in lazy mode
	CNOP	0,4
IIeBuf0		dc.l	0		;Apple memory buffer 0 (Kralian's Mem)
IIeBuf1		dc.l	0		;buffer 1 (0: no aux memory)
IIeOther	dc.l	0		;the buffer the 6502 does not read now
IIeView		dc.b	0		;0/1: buffer the 6502 reads (= RAMRD)
IIeCxDirty	dc.b	0		;$C100-$CFFF changed in the view since
				 	;  the last view swap
	CNOP	0,4
IIeBankMain	dc.l	0		;language card bank sets (Bank_PtrVar)
IIeBankAux	dc.l	0

	SECTION	A2KBSS,BSS
DHMark		ds.b	$2000		;double hires pair waiting for DHFlush
DHList		ds.w	$2000		;  and the list of them
DHPend		ds.w	1		;  (how many)
	CNOP	0,4
IIeIntRom	ds.b	$1000		;$C000-$CFFF of the //e ROM file
IIeSlotRom	ds.b	$1000		;$C000-$CFFF as the slots show it
IIePageR	ds.b	$c0		;read bank per page (0 main, 1 aux)
IIeXch		ds.b	$c0		;1: buffer 0 holds aux, buffer 1 main
IIeLazyRW	ds.b	$c0		;lazy: page follows RAMRD / RAMWRT
IIePageW	ds.b	$c0		;write bank per page
IIeSaved	ds.l	$c0		;Kralian's write table entries (main)
IIeInst		ds.l	$c0		;what IIeApplyPB put in the table
C40Buf		ds.w	8		;(C40Plot: the cell's lines)
C40Off		dc.l	0		;(C40Plot: offset in a plane)
C40Bit		dc.l	0		;(C40Plot: bit offset, -1 = word cell)
MHTbl		ds.w	256	;hires byte -> 14 pixels (MHBuild)
T80Tbl		ds.w	$400	;text offset -> 80-col cell (-1 = hole)

	SECTION	APPLEII,CODE

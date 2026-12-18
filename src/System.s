*-------------------------------------------------------------------------*
* System.s - playing nicely with the OS (A2 1.0)
*
* Audio:  the speaker ($C030) toggles a DC level straight into AUD0DAT and
*         AUD1DAT (no DMA) - lowest latency there is, so it stays. What was
*         missing is ownership: the channels are now allocated from
*         audio.device first. If someone else holds them A2 runs silent
*         instead of trampling their sound. SoundOK guards every write.
* Screen: optional screen mode, chosen from the start box and kept in
*         ENV(ARC):A2.ScreenMode as 8 hex digits. Native modes only, at
*         least 320x200 with 4 colours, no HAM/EHB/dual playfield/lace;
*         the video code needs a 40 byte wide planar bitmap.
*-------------------------------------------------------------------------*

	SECTION	APPLEII,CODE
	CNOP	0,4

*-----------------------------------------------------------------------
OpenAudio:
	movem.l	d2/a2/a6,-(sp)
	CALLEXEC CreateMsgPort
	move.l	d0,AudioPort
	beq.b	.x
	move.l	d0,a0
	move.l	#ioa_SIZEOF,d0
	CALLEXEC CreateIORequest
	move.l	d0,AudioIO
	beq.b	.x
	move.l	d0,a1
	move.b	#127,LN_PRI(a1)			;allocation priority: not stealable
	move.l	#AudioMap,ioa_Data(a1)		;channels 0 + 1 (left + right)
	move.l	#1,ioa_Length(a1)
	lea	audioname,a0
	moveq.l	#0,d0
	moveq.l	#0,d1
	CALLEXEC OpenDevice			;allocates, or fails at once
	tst.b	d0
	bne.b	.x
	st	SoundOK
	move.b	PrefSound,SoundUse		;v1.0: and the Sound setting
.x	movem.l	(sp)+,d2/a2/a6
	rts

CloseAudio:
	tst.b	SoundOK
	beq.b	.nodev
	move.w	#0,Hardware+aud0+ac_vol.l	;no DC level left behind
	move.w	#0,Hardware+aud1+ac_vol.l
	move.l	AudioIO,a1
	CALLEXEC CloseDevice			;frees the channels
	sf	SoundOK
.nodev	move.l	AudioIO,d0
	beq.b	.noio
	move.l	d0,a0
	CALLEXEC DeleteIORequest
	clr.l	AudioIO
.noio	move.l	AudioPort,d0
	beq.b	.x
	move.l	d0,a0
	CALLEXEC DeleteMsgPort
	clr.l	AudioPort
.x	rts

*-----------------------------------------------------------------------
* Workbench start (v1.0). Apple 2000 only ran from a Shell (it quit when
* Output() was 0). From an icon: keep the WBStartup message (replied at the
* very end), change to the program's drawer so the ROM files are found,
* send messages to NIL:, read tooltypes (IIE = Apple //e, TWODRIVES = a
* second drive) and take a disk image given as a project argument
* (shift-click, or the image's default tool).
WbGetMsg:					;first thing in OpenAll: exec only
	movem.l	d0-d1/a0-a1/a6,-(sp)
	sub.l	a1,a1
	CALLEXEC FindTask
	move.l	d0,a0
	tst.l	pr_CLI(a0)
	bne.b	.x				;started from a Shell
	lea	pr_MsgPort(a0),a0
	move.l	a0,-(sp)
	CALLEXEC WaitPort
	move.l	(sp)+,a0
	CALLEXEC GetMsg
	move.l	d0,WBenchMsg
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

WbSetup:					;after dos.library is open
	movem.l	d0-d3/a0-a2/a6,-(sp)
	move.l	WBenchMsg,d0
	beq	.x
	move.l	d0,a2
	move.l	sm_ArgList(a2),a0
	move.l	wa_Lock(a0),d1			;the program's drawer
	CALLDOS	CurrentDir
	move.l	d0,WbOldDir
	st	WbDirSet
	tst.l	MyChannel			;no console: messages go to NIL:
	bne.b	.ch
	move.l	#.nil,d1
	move.l	#MODE_NEWFILE,d2
	CALLDOS	Open
	move.l	d0,MyChannel
	move.l	d0,WbNil
.ch	lea	.iname,a1			;tooltypes
	moveq.l	#36,d0
	CALLEXEC OpenLibrary
	tst.l	d0
	beq.b	.proj
	move.l	d0,a6
	move.l	sm_ArgList(a2),a0
	move.l	wa_Name(a0),a0
	jsr	_LVOGetDiskObject(a6)
	tst.l	d0
	beq.b	.ci
	move.l	d0,-(sp)
	move.l	d0,a0
	move.l	do_ToolTypes(a0),a0
	move.l	a0,-(sp)
	lea	.tIIE,a1
	jsr	_LVOFindToolType(a6)
	tst.l	d0
	sne	ArgIIe
	move.l	(sp),a0
	lea	.tEnh,a1			;ENHANCED: enhanced //e (65C02)
	jsr	_LVOFindToolType(a6)
	tst.l	d0
	beq.b	.ne
	st	ArgIIe
	st	ArgEnh
.ne	move.l	(sp)+,a0
	lea	.t2D,a1
	jsr	_LVOFindToolType(a6)
	tst.l	d0
	sne	ArgTwoDrives
	move.l	(sp)+,a0
	jsr	_LVOFreeDiskObject(a6)
.ci	move.l	a6,a1
	CALLEXEC CloseLibrary
.proj	cmp.l	#2,sm_NumArgs(a2)		;a disk image as project argument?
	blo.b	.x
	move.l	sm_ArgList(a2),a0
	lea	wa_SIZEOF(a0),a0		;second WBArg
	move.l	a0,-(sp)
	move.l	wa_Lock(a0),d1
	move.l	#ArgDiskName,d2
	move.l	#256,d3
	CALLDOS	NameFromLock
	move.l	(sp)+,a0
	tst.l	d0
	beq.b	.bad
	move.l	#ArgDiskName,d1
	move.l	wa_Name(a0),d2
	move.l	#256,d3
	CALLDOS	AddPart
	tst.l	d0
	bne.b	.x
.bad	clr.b	ArgDiskName
.x	movem.l	(sp)+,d0-d3/a0-a2/a6
	rts
.nil	dc.b	"NIL:",0
.iname	dc.b	"icon.library",0
.tIIE	dc.b	"IIE",0
.t2D	dc.b	"TWODRIVES",0
.tEnh	dc.b	"ENHANCED",0
	EVEN

WbCleanup:					;exit path, dos.library still open
	movem.l	d0-d1/a0-a1/a6,-(sp)
	tst.b	WbDirSet
	beq.b	.d
	move.l	WbOldDir,d1
	CALLDOS	CurrentDir
	sf	WbDirSet
.d	move.l	WbNil,d1
	beq.b	.x
	CALLDOS	Close
	clr.l	WbNil
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

WbReply:					;the very end: give the message back
	tst.l	WBenchMsg
	beq.b	.x
	CALLEXEC Forbid				;(we are unloaded after this)
	move.l	WBenchMsg,a1
	CALLEXEC ReplyMsg
.x	rts

WBenchMsg	dc.l	0
WbOldDir	dc.l	0
WbNil		dc.l	0
WbDirSet	dc.b	0
	EVEN

*-----------------------------------------------------------------------
* Drive lights (v1.0). Kralian showed "DRIVE ONE : TK $xx" in a white bar
* below the picture while the drive ran. Now: one small light per drive in
* that strip (rows 195-196, right side), lit while the drive's motor is on.
* A user copper list makes colour 1 dim green from row LED_ROW down, so the
* strip is green in every video mode (the picture above is untouched).
* F7 turns the lights off/on; ENV(ARC):A2.DriveLights remembers it.
LED_ROW		EQU	193
LED_GREEN	EQU	$040			;dim green (OCS $0RGB)

LedCopperInit:					;after the screen opened (main task)
	move.l	a0,-(sp)
	move.l	MyScreen,a0
	bsr.b	LedCopperFor
	move.l	(sp)+,a0
	rts

* LedCopperFor - a0 = screen: colour 1 dim green from LED_ROW down.
LedCopperFor:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	move.l	a0,LedScr
	move.l	#ucl_SIZEOF,d0
	move.l	#MEMF_PUBLIC!MEMF_CLEAR,d1
	CALLEXEC AllocMem
	move.l	d0,LedUcl
	beq	.x				;no memory: lights stay colour 1
	move.l	d0,a0
	moveq.l	#3,d0
	CALLGRAF UCopperListInit
	move.l	LedUcl,a1
	move.l	#LED_ROW,d0
	moveq.l	#0,d1
	CALLGRAF CWait
	move.l	LedUcl,a1
	CALLGRAF CBump
	move.l	LedUcl,a1
	move.l	#$dff182,d0			;color01
	move.l	#LED_GREEN,d1
	CALLGRAF CMove
	move.l	LedUcl,a1
	CALLGRAF CBump
	move.l	LedUcl,a1
	move.l	#10000,d0			;CEND
	move.l	#255,d1
	CALLGRAF CWait
	move.l	LedUcl,a1
	CALLGRAF CBump
	CALLEXEC Forbid
	move.l	LedScr,a0
	move.l	LedUcl,sc_ViewPort+vp_UCopIns(a0)	;CloseScreen frees it
	CALLEXEC Permit
	move.l	LedScr,a0
	CALLINT	MakeScreen
	CALLINT	RethinkDisplay
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

* DrawLeds - draw both lights from LedState into all mode plane sets.
DrawLeds:
	movem.l	d0-d2/a0-a1,-(sp)
	moveq.l	#0,d0				;drive 1 byte
	moveq.l	#0,d1				;drive 2 byte
	tst.b	LedsOff
	bne.b	.go
	btst.b	#0,LedState
	beq.b	.d2
	move.b	#$7e,d0
.d2	btst.b	#1,LedState
	beq.b	.go
	move.b	#$7e,d1
.go	lea	.sets,a1
	moveq.l	#4-1,d2
.set	move.l	(a1)+,a0
	move.l	(a0),a0				;first bitplane of that mode
	cmp.l	#0,a0
	beq.b	.nx
	lea	195*40+36(a0),a0		;rows 195-196, x 288 / 304
	move.b	d0,(a0)
	move.b	d0,40(a0)
	move.b	d1,2(a0)
	move.b	d1,42(a0)
.nx	dbf	d2,.set
	move.l	T80Plane,d2			;//e 640-wide screen: same place,
	beq.b	.x				;  12 hires pixels per light
	move.l	d2,a0
	move.w	T80Bpr,d2
	cmp.b	#3,IIe80Disp			;placed 160 lines down: line 35
	beq.b	.m3
	cmp.b	#7,IIe80Disp
	beq.b	.m3
	mulu.w	#195,d2
	bra.b	.r
.m3	mulu.w	#35,d2
.r
	lea	72(a0,d2.l),a0
	move.w	T80Bpr,d2
	bsr.b	.wide
	move.b	d1,d0
	addq.l	#4,a0
	bsr.b	.wide
.x	movem.l	(sp)+,d0-d2/a0-a1
	rts
.wide	tst.b	d0				;d0 = 0 or $7e
	sne	d0
	and.b	#$3f,d0
	move.b	d0,(a0)
	move.b	d0,(a0,d2.w)
	add.b	d0,d0
	add.b	d0,d0				;$fc
	move.b	d0,1(a0)
	move.b	d0,1(a0,d2.w)
	rts
.sets	dc.l	Hgr1_Planes,Hgr2_Planes,Gr1_Planes,Gr2_Planes

* LedMotor - from the disk switches: d0 = new LedState (bit 0 drive 1,
* bit 1 drive 2). Draws only when it changed. Keeps all registers.
LedMotor:
	cmp.b	LedState,d0
	beq.b	.x
	move.b	d0,LedState
	bsr	DrawLeds
.x	rts

*-----------------------------------------------------------------------
* Monochrome (v1.0, setting A2.Monochrome): a palette change only. Lit
* hires pixels show white (colour entries 8-15 of the hires table), lores
* and double hires colours show as their brightness in grey (lores entries
* 16-31, DHCols). Text is white already. The colour values are kept in
* MonoSave the first time.
MonoApply:
	movem.l	d0-d3/a0-a2/a6,-(sp)
	tst.b	MonoSaved
	bne.b	.sv
	lea	HiResColorTable+2+8*2,a0	;keep the colour values
	lea	MonoSave,a1
	moveq.l	#8-1,d0
.s1	move.w	(a0)+,(a1)+
	dbf	d0,.s1
	lea	GrColorTable+2+16*2,a0
	moveq.l	#16-1,d0
.s2	move.w	(a0)+,(a1)+
	dbf	d0,.s2
	lea	DHCols,a0
	moveq.l	#16-1,d0
.s3	move.w	(a0)+,(a1)+
	dbf	d0,.s3
	st	MonoSaved
.sv	lea	MonoSave,a2
	lea	HiResColorTable+2+8*2,a0	;hires: lit = white
	moveq.l	#8-1,d0
.h	move.w	(a2)+,d1
	tst.b	PrefMono
	beq.b	.hw
	tst.w	d1
	beq.b	.hw
	move.w	#$0eee,d1
.hw	move.w	d1,(a0)+
	dbf	d0,.h
	lea	GrColorTable+2+16*2,a0		;lores: grey
	moveq.l	#16-1,d0
	bsr.b	.grey
	lea	DHCols,a0			;double hires: grey
	moveq.l	#16-1,d0
	bsr.b	.grey
	move.l	MyScreen,d0			;show it now
	beq.b	.x
	move.l	LastColorTable,d1
	beq.b	.t80
	move.l	d1,a1
	move.l	d0,a0
	lea	sc_ViewPort(a0),a0
	move.w	(a1)+,d0
	CALLGRAF LoadRGB4
.t80	cmp.b	#2,IIe80Disp
	bne.b	.x
	lea	DHCols,a1
	jsr	HiPalette
	jsr	DHRedraw			;140 colours <-> 560 white pixels
.x	movem.l	(sp)+,d0-d3/a0-a2/a6
	rts
* .grey - d0+1 entries from (a2)+ to (a0)+, as grey if PrefMono
.grey	move.w	(a2)+,d1
	tst.b	PrefMono
	beq.b	.gw
	move.w	d1,d2				;y = (3r + 6g + b) / 10
	lsr.w	#8,d2
	and.w	#$f,d2
	mulu.w	#3,d2
	move.w	d1,d3
	lsr.w	#4,d3
	and.w	#$f,d3
	mulu.w	#6,d3
	add.w	d3,d2
	move.w	d1,d3
	and.w	#$f,d3
	add.w	d3,d2
	addq.w	#5,d2
	ext.l	d2
	divu.w	#10,d2
	move.w	d2,d1				;$0yyy
	lsl.w	#4,d1
	or.w	d2,d1
	lsl.w	#4,d1
	or.w	d2,d1
.gw	move.w	d1,(a0)+
	dbf	d0,.grey
	rts

* LoadLedPref / SaveLedPref - ENV:A2.DriveLights, "0" = off.
LoadLedPref:
	movem.l	d0-d4/a0-a1,-(sp)
	move.l	#LedVarName,d1
	move.l	#SMBuf,d2
	moveq.l	#4,d3
	move.l	#GVF_GLOBAL_ONLY,d4
	CALLDOS	GetVar
	tst.l	d0
	ble.b	.x
	cmp.b	#'0',SMBuf
	seq	LedsOff
.x	movem.l	(sp)+,d0-d4/a0-a1
	rts

SaveLedPref:
	movem.l	d0-d4/a0-a1,-(sp)
	move.b	#'1',SMBuf
	tst.b	LedsOff
	beq.b	.on
	move.b	#'0',SMBuf
.on	clr.b	SMBuf+1
	move.l	#LedVarName,d1
	move.l	#SMBuf,d2
	moveq.l	#1,d3
	move.l	#GVF_GLOBAL_ONLY!GVF_SAVE_VAR,d4
	CALLDOS	SetVar
	movem.l	(sp)+,d0-d4/a0-a1
	rts

LedVarName	dc.b	"A2.DriveLights",0
	CNOP	0,2
MonoSave	ds.w	8+16+16			;colour values (MonoApply)
MonoSaved	dc.b	0
PrefMono	dc.b	0			;$ff: monochrome (A2.Monochrome)
	CNOP	0,2
LedScr		dc.l	0			;(LedCopperFor scratch)
LedState	dc.b	0			;bit 0: drive 1 lit, bit 1: drive 2
LedsOff		dc.b	0			;$ff: no lights (F7)
	EVEN
LedUcl		dc.l	0

*-----------------------------------------------------------------------
* LoadScreenMode - ScreenModeID from ENV:A2.ScreenMode (or INVALID_ID)
LoadScreenMode:
	movem.l	d2-d4,-(sp)
	move.l	#INVALID_ID,ScreenModeID
	move.l	#SMVarName,d1
	move.l	#SMBuf,d2
	moveq.l	#16,d3
	move.l	#GVF_GLOBAL_ONLY,d4
	CALLDOS	GetVar
	tst.l	d0
	ble.b	.x
	lea	SMBuf,a0
	moveq.l	#0,d1				;value
	moveq.l	#0,d2				;digits
.lp	moveq.l	#0,d0
	move.b	(a0)+,d0
	cmp.b	#' ',d0				;NUL, newline, space: end
	bls.b	.end
	cmp.b	#'$',d0
	beq.b	.lp
	cmp.b	#'0',d0
	blo.b	.x
	cmp.b	#'9',d0
	bhi.b	.alpha
	sub.b	#'0',d0
	bra.b	.add
.alpha	or.b	#$20,d0
	cmp.b	#'a',d0
	blo.b	.x
	cmp.b	#'f',d0
	bhi.b	.x
	sub.b	#'a'-10,d0
.add	lsl.l	#4,d1
	or.b	d0,d1
	addq.l	#1,d2
	cmp.l	#8,d2
	bhi.b	.x
	bra.b	.lp
.end	tst.l	d2
	beq.b	.x
	move.l	d1,ScreenModeID
.x	movem.l	(sp)+,d2-d4
	rts

*-----------------------------------------------------------------------
* SaveScreenMode - write ScreenModeID to ENV: and (V39+) ENVARC:
SaveScreenMode:
	movem.l	d2-d4,-(sp)
	move.l	ScreenModeID,d1
	lea	SMBuf,a0
	moveq.l	#7,d2
.dig	rol.l	#4,d1
	move.b	d1,d0
	and.b	#$0f,d0
	add.b	#'0',d0
	cmp.b	#'9',d0
	bls.b	.put
	add.b	#'A'-'9'-1,d0
.put	move.b	d0,(a0)+
	dbf	d2,.dig
	clr.b	(a0)
	move.l	#SMVarName,d1
	move.l	#SMBuf,d2
	moveq.l	#8,d3
	move.l	#GVF_GLOBAL_ONLY!GVF_SAVE_VAR,d4
	CALLDOS	SetVar
	movem.l	(sp)+,d2-d4
	rts

*-----------------------------------------------------------------------
* AskScreenMode - ASL screen mode requester (on Workbench, before our screen)
AskScreenMode:
	movem.l	d2/a2,-(sp)
	move.l	ScreenModeID,d0
	cmp.l	#INVALID_ID,d0
	bne.b	.have
	moveq.l	#0,d0				;default monitor, LowRes
.have	move.l	d0,.tInit
	move.l	#ASL_ScreenModeRequest,d0
	lea	.Tags,a0
	CALLASL	AllocAslRequest
	move.l	d0,a2
	tst.l	d0
	beq.b	.x
	move.l	a2,a0
	sub.l	a1,a1
	CALLASL	AslRequest
	tst.l	d0
	beq.b	.free				;cancelled: keep what we had
	move.l	sm_DisplayID(a2),d2

	sub.l	a0,a0				;must be LowRes class (nominal <= 400 wide)
	lea	DimBuf,a1
	move.l	#dim_SIZEOF,d0
	move.l	#DTAG_DIMS,d1
	CALLGRAF GetDisplayInfoData
	tst.l	d0
	beq.b	.bad
	lea	DimBuf,a0
	move.w	dim_Nominal+ra_MaxX(a0),d0
	sub.w	dim_Nominal+ra_MinX(a0),d0
	cmp.w	#400,d0
	bhs.b	.bad
	move.l	d2,ScreenModeID
	bsr	SaveScreenMode
	bra.b	.free
.bad	EZREQ	.BadTtl,.BadMsg,.BadAns
.free	move.l	a2,a0
	CALLASL	FreeAslRequest
.x	movem.l	(sp)+,d2/a2
	rts

.Tags	dc.l	ASLSM_TitleText,.Title
	dc.l	ASLSM_InitialDisplayID
.tInit	dc.l	0
	dc.l	ASLSM_PropertyFlags,0
	dc.l	ASLSM_PropertyMask,DIPF_IS_FOREIGN!DIPF_IS_LACE!DIPF_IS_HAM!DIPF_IS_EXTRAHALFBRITE!DIPF_IS_DUALPF!DIPF_IS_PF2PRI
	dc.l	ASLSM_MinWidth,320
	dc.l	ASLSM_MinHeight,200
	dc.l	ASLSM_MinDepth,2
	dc.l	TAG_DONE
.Title	dc.b	"A2 screen mode (a LowRes one)",0
.BadTtl	dc.b	"Screen mode",0
.BadMsg	dc.b	"Please pick a LowRes mode",10
	dc.b	"(320 pixels wide). Mode not changed.",0
.BadAns	dc.b	"OK",0
	EVEN

*-----------------------------------------------------------------------
* OpenMyScreen - open MyNewScreen in ScreenModeID, else in the default mode
* Return: d0 = screen or 0
OpenMyScreen:
	move.l	ScreenModeID,d0
	cmp.l	#INVALID_ID,d0
	beq.b	.def
	move.l	d0,.tID
	lea	MyNewScreen,a0
	lea	.Tags,a1
	CALLINT	OpenScreenTagList
	tst.l	d0
	bne.b	.x				;else the saved mode is not available here
.def	lea	MyNewScreen,a0
	sub.l	a1,a1
	CALLINT	OpenScreenTagList
.x	rts

.Tags	dc.l	SA_DisplayID
.tID	dc.l	0
	dc.l	TAG_DONE

*-----------------------------------------------------------------------
* ParseArgs - command line: [-2] [diskimage]   (name may be "quoted")
* Sets ArgTwoDrives and ArgDiskName (empty if none).
ParseArgs:
	tst.l	WBenchMsg			;v1.0: from Workbench, WbSetup did it
	bne	.wb
	movem.l	d2-d3,-(sp)
	clr.b	ArgDiskName
	clr.b	ArgDisk2Name
	sf	ArgTwoDrives
	move.l	StartA0,a0
	move.l	StartD0,d1			;length (may end in a newline)
.skip	tst.l	d1
	ble	.done
	move.b	(a0),d0
	cmp.b	#' ',d0
	bhi.b	.tok
	addq.l	#1,a0
	subq.l	#1,d1
	bra.b	.skip
.tok	cmp.b	#'-',d0
	bne.b	.name
	cmp.b	#'2',1(a0)
	bne.b	.e
	st	ArgTwoDrives
.e	move.b	1(a0),d2
	or.b	#$20,d2
	cmp.b	#'e',d2				;-e: Apple //e (v1.0)
	bne.b	.c
	st	ArgIIe
.c	cmp.b	#'c',d2				;-c: enhanced //e, 65C02 (step 5)
	bne.b	.p
	st	ArgIIe
	st	ArgEnh
.p	cmp.b	#'p',d2				;-p: Apple ][+ even if //e is saved
	bne.b	.skiptok
	st	ArgPlus
.skiptok
	tst.l	d1
	ble.b	.done
	cmp.b	#' ',(a0)
	bls.b	.skip
	addq.l	#1,a0
	subq.l	#1,d1
	bra.b	.skiptok
.name	lea	ArgDiskName,a1			;first name: drive 1
	tst.b	(a1)
	beq.b	.nm
	lea	ArgDisk2Name,a1			;second name: drive 2 (v1.0)
	tst.b	(a1)
	bne.b	.skiptok			;(a third is ignored)
	st	ArgTwoDrives
.nm	move.l	a1,d3
	add.l	#254,d3				;d3 = end of the buffer
	moveq.l	#0,d2				;d2 = quoted
	cmp.b	#'"',d0
	bne.b	.cp
	moveq.l	#1,d2
	addq.l	#1,a0
	subq.l	#1,d1
.cp	tst.l	d1
	ble.b	.end
	move.b	(a0),d0
	tst.l	d2
	beq.b	.unq
	cmp.b	#'"',d0
	beq.b	.endq
	cmp.b	#10,d0
	beq.b	.end
	bra.b	.put
.unq	cmp.b	#' ',d0
	bls.b	.end
.put	cmp.l	d3,a1
	bhs.b	.adv
	move.b	d0,(a1)+
.adv	addq.l	#1,a0
	subq.l	#1,d1
	bra.b	.cp
.endq	addq.l	#1,a0				;past the closing quote
	subq.l	#1,d1
.end	clr.b	(a1)
	bra	.skip
.done	movem.l	(sp)+,d2-d3
.wb	rts

*-----------------------------------------------------------------------
* LoadArgDisk - load ArgDiskName into drive 1 before the 6502 starts
* (the Autostart ROM then boots it). Errors go to the CLI.
LoadArgDisk:
	movem.l	d2-d7/a2-a6,-(sp)
	lea	ArgDiskName,a5
	moveq.l	#0,d7
	bra.b	LoadDiskGo

* LoadStartDisks - at start: the disk given (or the saved Drive 1 disk)
* into drive 1, the saved Drive 2 disk into drive 2 if there is one.
LoadStartDisks:
	tst.b	ArgDiskName
	bne.b	.d1
	lea	PrefDisk1,a0			;no disk given: the saved one
	lea	ArgDiskName,a1
.cp	move.b	(a0)+,(a1)+
	bne.b	.cp
.d1	bsr	LoadArgDisk
	tst.l	disk_Buffer2
	beq.b	.x
	lea	ArgDisk2Name,a0			;a second name on the command line
	tst.b	(a0)				;  wins over the saved one
	bne.b	.d2
	lea	PrefDisk2,a0
.d2	moveq.l	#1,d0
	bra	LoadDiskFile
.x	rts

* LoadDiskFile - a0 = file name, d0 = drive (0/1): load a disk image into
* that drive (Settings window, start disks). Errors go to the CLI.
LoadDiskFile:
	movem.l	d2-d7/a2-a6,-(sp)
	move.l	a0,a5
	move.l	d0,d7
LoadDiskGo:
	tst.b	(a5)
	beq	.x
	move.l	a5,d1
	move.l	#MODE_OLDFILE,d2
	CALLDOS	Open
	move.l	d0,d4
	beq	.err
	move.l	d4,d1
	jsr	ReadDiskFile			;same scratch buffer as the requester load
	move.l	d0,d5				;  (or a WOZ's own, freed at .x)
	move.l	d4,d1
	CALLDOS	Close
	tst.l	d5
	ble	.err

	move.l	(disk_Buffer.l,d7.w*4),Dest_Disk_Buffer
	move.l	ImgBuf,a0
	move.l	d5,d0
	move.l	a5,a1
	jsr	IdentifyDiskFile
	cmp.l	#-1,d0
	beq	.bin				;not a disk: maybe a DOS 3.3 binary
	tst.l	d0
	bmi	.err
	cmp.l	#FMT_DDD,d0
	beq.b	.ddd
	jsr	LoadDiskImage
	bra.b	.named
.ddd	jsr	FillDiskFF
	jsr	DecompressDisk

.named	move.l	a5,d1				;remember the name for Save
	CALLDOS	FilePart
	move.l	d0,a0
	move.l	(LoadSaveNmPtrs.l,d7.w*4),a1
	moveq.l	#118,d0
.cpy	move.b	(a0)+,(a1)+
	dbeq	d0,.cpy
	clr.b	(a1)
	clr.b	(disk_Changed.l,d7.w)
	move.l	a5,d1				;write protected if the file is
	move.l	d7,d0
	bsr	SetDiskProt
	move.l	a5,a0				;and the full name (Settings window)
	lea	CurDisk1,a1
	tst.w	d7
	beq.b	.cn
	lea	CurDisk2,a1
.cn	move.w	#255-1,d0
.cc	move.b	(a0)+,(a1)+
	dbeq	d0,.cc
	clr.b	(a1)
	tst.w	d7
	bne	.x
	jsr	PickBootRom
	bra	.x

* v1.0: a DOS 3.3 binary file (little-endian load address, length, data)
* is copied into Apple memory and the 6502 starts at its address instead
* of the RESET vector (ArgRunPC, read by Start6502). Used for CPU tests.
.bin	cmp.l	#ArgDiskName,a5			;(only the disk given at start)
	bne	.err
	move.l	InstTbl_Var,a0
	moveq.l	#0,d0
	move.b	1(a0),d0
	lsl.w	#8,d0
	move.b	(a0),d0				;d0 = load address
	moveq.l	#0,d1
	move.b	3(a0),d1
	lsl.w	#8,d1
	move.b	2(a0),d1			;d1 = length
	tst.w	d0
	beq	.err				;0 cannot be a start address here
	tst.w	d1
	beq	.err
	move.l	d1,d2
	addq.l	#4,d2
	cmp.l	d5,d2
	bhi	.err				;file shorter than its header says
	move.l	d0,d2
	add.l	d1,d2
	cmp.l	#$c000,d2
	bhi	.err				;must end below the I/O page
	move.l	d0,ArgRunPC
	move.l	Mem_PtrVar,a1
	add.l	d0,a1
	addq.l	#4,a0
	subq.l	#1,d1
.bcp	move.b	(a0)+,(a1)+
	dbf	d1,.bcp
	bra	.x

.err	move.l	MyChannel,d1
	move.l	#.ErrMsg,d2
	moveq.l	#.ErrEnd-.ErrMsg,d3
	CALLDOS	Write
	move.l	a5,d1
	CALLDOS	PutStr
	move.l	#.Nl,d1
	CALLDOS	PutStr
.x	jsr	FreeDiskFile			;(a big WOZ's own buffer)
	movem.l	(sp)+,d2-d7/a2-a6
	rts

.ErrMsg	dc.b	"A2: could not use disk image "
.ErrEnd
.Nl	dc.b	10,0
	EVEN

* SetDiskProt - d1 = file name, d0 = drive (0/1). v1.0: a disk image whose
* AmigaDOS write bit is off ("Protect image -w") goes in write protected:
* $C08E shows it and nothing is written. Wizardry (1981) will not start
* from a boot disk it can write to. R-Amiga W changes it for the session.
SetDiskProt:
	movem.l	d0-d4/a0-a1/a6,-(sp)
	move.l	d0,d4
	clr.b	(disk_WProt.l,d4.w)
	tst.b	WozWP				;a WOZ image that says so itself
	beq.b	.nw
	sf	WozWP
	st	(disk_WProt.l,d4.w)
.nw	moveq.l	#-2,d2				;ACCESS_READ
	CALLDOS	Lock
	move.l	d0,d3
	beq.b	.x
	move.l	d3,d1
	move.l	#ProtFib,d2
	CALLDOS	Examine
	tst.l	d0
	beq.b	.ul
	btst	#2,ProtFib+116+3		;fib_Protection, FIBB_WRITE: set = no
	beq.b	.ul
	st	(disk_WProt.l,d4.w)
.ul	move.l	d3,d1
	CALLDOS	UnLock
.x	tst.b	(disk_WProt.l,d4.w)		;say so: programs that want to write
	beq.b	.q				;  (AppleWorks) only complain later
	move.b	d4,d0
	add.b	#'1',d0
	move.b	d0,.msg+10
	move.l	#.msg,NewStatusMsgPtr
.q	movem.l	(sp)+,d0-d4/a0-a1/a6
	rts
.msg	dc.b	"     DISK 1 WRITE PROTECTED (R-AMIGA W)",0,40
	CNOP	0,4
ProtFib	ds.l	65				;FileInfoBlock (260 bytes, long aligned)

* EjectDrive - d0 = drive (0/1): no disk in it (all sync bytes, no name).
EjectDrive:
	movem.l	d0-d1/a0-a1,-(sp)
	move.l	(disk_Buffer.l,d0.w*4),d1
	beq.b	.x
	move.l	d1,Dest_Disk_Buffer
	move.l	d0,-(sp)
	jsr	FillDiskFF			;(uses d0-d1/a0)
	move.l	(sp)+,d0
	clr.b	(disk_Changed.l,d0.w)
	clr.b	(disk_WProt.l,d0.w)
	move.l	(LoadSaveNmPtrs.l,d0.w*4),a0
	clr.b	(a0)
	lea	CurDisk1,a0
	tst.w	d0
	beq.b	.c
	lea	CurDisk2,a0
.c	clr.b	(a0)
.x	movem.l	(sp)+,d0-d1/a0-a1
	rts

*-----------------------------------------------------------------------
ArgTwoDrives	dc.b	0
ArgIIe		dc.b	0			;-e: load _AppleIIe.Rom
ArgPlus		dc.b	0			;-p: ][+ whatever is saved
	EVEN
ArgDiskName	ds.b	256
ArgDisk2Name	ds.b	256			;v1.0: A2 disk1 disk2

AudioMap	dc.b	%0011			;channels 0 and 1
SoundOK		dc.b	0
audioname	dc.b	"audio.device",0
SMVarName	dc.b	"A2.ScreenMode",0
	EVEN
AudioPort	dc.l	0
AudioIO		dc.l	0
ScreenModeID	dc.l	INVALID_ID
SMBuf		ds.b	20

*-----------------------------------------------------------------------
* 13-sector disks (DOS 3.1/3.2 era, D5 AA B5 address marks) only boot from
* the 13-sector Disk II PROM. If _Disk13.Rom (256 bytes, 341-0009) is next
* to A2, PickBootRom puts it at $C600 whenever drive 1 holds a disk
* whose track 0 is 13-sector, and puts the normal page back otherwise.
*
* _Disk16.Rom (256 bytes, 341-0027), if there, replaces A2's own fast
* 16-sector boot page: ProDOS 1.x boot blocks copy part of the PROM into
* RAM and patch it at the real PROM's offsets, which A2's page does not
* have (those disks stop with ERR). Also the one a WOZ original expects.
LoadDisk13Rom:
	move.l	#Disk13Name,d1
	move.l	#BootRom13,d2
	bsr.b	LoadRom256
	seq	HaveRom13
	move.l	#Disk16Name,d1
	move.l	#BootRom16Real,d2
	bsr.b	LoadRom256
	bne.b	.x
	lea	BootRom16Real,a0		;use it instead of A2's page
	lea	BootRom16,a1
	moveq.l	#256/4-1,d0
.c	move.l	(a0)+,(a1)+
	dbf	d0,.c
.x	rts

* LoadRom256 - d1 = file name, d2 = 256-byte buffer: Z set if all read
LoadRom256:
	movem.l	d2-d5,-(sp)
	move.l	d2,d5
	move.l	#MODE_OLDFILE,d2
	CALLDOS	Open
	move.l	d0,d4
	beq.b	.no
	move.l	d4,d1
	move.l	d5,d2
	move.l	#256,d3
	CALLDOS	Read
	move.l	d0,d5
	move.l	d4,d1
	CALLDOS	Close
	cmp.l	#256,d5
	bra.b	.x
.no	moveq.l	#1,d0				;(Z clear)
.x	movem.l	(sp)+,d2-d5
	rts

* SaveBootRom16 - remember the $C600 page LoadDiskRom installed
SaveBootRom16:
	move.l	Mem_PtrVar,a0
	lea	(a0,$c600.l),a0
	lea	BootRom16,a1
	moveq.l	#256/4-1,d0
.c	move.l	(a0)+,(a1)+
	dbf	d0,.c
	rts

* PickBootRom - drive 1 has a new disk: choose the boot PROM for it
PickBootRom:
	movem.l	d2-d3,-(sp)
	lea	BootRom16,a1
	tst.b	HaveRom13
	beq.b	.put
	move.l	disk_Buffer,a0			;track 0 nibbles
	move.w	#disk_TrackLen-3,d0
	moveq.l	#0,d2				;D5 AA 96 seen
	moveq.l	#0,d3				;D5 AA B5 seen
.scan	cmp.b	#$d5,(a0)+
	bne.b	.nx
	cmp.b	#$aa,(a0)
	bne.b	.nx
	cmp.b	#$96,1(a0)
	bne.b	.b5
	moveq.l	#1,d2
.b5	cmp.b	#$b5,1(a0)
	bne.b	.nx
	moveq.l	#1,d3
.nx	dbf	d0,.scan
	tst.l	d2
	bne.b	.put				;has 16-sector fields: normal PROM
	tst.l	d3
	beq.b	.put
	lea	BootRom13,a1
.put	move.l	Mem_PtrVar,a0
	lea	(a0,$c600.l),a0
	tst.b	IIeMode				;//e: into the slot view, then map
	beq.b	.c0
	lea	IIeSlotRom+$600,a0
.c0	moveq.l	#256/4-1,d0
.c	move.l	(a1)+,(a0)+
	dbf	d0,.c
	tst.b	IIeMode
	beq.b	.x
	jsr	IIeMapCx
.x	st	Drive1Disk
	movem.l	(sp)+,d2-d3
	rts

* EmptySlot6 - no disk in drive 1 at start: slot 6 shows an empty $FF page,
* so the autostart ROM finds no disk controller and goes to Applesoft
* instead of spinning the drive for ever. PickBootRom (a disk loaded)
* puts the boot ROM back. (v1.0)
EmptySlot6:
	tst.b	Drive1Disk
	bne.b	.x
	move.l	Mem_PtrVar,a0
	lea	(a0,$c600.l),a0
	tst.b	IIeMode
	beq.b	.f
	lea	IIeSlotRom+$600,a0
.f	moveq.l	#256/4-1,d0
.l	move.l	#-1,(a0)+
	dbf	d0,.l
	tst.b	IIeMode
	beq.b	.x
	jsr	IIeMapCx
.x	rts

Drive1Disk	dc.b	0			;a disk image is in drive 1
	EVEN

*-----------------------------------------------------------------------
* Speed regulation (v1.0). v1.3 waited for a one-shot CIA timer per
* WaitCycPerFrame cycles: time the emulator spent behind real time (busy
* code, screen drawing) was never made up, so a game's own delay loops
* were still waited out in full and the Apple ran at ~75%. Now the 6502's
* cycle count is compared with the E-clock (timer.device ReadEClock): we
* wait only while ahead of real time, and up to MAXLAG of lag is caught up
* by running delay loops unthrottled.
* 100% = REG_HZ Apple cycles per second, scaled by CPF/WaitCycPerFrame
* (F1-F4 = 50/100/150/200%, F5 = no regulation).
REG_HZ	EQU	1020500

OpenTimer:					;-> TimerBase (0 if no timer.device)
	lea	TimerName,a0
	moveq.l	#UNIT_MICROHZ,d0
	lea	TimerReq,a1
	moveq.l	#0,d1
	CALLEXEC OpenDevice
	tst.l	d0
	bne.b	.x
	move.l	TimerReq+IO_DEVICE,TimerBase
.x	rts

CloseTimer:
	tst.l	TimerBase
	beq.b	.x
	lea	TimerReq,a1
	CALLEXEC CloseDevice
	clr.l	TimerBase
.x	rts

* RegResync - restart pacing from now (6502 start, after a pause or a
* speed change). Recomputes RegK = E-clock ticks per cycle, 16.16.
RegResync:
	movem.l	d0-d3/a0-a1/a6,-(sp)
	move.l	d3,LastStopCycle		;d3 = Cycles (EQUR comes later)
	move.l	WaitCycPerFrame,d0		;first look after one period
	bgt.b	.rn
	move.l	#$40000000,d0			;(no regulation: hardly ever)
.rn	add.l	d3,d0
	move.l	d0,RegNext
	move.l	TimerBase,d0
	beq.b	.x
	move.l	d0,a6
	lea	RegEC,a0
	jsr	-60(a6)				;ReadEClock: d0 = ticks per second
	move.l	RegEC+4,RegBase
	move.l	d0,d1
	divu.l	#20,d1
	move.l	d1,RegMaxLag			;50 ms
	move.l	WaitCycPerFrame,d2
	ble.b	.x				;no regulation: nothing to compute
	mulu.l	#REG_HZ,d2
	divu.l	#CPF,d2				;Apple cycles per second at this speed
	move.l	d0,d1
	swap	d1
	and.l	#$ffff,d1			;d1:d0 = F << 16
	swap	d0
	clr.w	d0
	divu.l	d2,d1:d0
	move.l	d0,RegK
.x	movem.l	(sp)+,d0-d3/a0-a1/a6
	rts

* RegulateWait - from the REGULATE macro: at least WaitCycPerFrame cycles
* since LastStopCycle. Uses d0/d1/a0, keeps everything else.
*
* RegNext is when the REGULATE macro calls next. While at or ahead of real
* time that is one period (WaitCycPerFrame cycles: the speaker's clicks
* stay evenly paced); while behind, it is half the lag later - no wait
* can be due before then, and ReadEClock (an OS call, ~7000 a second at
* one period) was a fifth of a stock A1200's time.
RegulateWait:
	jsr	MouseTick			;mouse card: once a frame (Mouse.s)
	jsr	SerTick				;serial card (Cards.s)
	jsr	SplitTick			;mid-screen mode changes (Split.s)
	jsr	MidTick				;changes inside lines (Mid.s)
	jsr	HgrTick				;hires rows drawn in fast RAM (HgrFast.s)
	tst.b	IIeMode
	beq.b	.ne
	jsr	IIeTick				;//e: 80-column flashing (IIe.s)
.ne
	move.l	WaitCycPerFrame,d0
	bmi	.never
	tst.l	TimerBase
	beq	.cia
	movem.l	d2/a1/a6,-(sp)
	move.l	d3,d2				;d3 = Cycles
	sub.l	LastStopCycle,d2		;c = cycles to account for
	move.l	d3,LastStopCycle
	cmp.l	#40000,d2			;keep c*RegK in 32 bits (no 64-bit
	bls.b	.c				;  mulu: the 68060 traps on it)
	move.l	#40000,d2
.c	mulu.l	RegK,d2				;ticks they take, 16.16
	clr.w	d2
	swap	d2				;d2 = target ticks after RegBase
	move.l	TimerBase,a6
.lp	lea	RegEC,a0
	jsr	-60(a6)				;ReadEClock
	move.l	RegEC+4,d0
	sub.l	RegBase,d0			;real ticks since RegBase
	cmp.l	d2,d0
	blo.b	.lp				;ahead of real time: wait
	add.l	d2,RegBase
	sub.l	d2,d0				;lag behind real time
	cmp.l	RegMaxLag,d0
	bls.b	.ok
	move.l	RegEC+4,d0			;too far behind (a pause, a slow
	sub.l	RegMaxLag,d0			;stretch): give up the excess
	move.l	d0,RegBase
	move.l	RegMaxLag,d0
.ok	move.l	WaitCycPerFrame,d1		;d0 = lag in E-clock ticks
	move.l	RegK,d2
	beq.b	.nx
	swap	d0				;(< 65536 ticks: 50 ms)
	clr.w	d0
	divu.l	d2,d0				;lag in cycles
	lsr.l	#1,d0
	cmp.l	d1,d0
	bls.b	.nx
	move.l	d0,d1
.nx	add.l	d3,d1
	move.l	d1,RegNext
	movem.l	(sp)+,d2/a1/a6
	rts

.never	move.l	d3,d1				;no regulation (F5)
	add.l	#$40000000,d1
	move.l	d1,RegNext
	rts

.cia	move.l	d3,d1				;v1.3 way, if timer.device failed
	sub.l	LastStopCycle,d1
	sub.l	d0,d1
	move.l	CIAControlReg,a0
.wait	btst.b	#0,(a0)
	bne.b	.wait
	bset.b	#0,(a0)
	move.l	WaitCycPerFrame,d0
	add.l	d0,LastStopCycle
	sub.l	d0,d1
	bpl.b	.wait
	move.l	LastStopCycle,d1
	add.l	d0,d1
	move.l	d1,RegNext
	rts

TimerName	dc.b	"timer.device",0
	EVEN
TimerBase	dc.l	0
RegBase		dc.l	0			;E-clock (low long) matching LastStopCycle
RegK		dc.l	0
RegNext		dc.l	0			;Cycles when REGULATE calls next
RegMaxLag	dc.l	0
RegEC		dc.l	0,0			;struct EClockVal
TimerReq	ds.b	IOTV_SIZE

ArgRunPC	dc.l	0			;start address of a binary given on the CLI
Disk13Name	dc.b	"_Disk13.Rom",0
Disk16Name	dc.b	"_Disk16.Rom",0
HaveRom13	dc.b	0
	EVEN

	SECTION	A2KBSS,BSS
DimBuf		ds.b	dim_SIZEOF
BootRom16	ds.b	256
BootRom16Real	ds.b	256
BootRom13	ds.b	256

	SECTION	APPLEII,CODE

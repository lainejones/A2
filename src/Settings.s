***************************************************************************
* Settings.s - A2's settings window and saved settings (A2 1.0, new, GPL v3+).
*
* The window replaces the old start box: at start (no disk given, and
* "Settings at start" on) and any time with Right-Amiga+P. GadTools, on the
* Workbench screen, laid out from the screen font.
*
* Two tabs (pages swapped with RemoveGList/AddGList):
*  Apple:
*   Machine       ][+ / //e / enhanced //e      (start only)
*   Speed         50% 100% 150% 200% unlimited  (= F1-F5)
*   Controller    joystick mouse analog paddles (= F9)
*   Upper case    //e: send capitals (old games that only know them)
*   Sound         on / off
*   Settings at start
*  Drives & display:
*   Drive 1/2     disk name, "..." (ASL), Eject  (at start: the start
*                 disks; in a session: what is in the drives, Use swaps)
*   Second drive  on / off                      (start only)
*   Drive lights  on / off                      (= F7)
*   Monochrome    on / off (palettes: white / grey)
*   Screen mode   name + "..." (ASL)            (start only)
*  Start/Use  Save  Quit/Cancel
*
* Saved as ENV(ARC):A2.<name>, one digit each, A2.Disk1/A2.Disk2 full
* names, plus the existing A2.ScreenMode and A2.DriveLights. Shell options
* and tooltypes (-e, -c, -2, IIE, ENHANCED, TWODRIVES) still switch things
* on over the saved settings; a disk given on the command line wins over
* the saved Drive 1 disk.
***************************************************************************

	SECTION	APPLEII,CODE

*---------------------------------------------------------------- storage
* PrefGet - a0 = variable name -> d0 = its digit (0-9), or -1 if none.
PrefGet:
	movem.l	d1-d4/a0-a1,-(sp)
	move.l	a0,d1
	move.l	#PrefBuf,d2
	moveq.l	#4,d3
	move.l	#GVF_GLOBAL_ONLY,d4
	CALLDOS	GetVar
	tst.l	d0
	ble.b	.no
	moveq.l	#0,d0
	move.b	PrefBuf,d0
	sub.b	#'0',d0
	cmp.b	#9,d0
	bls.b	.x
.no	moveq.l	#-1,d0
.x	movem.l	(sp)+,d1-d4/a0-a1
	rts

* PrefPut - a0 = name, d0 = digit, d1 = 0 just ENV:, else ENV: + ENVARC:
PrefPut:
	movem.l	d0-d4/a0-a1,-(sp)
	add.b	#'0',d0
	move.b	d0,PrefBuf
	clr.b	PrefBuf+1
	move.l	#GVF_GLOBAL_ONLY,d4
	tst.l	d1
	beq.b	.e
	or.l	#GVF_SAVE_VAR,d4
.e	move.l	a0,d1
	move.l	#PrefBuf,d2
	moveq.l	#1,d3
	CALLDOS	SetVar
	movem.l	(sp)+,d0-d4/a0-a1
	rts

* StrGet - a0 = variable name, a1 = 256-byte buffer (empty if none)
StrGet:
	movem.l	d0-d4/a0-a1,-(sp)
	clr.b	(a1)
	move.l	a0,d1
	move.l	a1,d2
	move.l	#256,d3
	move.l	#GVF_GLOBAL_ONLY,d4
	CALLDOS	GetVar
	tst.l	d0
	bgt.b	.x
	move.l	4*6(sp),a1
	clr.b	(a1)
.x	movem.l	(sp)+,d0-d4/a0-a1
	rts

* StrPut - a0 = name, a1 = string, d1 = 0 just ENV:, else ENV: + ENVARC:
StrPut:
	movem.l	d0-d4/a0-a1,-(sp)
	move.l	#GVF_GLOBAL_ONLY,d4
	tst.l	d1
	beq.b	.e
	or.l	#GVF_SAVE_VAR,d4
.e	move.l	a0,d1
	move.l	a1,d2
	moveq.l	#-1,d3				;0-terminated
	CALLDOS	SetVar
	movem.l	(sp)+,d0-d4/a0-a1
	rts

* StrCpy - a0 -> a1, at most 255 characters + 0
StrCpy:
	movem.l	d0/a0-a1,-(sp)
	move.w	#255-1,d0
.c	move.b	(a0)+,(a1)+
	dbeq	d0,.c
	clr.b	(a1)
	movem.l	(sp)+,d0/a0-a1
	rts

* ApplyDisks - after the window in a session: put the chosen disks in
* (or take them out) where they differ from what is in the drives.
ApplyDisks:
	movem.l	d0-d2/a0-a2,-(sp)
	moveq.l	#0,d2				;drive
.dr	lea	PrefDisk1,a0
	lea	CurDisk1,a1
	tst.w	d2
	beq.b	.h
	tst.l	disk_Buffer2
	beq	.x
	lea	PrefDisk2,a0
	lea	CurDisk2,a1
.h	move.l	a0,a2
.cmp	move.b	(a0)+,d0			;same name: nothing to do
	cmp.b	(a1)+,d0
	bne.b	.diff
	tst.b	d0
	bne.b	.cmp
	bra.b	.nx
.diff	move.l	d2,d0
	jsr	CheckDiskAndWarn		;unsaved changes in that drive?
	tst.w	d0
	beq.b	.nx
	move.l	d2,d0
	tst.b	(a2)
	bne.b	.ld
	jsr	EjectDrive
	bra.b	.nx
.ld	move.l	a2,a0
	jsr	LoadDiskFile
.nx	addq.w	#1,d2
	cmp.w	#2,d2
	blo.b	.dr
.x	lea	CurDisk1,a0			;the window shows what is in the drives
	lea	PrefDisk1,a1
	bsr	StrCpy
	lea	CurDisk2,a0
	lea	PrefDisk2,a1
	tst.l	disk_Buffer2
	beq.b	.y
	bsr	StrCpy
.y	movem.l	(sp)+,d0-d2/a0-a2
	rts

* MachIdx - d0.l = machine: 0 ][+, 1 //e, 2 enhanced //e
MachIdx:
	moveq.l	#0,d0
	tst.b	ArgIIe
	beq.b	.x
	moveq.l	#1,d0
	tst.b	ArgEnh
	beq.b	.x
	moveq.l	#2,d0
.x	rts

* LoadPrefs - before the start window; Shell/tooltype options win.
LoadPrefs:
	movem.l	d0/a0,-(sp)
	tst.b	ArgPlus			;-p: ][+, ignore the saved machine
	bne.b	.sp
	lea	PnMachine,a0
	bsr	PrefGet
	cmp.l	#1,d0			;1 = //e, 2 = enhanced //e
	blo.b	.sp
	cmp.l	#2,d0
	bhi.b	.sp
	st	ArgIIe
	cmp.l	#2,d0
	bne.b	.sp
	st	ArgEnh
.sp	lea	PnSpeed,a0
	bsr	PrefGet
	cmp.l	#4,d0
	bhi.b	.ct
	move.b	d0,PrefSpeed
.ct	lea	PnCtrl,a0
	bsr	PrefGet
	cmp.l	#3,d0
	bhi.b	.up
	move.b	d0,PrefCtrl
.up	lea	PnUpper,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.so
	sne	PrefUpper
.so	lea	PnSound,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.tw
	sne	PrefSound
.tw	lea	PnTwo,a0
	bsr	PrefGet
	cmp.l	#1,d0
	bne.b	.st
	st	ArgTwoDrives
.st	lea	PnStart,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.li
	sne	PrefShowStart
.li	lea	PnMono,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.li2
	sne	PrefMono
.li2
	lea	PnCMouse,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k0
	sne	PrefCMouse
.k0
	lea	PnCClock,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k1
	sne	PrefCClock
.k1
	lea	PnCPrint,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k2
	sne	PrefCPrint
.k2
	lea	PnCSer,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k3
	sne	PrefCSer
.k3
	lea	PnCRam,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k4
	sne	PrefCRam
.k4
	lea	PnCRgb,a0
	bsr	PrefGet
	tst.l	d0
	bmi.b	.k5
	sne	PrefCRgb
.k5
	lea	PnCTxt,a0
	bsr	PrefGet
	cmp.l	#3,d0
	bhi.b	.k6
	move.b	d0,PrefCTxt
.k6
	jsr	LoadLedPref
	move.l	a1,-(sp)
	lea	PnDisk1,a0			;start disks (full names)
	lea	PrefDisk1,a1
	bsr	StrGet
	lea	PnDisk2,a0
	lea	PrefDisk2,a1
	bsr	StrGet
	move.l	(sp)+,a1
	movem.l	(sp)+,d0/a0
	rts

* SavePrefs - d1 = 0: ENV: only (this session), else also ENVARC:
SavePrefs:
	movem.l	d0-d1/a0,-(sp)
	bsr	MachIdx
	lea	PnMachine,a0
	bsr	PrefPut
	moveq.l	#0,d0
	move.b	PrefSpeed,d0
	lea	PnSpeed,a0
	bsr	PrefPut
	move.b	PrefCtrl,d0
	lea	PnCtrl,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefUpper
	sne	d0
	neg.b	d0
	lea	PnUpper,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefSound
	sne	d0
	neg.b	d0
	lea	PnSound,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	ArgTwoDrives
	sne	d0
	neg.b	d0
	lea	PnTwo,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefShowStart
	sne	d0
	neg.b	d0
	lea	PnStart,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefMono
	sne	d0
	neg.b	d0
	lea	PnMono,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCMouse
	sne	d0
	neg.b	d0
	lea	PnCMouse,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCClock
	sne	d0
	neg.b	d0
	lea	PnCClock,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCPrint
	sne	d0
	neg.b	d0
	lea	PnCPrint,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCSer
	sne	d0
	neg.b	d0
	lea	PnCSer,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCRam
	sne	d0
	neg.b	d0
	lea	PnCRam,a0
	bsr	PrefPut
	moveq.l	#0,d0
	tst.b	PrefCRgb
	sne	d0
	neg.b	d0
	lea	PnCRgb,a0
	bsr	PrefPut
	moveq.l	#0,d0
	move.b	PrefCTxt,d0
	lea	PnCTxt,a0
	bsr	PrefPut
	move.l	a1,-(sp)
	lea	PnDisk1,a0
	lea	PrefDisk1,a1
	bsr	StrPut
	lea	PnDisk2,a0
	lea	PrefDisk2,a1
	bsr	StrPut
	move.l	(sp)+,a1
	tst.l	d1
	beq.b	.x
	jsr	SaveLedPref			;(that one always saves to ENVARC:)
.x	movem.l	(sp)+,d0-d1/a0
	rts

*---------------------------------------------------------------- applying
* ApplyRuntime - speed, controller and sound, with the 6502 paused
* (ResumeCPU then takes the new speed). Main task.
ApplyRuntime:
	movem.l	d0-d1/a0-a1,-(sp)
	moveq.l	#0,d0
	move.b	PrefSpeed,d0
	cmp.b	CurSpeed,d0
	beq.b	.ctl
	move.b	d0,CurSpeed
	lea	SpeedVals,a0
	move.l	(a0,d0.w*4),ResumeWithNewSpeed
.ctl	moveq.l	#4-1,d1				;controller: cycle until it matches
.cl	bsr	GetCtrlIdx
	cmp.b	PrefCtrl,d0
	beq.b	.snd
	jsr	CycleCtrl
	dbf	d1,.cl
.snd	bsr	ApplySound
	jsr	MonoApply			;monochrome or colour palettes
	jsr	Sl7Apply			;RGB card text colour (IIe.s)
	movem.l	(sp)+,d0-d1/a0-a1
	rts

* GetCtrlIdx - d0 = 0 joystick, 1 mouse, 2 analog, 3 Atari paddles
GetCtrlIdx:
	move.l	HardwareWriteTbl+$70*4,d0
	cmp.l	#HW_C070_Mouse,d0
	beq.b	.m
	cmp.l	#HW_C070_Analog,d0
	beq.b	.a
	cmp.l	#HW_C070_AtariPdl,d0
	beq.b	.p
	moveq.l	#0,d0
	rts
.m	moveq.l	#1,d0
	rts
.a	moveq.l	#2,d0
	rts
.p	moveq.l	#3,d0
	rts

* ApplySound - SoundUse = channels owned and sound on; volume follows.
ApplySound:
	move.b	SoundOK,d0
	and.b	PrefSound,d0
	move.b	d0,SoundUse
	tst.b	SoundOK
	beq.b	.x
	moveq.l	#0,d0
	tst.b	SoundUse
	beq.b	.v
	moveq.l	#60,d0
.v	move.w	d0,Hardware+aud0+ac_vol.l
	move.w	d0,Hardware+aud1+ac_vol.l
.x	rts

* StartRuntime - once the 6502 runs (end of OpenAll): non-default speed or
* controller from the saved settings.
StartRuntime:
	bsr	ApplySound
	cmp.b	#1,PrefSpeed
	bne.b	.go
	tst.b	PrefCtrl
	beq.b	.x
.go	jsr	PauseCPU
	bsr	ApplyRuntime
	jsr	ResumeCPU
.x	rts

* SettingsSession - Right-Amiga+P while running.
SettingsSession:
	movem.l	d0-d1/a0-a1,-(sp)
	jsr	PauseCPU
	CALLINT	WBenchToFront
	moveq.l	#1,d0				;session mode
	bsr	SettingsWindow
	move.l	d0,-(sp)
	move.l	MyScreen,a0
	CALLINT	ScreenToFront
	move.l	(sp)+,d0
	tst.l	d0
	beq.b	.r				;Cancel: nothing changes
	bsr	ApplyRuntime
	bsr	ApplyDisks			;disks chosen in the window
.r	jsr	ResumeCPU
	movem.l	(sp)+,d0-d1/a0-a1
	rts

* CycleCtrl - next controller: joystick > mouse > analog > Atari paddles
* (was the F9 key code in Main.s; the settings window uses it too).
CycleCtrl:
	move.l	PotBits,d0			;free any previously allocated PotBits...
	CALLPOTGO FreePotBits
	clr.l	PotBits

	lea	HardwareWriteTbl,a0		;Cycle through Joy/Mouse/Analog
	move.l	$70*4(a0),a1	
	cmpa.l	#HW_C070_Joystick,a1
	beq.b	.wasJoy
	cmpa.l	#HW_C070_Mouse,a1
	beq.b	.wasMouse
	cmpa.l	#HW_C070_AtariPdl,a1
	beq	.wasAtariPdl
	bra	.wasAnalog


.wasJoy						;Was Joystick, now make it mouse!
	move.l	#HW_C070_Mouse,$70*4(a0)	;set to mouse control...
	lea	HardwareReadTbl,a0
	move.l	#HW_C070_Mouse,$70*4(a0)

	move.l	#.MouseMsg,NewStatusMsgPtr
	rts

.wasMouse
	move.l	#HW_C070_Analog,$70*4(a0)	;set to Analog control...
	lea	HardwareReadTbl,a0
	move.l	#HW_C070_Analog,$70*4(a0)
	move.l	#HWr_C061_Analog,$61*4(a0)	;and buttons...
	move.l	#HWr_C062_Analog,$62*4(a0)

	move.l	#%1111000000000001,d0		;allocate 2 prop bits & Start bit...
	CALLPOTGO AllocPotBits
	move.l	d0,PotBits

	move.l	#%0101000000000000,d0		;bits to set
	move.l	PotBits,d1			;mask
	CALLPOTGO WritePotgo			;set output lines hi to read joy 2nd btn...

	move.w	#$01fe,PotPosition

.10	cmp.w	#$01fe,PotPosition		;wait until intrpt server is running
	beq.b	.10
	move.w	#$01fe,PotPosition
.20	cmp.w	#$01fe,PotPosition
	beq.b	.20

	move.w	PotPosition,d0
	and.w	#%1111111011111110,d0		;Ensure each val is even and <= $FE

	move.b	d0,PotMinY
	addq.b	#1,d0
	move.b	d0,PotMaxY
	
	lsr.w	#8,d0
	move.b	d0,PotMinX
	addq.b	#1,d0
	move.b	d0,PotMaxX

	move.b	#0,PdlMode

	move.l	#.AnalogMsg,NewStatusMsgPtr
	rts

.wasAnalog					;set to Atari Paddles... Only change
						;from Analog Joystick is a flag setting.

	move.l	#HW_C070_AtariPdl,$70*4(a0)	;set to Atari Pdl control...
	lea	HardwareReadTbl,a0
	move.l	#HW_C070_AtariPdl,$70*4(a0)
	move.l	#HWr_C061_Analog,$61*4(a0)	;and buttons...
	move.l	#HWr_C062_Analog,$62*4(a0)

	move.l	#%1111000000000001,d0		;allocate 2 prop bits & Start bit...
	CALLPOTGO AllocPotBits
	move.l	d0,PotBits

	move.l	#%0101000000000000,d0		;bits to set
	move.l	PotBits,d1			;mask
	CALLPOTGO WritePotgo			;set output lines hi to read joy 2nd btn...


	move.w	#$01fe,PotPosition

.51	cmp.w	#$01fe,PotPosition		;wait until intrpt server is running
	beq.b	.51
	move.w	#$01fe,PotPosition
.52	cmp.w	#$01fe,PotPosition
	beq.b	.52

	move.w	PotPosition,d0
	and.w	#%1111111011111110,d0		;Ensure each val is even and <= $FE

	move.b	d0,PotMinY
	addq.b	#1,d0
	move.b	d0,PotMaxY
	
	lsr.w	#8,d0
	move.b	d0,PotMinX
	addq.b	#1,d0
	move.b	d0,PotMaxX

	move.b	#1,PdlMode

	move.l	#.AtariPdlMsg,NewStatusMsgPtr
	rts


.wasAtariPdl
	move.l	#HW_C070_Joystick,$70*4(a0)	;set to joystick control...
	lea	HardwareReadTbl,a0
	move.l	#HW_C070_Joystick,$70*4(a0)
	move.l	#HWr_C061,$61*4(a0)		;and buttons...
	move.l	#HWr_C062,$62*4(a0)

	move.l	#$c000,d0			;we want bits #14 & bit #15... (DATRY & OUTRY)
	CALLPOTGO AllocPotBits
	move.l	d0,PotBits

	move.l	#$c000,d0			;bits to set
	move.l	PotBits,d1			;mask
	CALLPOTGO WritePotgo			;set output lines hi to read joy 2nd btn...

	move.l	#.JoyMsg,NewStatusMsgPtr
	rts

.JoyMsg		dc.b	"        ---==== JOYSTICK ====---        ",0,25
.MouseMsg	dc.b	"         ---==== MOUSE ====---          ",0,25
.AnalogMsg	dc.b	"    ---==== ANALOG JOYSTICK ====---     ",0,25
.AtariPdlMsg	dc.b	"     ---==== ATARI PADDLES ====---      ",0,25
		dc.b	"1234567890123456789012345678901234567890"
	CNOP	0,4

	rts


*---------------------------------------------------------------- window
* SettingsWindow - d0 = 0 at start, 1 in a session.
* -> d0 = 1 Start/Use/Save, 0 Quit/Cancel. Copies the edits back on OK.
SG_MACHINE	EQU	1
SG_SPEED	EQU	2
SG_CTRL		EQU	3
SG_UPPER	EQU	4
SG_SOUND	EQU	5
SG_LIGHTS	EQU	6
SG_TWO		EQU	7
SG_SMTEXT	EQU	8
SG_SMBUT	EQU	9
SG_OK		EQU	10
SG_SAVE		EQU	11
SG_QUIT		EQU	12
SG_START	EQU	13
SG_TAB1		EQU	14
SG_TAB2		EQU	15
SG_D1		EQU	16		;+1 "...", +2 Eject
SG_D2		EQU	19
SG_MONO		EQU	22
SG_WP1		EQU	23		;write protect drive 1 / 2
SG_WP2		EQU	24
SG_TAB3		EQU	25
SG_CMOUSE	EQU	26		;cards page
SG_CCLOCK	EQU	27
SG_CPRINT	EQU	28
SG_CSER		EQU	29
SG_CRAM		EQU	30
SG_CRGB		EQU	31
SG_CTXT		EQU	32		;RGB card text colour (SL7 switches)

* DskName - d0 = drive: SwDn1/2 = file part of EdDisk1/2, or "Empty"
DskName:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	EdDisk1,a0
	lea	SwDn1,a1
	tst.w	d0
	beq.b	.a
	lea	EdDisk2,a0
	lea	SwDn2,a1
.a	tst.b	(a0)
	bne.b	.f
	lea	.empty,a0
	bra.b	.c
.f	move.l	a1,-(sp)
	move.l	a0,d1
	CALLDOS	FilePart
	move.l	d0,a0
	move.l	(sp)+,a1
.c	moveq.l	#47-1,d0
.l	move.b	(a0)+,(a1)+
	dbeq	d0,.l
	clr.b	(a1)
	movem.l	(sp)+,d0-d2/a0-a1
	rts
.empty	dc.b	"Empty",0
	EVEN

SettingsWindow:
	movem.l	d1-d7/a0-a6,-(sp)
	move.b	d0,SwSession
	move.l	#1,SwResult		;(no window: start anyway)
	clr.l	SwGlist
	clr.l	SwPg1
	clr.l	SwPg2
	clr.l	SwPg3
	clr.l	SwWin
	clr.l	SwVI
	tst.l	_GadToolsBase
	beq	.ret1				;no gadtools: just start

	move.l	d0,-(sp)			;edit copies
	bsr	MachIdx
	move.b	d0,EdIIe
	move.l	(sp)+,d0
	move.b	PrefSpeed,EdSpeed
	tst.b	SwSession
	beq.b	.c0
	move.b	CurSpeed,EdSpeed
	bsr	GetCtrlIdx
	move.b	d0,PrefCtrl
.c0	move.b	PrefCtrl,EdCtrl
	move.b	PrefUpper,EdUpper
	move.b	PrefSound,EdSound
	tst.b	LedsOff
	seq	EdLights
	move.b	PrefMono,EdMono
	move.b	PrefCMouse,EdCMouse
	move.b	PrefCClock,EdCClock
	move.b	PrefCPrint,EdCPrint
	move.b	PrefCSer,EdCSer
	move.b	PrefCRam,EdCRam
	move.b	PrefCRgb,EdCRgb
	move.b	PrefCTxt,EdCTxt
	move.b	disk_WProt,EdWp1
	move.b	disk_WProt+1,EdWp2
	move.b	ArgTwoDrives,EdTwo
	move.b	PrefShowStart,EdShow
	bsr	SmName
	lea	PrefDisk1,a0			;drives: the saved start disks, or
	lea	PrefDisk2,a2			;  in a session what is in them
	tst.b	SwSession
	beq.b	.c1
	lea	CurDisk1,a0
	tst.l	disk_Buffer2
	beq.b	.c1
	lea	CurDisk2,a2
.c1	lea	EdDisk1,a1
	bsr	StrCpy
	move.l	a2,a0
	lea	EdDisk2,a1
	bsr	StrCpy
	moveq.l	#0,d0
	bsr	DskName
	moveq.l	#1,d0
	bsr	DskName

	sub.l	a0,a0
	CALLINT	LockPubScreen
	move.l	d0,SwScr
	beq	.ret1
	move.l	d0,a0
	sub.l	a1,a1
	move.l	_GadToolsBase,a6
	jsr	_LVOGetVisualInfoA(a6)
	move.l	d0,SwVI
	beq	.unlock

	* ---- layout from the screen font
	move.l	SwScr,a2
	move.l	sc_Font(a2),SwFont
	move.l	SwFont,a0
	move.w	ta_YSize(a0),d0
	move.w	d0,SwFh
	addq.w	#6,d0
	move.w	d0,SwRowH			;gadget height
	addq.w	#4,d0
	move.w	d0,SwStep			;row distance
	moveq.l	#0,d0
	move.b	sc_WBorLeft(a2),d0
	add.w	#10,d0
	move.w	d0,SwX
	moveq.l	#0,d0
	move.b	sc_WBorTop(a2),d0
	add.w	SwFh,d0
	add.w	#1+6,d0
	move.w	d0,SwY

	lea	.labels,a3			;widest label
	moveq.l	#0,d7
	bsr	.maxw
	add.w	SwX,d7
	add.w	#8,d7
	move.w	d7,SwGx				;gadget column
	lea	SwCyWords,a3			;widest cycle entry
	moveq.l	#0,d7
	bsr	.maxw
	add.w	#40,d7
	cmp.w	#210,d7				;(room for disk names)
	bhs.b	.gw
	move.w	#210,d7
.gw	move.w	d7,SwGw

	* ---- gadgets: tabs + buttons in SwGlist, one list per page
	move.w	SwY,d6
	add.w	SwStep,d6
	addq.w	#4,d6
	move.w	d6,SwPgTop			;first row of a page
	moveq.l	#0,d7				;lowest page bottom

	lea	SwNg,a5
	move.l	SwFont,gng_TextAttr(a5)
	move.l	SwVI,gng_VisualInfo(a5)
	clr.l	gng_UserData(a5)

	lea	SwPg1,a0			;---- page 1: the Apple
	bsr	.ctx
	beq	.free
	move.w	SwPgTop,d6
	lea	.tMach,a0			;Machine
	moveq.l	#SG_MACHINE,d0
	moveq.l	#0,d1
	move.b	EdIIe,d1
	lea	CyMachine,a1
	bsr	.cycle
	tst.b	SwSession			;(start only)
	beq.b	.m1
	move.l	d0,a0
	bsr	.disable
.m1	lea	.tSpeed,a0
	moveq.l	#SG_SPEED,d0
	moveq.l	#0,d1
	move.b	EdSpeed,d1
	lea	CySpeed,a1
	bsr	.cycle
	lea	.tCtrl,a0
	moveq.l	#SG_CTRL,d0
	moveq.l	#0,d1
	move.b	EdCtrl,d1
	lea	CyCtrl,a1
	bsr	.cycle
	lea	.tUpper,a0
	moveq.l	#SG_UPPER,d0
	move.b	EdUpper,d1
	bsr	.check
	lea	.tSound,a0
	moveq.l	#SG_SOUND,d0
	move.b	EdSound,d1
	bsr	.check
	lea	.tStart,a0			;Settings at start
	moveq.l	#SG_START,d0
	move.b	EdShow,d1
	bsr	.check
	tst.l	a4
	beq	.free
	cmp.w	d6,d7
	bhs.b	.p1
	move.w	d6,d7
.p1
	lea	SwPg2,a0			;---- page 2: drives and display
	bsr	.ctx
	beq	.free
	move.w	SwPgTop,d6
	lea	.tDrv1,a0			;Drive 1 / Drive 2: name, "...", Eject
	moveq.l	#SG_D1,d0
	lea	SwDn1,a1
	lea	SwDrvG,a3
	bsr	.drive
	lea	.tDrv2,a0
	moveq.l	#SG_D2,d0
	lea	SwDn2,a1
	lea	SwDrvG+12,a3
	bsr	.drive
	bsr	.d2on				;Drive 2 only with a second drive
	tst.b	d0
	bne.b	.d2
	lea	SwDrvG+16,a3			;its buttons (a text box cannot be
	moveq.l	#2-1,d1				;  switched back on)
.d2x	move.l	(a3)+,a0
	bsr	.disable
	dbf	d1,.d2x
.d2	lea	.tTwo,a0
	moveq.l	#SG_TWO,d0
	move.b	EdTwo,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.t1
	move.l	d0,a0
	bsr	.disable
.t1	lea	.tWp1,a0			;write protection of the disks in
	moveq.l	#SG_WP1,d0			;  the drives (this session)
	move.b	EdWp1,d1
	bsr	.check
	lea	.tWp2,a0
	moveq.l	#SG_WP2,d0
	move.b	EdWp2,d1
	bsr	.check
	lea	.tLights,a0
	moveq.l	#SG_LIGHTS,d0
	move.b	EdLights,d1
	bsr	.check
	lea	.tMono,a0
	moveq.l	#SG_MONO,d0
	move.b	EdMono,d1
	bsr	.check
	move.w	SwGx,gng_LeftEdge(a5)		;Screen mode: name + "..."
	move.w	d6,gng_TopEdge(a5)
	move.w	SwGw,d0
	sub.w	#32,d0
	move.w	d0,gng_Width(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	#.tMode,gng_GadgetText(a5)
	move.w	#SG_SMTEXT,gng_GadgetID(a5)
	move.l	#PLACETEXT_LEFT,gng_Flags(a5)
	move.l	#SmNameBuf,.tgText+4
	moveq.l	#TEXT_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	lea	.tgText,a2
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,SwSmText
	move.l	d0,a4
	move.w	SwGx,d0
	add.w	SwGw,d0
	sub.w	#28,d0
	move.w	d0,gng_LeftEdge(a5)
	move.w	#28,gng_Width(a5)
	move.l	#.tDots,gng_GadgetText(a5)
	move.w	#SG_SMBUT,gng_GadgetID(a5)
	move.l	#PLACETEXT_IN,gng_Flags(a5)
	moveq.l	#BUTTON_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	sub.l	a2,a2
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,a4
	tst.b	SwSession
	beq.b	.s1
	move.l	d0,a0
	bsr	.disable
.s1	add.w	SwStep,d6
	tst.l	a4
	beq	.free
	cmp.w	d6,d7
	bhs.b	.p2
	move.w	d6,d7
.p2
	lea	SwPg3,a0			;---- page 3: cards (set at the start)
	bsr	.ctx
	beq	.free
	move.w	SwPgTop,d6
	lea	.tCMouse,a0
	moveq.l	#SG_CMOUSE,d0
	move.b	EdCMouse,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.cd0
	move.l	d0,a0
	bsr	.disable
.cd0
	lea	.tCClock,a0
	moveq.l	#SG_CCLOCK,d0
	move.b	EdCClock,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.cd1
	move.l	d0,a0
	bsr	.disable
.cd1
	lea	.tCPrint,a0
	moveq.l	#SG_CPRINT,d0
	move.b	EdCPrint,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.cd2
	move.l	d0,a0
	bsr	.disable
.cd2
	lea	.tCSer,a0
	moveq.l	#SG_CSER,d0
	move.b	EdCSer,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.cd3
	move.l	d0,a0
	bsr	.disable
.cd3
	lea	.tCRam,a0
	moveq.l	#SG_CRAM,d0
	move.b	EdCRam,d1
	bsr	.check
	tst.b	SwSession
	beq.b	.cd4
	move.l	d0,a0
	bsr	.disable
.cd4
	lea	.tCRgb,a0			;(no slot: can change any time)
	moveq.l	#SG_CRGB,d0
	move.b	EdCRgb,d1
	bsr	.check
	lea	.tCTxt,a0			;(SL7 switches: any time too)
	moveq.l	#SG_CTXT,d0
	moveq.l	#0,d1
	move.b	EdCTxt,d1
	lea	CyTxt,a1
	bsr	.cycle
	tst.l	a4
	beq	.free
	cmp.w	d6,d7
	bhs.b	.p3
	move.w	d6,d7
.p3	move.w	d7,SwPgBot

	lea	SwGlist,a0			;---- tabs and buttons
	bsr	.ctx
	beq	.free
	move.w	SwGx,d5				;three tabs across the window
	add.w	SwGw,d5
	sub.w	SwX,d5
	subq.w	#8,d5
	ext.l	d5
	divu.w	#3,d5
	move.w	d5,gng_Width(a5)
	move.w	SwY,gng_TopEdge(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	#PLACETEXT_IN,gng_Flags(a5)
	move.w	SwX,gng_LeftEdge(a5)
	move.l	#.tTab1,gng_GadgetText(a5)
	move.w	#SG_TAB1,gng_GadgetID(a5)
	bsr	.button
	move.l	a4,SwTab1
	move.w	SwX,d0
	add.w	d5,d0
	addq.w	#4,d0
	move.w	d0,gng_LeftEdge(a5)
	move.l	#.tTab2,gng_GadgetText(a5)
	move.w	#SG_TAB2,gng_GadgetID(a5)
	bsr	.button
	move.l	a4,SwTab2
	move.w	SwX,d0
	add.w	d5,d0
	add.w	d5,d0
	addq.w	#8,d0
	move.w	d0,gng_LeftEdge(a5)
	move.l	#.tTab3,gng_GadgetText(a5)
	move.w	#SG_TAB3,gng_GadgetID(a5)
	bsr	.button
	move.l	a4,SwTab3
	tst.l	a4
	beq	.free
	moveq.l	#0,d0				;the open page's tab looks pressed
	move.b	SwPage,d0
	lea	SwTab1,a0
	move.l	(a0,d0.w*4),a0
.tb	or.w	#GFLG_SELECTED,gg_Flags(a0)

	move.w	SwPgBot,d6			;buttons
	add.w	#4,d6
	move.w	SwGx,d5
	add.w	SwGw,d5				;inner right edge
	sub.w	SwX,d5				;width of the button row
	sub.w	#16,d5
	ext.l	d5
	divu.w	#3,d5				;each button
	move.w	d5,gng_Width(a5)
	move.w	d6,gng_TopEdge(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	#PLACETEXT_IN,gng_Flags(a5)
	move.w	SwX,gng_LeftEdge(a5)
	lea	.tOkS,a0
	tst.b	SwSession
	beq.b	.b1
	lea	.tOkU,a0
.b1	move.l	a0,gng_GadgetText(a5)
	move.w	#SG_OK,gng_GadgetID(a5)
	bsr	.button
	move.w	SwX,d0
	add.w	d5,d0
	addq.w	#8,d0
	move.w	d0,gng_LeftEdge(a5)
	move.l	#.tSave,gng_GadgetText(a5)
	move.w	#SG_SAVE,gng_GadgetID(a5)
	bsr	.button
	move.w	SwX,d0
	add.w	d5,d0
	add.w	d5,d0
	add.w	#16,d0
	move.w	d0,gng_LeftEdge(a5)
	lea	.tQuit,a0
	tst.b	SwSession
	beq.b	.b3
	lea	.tCancel,a0
.b3	move.l	a0,gng_GadgetText(a5)
	move.w	#SG_QUIT,gng_GadgetID(a5)
	bsr	.button
	tst.l	a4
	beq	.free				;a gadget failed

	* ---- window
	add.w	SwRowH,d6
	addq.w	#8,d6
	move.l	SwScr,a2
	moveq.l	#0,d0
	move.b	sc_WBorBottom(a2),d0
	add.w	d0,d6
	move.w	d6,d1				;height
	move.w	SwGx,d0
	add.w	SwGw,d0
	moveq.l	#0,d2
	move.b	sc_WBorRight(a2),d2
	add.w	d2,d0
	add.w	#10,d0				;width
	lea	.wt,a1
	move.l	d0,.wW+4-.wt(a1)
	move.l	d1,.wH+4-.wt(a1)
	move.w	sc_Width(a2),d2
	sub.w	d0,d2
	asr.w	#1,d2
	ext.l	d2
	move.l	d2,.wL+4-.wt(a1)
	move.w	sc_Height(a2),d2
	sub.w	d1,d2
	asr.w	#1,d2
	ext.l	d2
	move.l	d2,.wT+4-.wt(a1)
	move.l	SwScr,.wS+4-.wt(a1)
	move.l	SwGlist,.wG+4-.wt(a1)
	sub.l	a0,a0
	CALLINT	OpenWindowTagList
	move.l	d0,SwWin
	beq	.free
	bsr	.pgadd				;the open page's gadgets
	move.l	SwWin,a0
	sub.l	a1,a1
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_RefreshWindow(a6)

	* ---- events
.wait	move.l	SwWin,a0
	move.l	wd_UserPort(a0),a0
	CALLEXEC WaitPort
.msg	move.l	SwWin,a0
	move.l	wd_UserPort(a0),a0
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_GetIMsg(a6)
	tst.l	d0
	beq.b	.wait
	move.l	d0,a1
	move.l	im_Class(a1),d2
	move.w	im_Code(a1),d3
	move.l	im_IAddress(a1),a3
	jsr	_LVOGT_ReplyIMsg(a6)
	cmp.l	#IDCMP_CLOSEWINDOW,d2
	beq	.cancel
	cmp.l	#IDCMP_REFRESHWINDOW,d2
	bne.b	.gu
	move.l	SwWin,a0
	jsr	_LVOGT_BeginRefresh(a6)
	move.l	SwWin,a0
	moveq.l	#1,d0
	jsr	_LVOGT_EndRefresh(a6)
	bra.b	.msg
.gu	cmp.l	#IDCMP_GADGETUP,d2
	bne.b	.msg
	move.w	gg_GadgetID(a3),d0
	move.w	gg_Flags(a3),d1
	and.w	#GFLG_SELECTED,d1
	sne	d1				;checkbox state
	cmp.w	#SG_MACHINE,d0
	bne.b	.g2
	move.b	d3,EdIIe
.g2	cmp.w	#SG_SPEED,d0
	bne.b	.g3
	move.b	d3,EdSpeed
.g3	cmp.w	#SG_CTRL,d0
	bne.b	.g4
	move.b	d3,EdCtrl
.g4	cmp.w	#SG_UPPER,d0
	bne.b	.g5
	move.b	d1,EdUpper
.g5	cmp.w	#SG_SOUND,d0
	bne.b	.g6
	move.b	d1,EdSound
.g6	cmp.w	#SG_LIGHTS,d0
	bne.b	.g7
	move.b	d1,EdLights
.g7	cmp.w	#SG_TWO,d0
	bne.b	.g8
	move.b	d1,EdTwo
	bsr	.d2set				;Drive 2 row follows it
.g8	cmp.w	#SG_MONO,d0
	bne.b	.g8b
	move.b	d1,EdMono
.g8b	cmp.w	#SG_WP1,d0
	bne.b	.g8c
	move.b	d1,EdWp1
.g8c	cmp.w	#SG_WP2,d0
	bne.b	.g8d
	move.b	d1,EdWp2
.g8d
	cmp.w	#SG_CMOUSE,d0
	bne.b	.h0
	move.b	d1,EdCMouse
.h0
	cmp.w	#SG_CCLOCK,d0
	bne.b	.h1
	move.b	d1,EdCClock
.h1
	cmp.w	#SG_CPRINT,d0
	bne.b	.h2
	move.b	d1,EdCPrint
.h2
	cmp.w	#SG_CSER,d0
	bne.b	.h3
	move.b	d1,EdCSer
.h3
	cmp.w	#SG_CRAM,d0
	bne.b	.h4
	move.b	d1,EdCRam
.h4
	cmp.w	#SG_CRGB,d0
	bne.b	.h5
	move.b	d1,EdCRgb
.h5
	cmp.w	#SG_CTXT,d0
	bne.b	.h6
	move.b	d3,EdCTxt
.h6
	cmp.w	#SG_START,d0
	bne.b	.g9
	move.b	d1,EdShow
.g9	cmp.w	#SG_SMBUT,d0
	bne.b	.g10
	jsr	AskScreenMode			;ASL screen mode requester
	bsr	SmName
	move.l	SwSmText,a0
	move.l	SwWin,a1
	sub.l	a2,a2
	lea	.tgText,a3
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_SetGadgetAttrsA(a6)
	bra	.msg
.g10	cmp.w	#SG_TAB1,d0			;tabs
	bne.b	.g11
	moveq.l	#0,d0
	bsr	.page
	bra	.msg
.g11	cmp.w	#SG_TAB2,d0
	bne.b	.g11b
	moveq.l	#1,d0
	bsr	.page
	bra	.msg
.g11b	cmp.w	#SG_TAB3,d0
	bne.b	.g12
	moveq.l	#2,d0
	bsr	.page
	bra	.msg
.g12	cmp.w	#SG_D1+1,d0			;drive "..." / Eject
	bne.b	.g13
	moveq.l	#0,d0
	bsr	.askdisk
	bra	.msg
.g13	cmp.w	#SG_D1+2,d0
	bne.b	.g14
	moveq.l	#0,d0
	bsr	.eject
	bra	.msg
.g14	cmp.w	#SG_D2+1,d0
	bne.b	.g15
	moveq.l	#1,d0
	bsr	.askdisk
	bra	.msg
.g15	cmp.w	#SG_D2+2,d0
	bne.b	.g16
	moveq.l	#1,d0
	bsr	.eject
	bra	.msg
.g16	cmp.w	#SG_OK,d0
	beq.b	.ok
	cmp.w	#SG_SAVE,d0
	beq.b	.save
	cmp.w	#SG_QUIT,d0
	beq.b	.cancel
	bra	.msg

.save	bsr	.commit
	moveq.l	#1,d1
	jsr	SavePrefs
	bra.b	.ok1
.ok	bsr	.commit
	moveq.l	#0,d1
	jsr	SavePrefs			;ENV: for this session
.ok1	move.l	#1,SwResult
	bra.b	.close
.cancel	clr.l	SwResult
.close	bsr	.pglist				;page list off the window first:
	move.l	SwWin,a0			;  AddGList chained it to SwGlist
	moveq.l	#-1,d0
	CALLINT	RemoveGList
	move.l	SwWin,a0
	CALLINT	CloseWindow
	clr.l	SwWin
.free	move.l	SwGlist,a0			;(page lists are off the window now)
	move.l	_GadToolsBase,a6
	jsr	_LVOFreeGadgets(a6)
	move.l	SwPg1,a0
	jsr	_LVOFreeGadgets(a6)
	move.l	SwPg2,a0
	jsr	_LVOFreeGadgets(a6)
	move.l	SwPg3,a0
	jsr	_LVOFreeGadgets(a6)
	move.l	SwVI,a0
	jsr	_LVOFreeVisualInfo(a6)
.unlock	sub.l	a0,a0
	move.l	SwScr,a1
	CALLINT	UnlockPubScreen
	move.l	SwResult,d0
	tst.l	SwWin				;(window failed: start anyway)
	movem.l	(sp)+,d1-d7/a0-a6
	rts
.ret1	moveq.l	#1,d0
	movem.l	(sp)+,d1-d7/a0-a6
	rts

* .commit - edits -> live settings
.commit	tst.b	EdIIe			;machine 0/1/2
	sne	ArgIIe
	cmp.b	#2,EdIIe
	seq	ArgEnh
	move.b	EdSpeed,PrefSpeed
	move.b	EdCtrl,PrefCtrl
	move.b	EdUpper,PrefUpper
	move.b	EdSound,PrefSound
	move.b	EdTwo,ArgTwoDrives
	move.b	EdShow,PrefShowStart
	move.b	EdMono,PrefMono			;(ApplyRuntime / start apply it)
	move.b	EdCMouse,PrefCMouse
	move.b	EdCClock,PrefCClock
	move.b	EdCPrint,PrefCPrint
	move.b	EdCSer,PrefCSer
	move.b	EdCRam,PrefCRam
	move.b	EdCRgb,PrefCRgb
	move.b	EdCTxt,PrefCTxt
	move.b	EdWp1,disk_WProt
	move.b	EdWp2,disk_WProt+1
	lea	EdDisk1,a0			;drives
	lea	PrefDisk1,a1
	bsr	StrCpy
	lea	EdDisk2,a0
	lea	PrefDisk2,a1
	bsr	StrCpy
	move.b	EdLights,d0
	not.b	d0
	cmp.b	LedsOff,d0
	beq.b	.cx
	move.b	d0,LedsOff
	tst.l	MyScreen
	beq.b	.cx
	jsr	DrawLeds
.cx	rts

* .maxw - a3 -> NULL-terminated list of string pointers; d7 = max(d7, width)
.maxw	move.l	SwScr,a1
	lea	sc_RastPort(a1),a1
.mw	move.l	(a3)+,d0
	beq.b	.mx
	move.l	d0,a0
	moveq.l	#-1,d0
.len	addq.l	#1,d0
	tst.b	(a0,d0.l)
	bne.b	.len
	movem.l	a1/a3,-(sp)
	CALLGRAF TextLength
	movem.l	(sp)+,a1/a3
	cmp.w	d0,d7
	bhs.b	.mw
	move.w	d0,d7
	bra.b	.mw
.mx	rts

* .cycle - a0 label, d0 id, d1 active, a1 labels; row d6. -> d0 gadget
.cycle	move.w	SwGx,gng_LeftEdge(a5)
	move.w	d6,gng_TopEdge(a5)
	move.w	SwGw,gng_Width(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	a0,gng_GadgetText(a5)
	move.w	d0,gng_GadgetID(a5)
	move.l	#PLACETEXT_LEFT,gng_Flags(a5)
	move.l	a1,.tgCy+4
	move.l	d1,.tgCy+12
	moveq.l	#CYCLE_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	lea	.tgCy,a2
	move.l	_GadToolsBase,a6
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,a4
	add.w	SwStep,d6
	rts

* .check - a0 label, d0 id, d1 checked; row d6. -> d0 gadget
.check	move.w	SwGx,gng_LeftEdge(a5)
	move.w	d6,gng_TopEdge(a5)
	move.w	#26,gng_Width(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	a0,gng_GadgetText(a5)
	move.w	d0,gng_GadgetID(a5)
	move.l	#PLACETEXT_LEFT,gng_Flags(a5)
	and.l	#1,d1
	move.l	d1,.tgCb+4
	moveq.l	#CHECKBOX_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	lea	.tgCb,a2
	move.l	_GadToolsBase,a6
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,a4
	add.w	SwStep,d6
	rts

* .button - gng_ already set except kind. -> a4
.button	moveq.l	#BUTTON_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	sub.l	a2,a2
	move.l	_GadToolsBase,a6
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,a4
	rts

* .disable - a0 = gadget (before the window opens)
.disable
	cmp.l	#0,a0
	beq.b	.dx
	or.w	#GFLG_DISABLED,gg_Flags(a0)
.dx	rts

* .ctx - a0 = list head: new gadget context -> a4 (Z set if it failed)
.ctx	move.l	_GadToolsBase,a6
	jsr	_LVOCreateContext(a6)
	move.l	d0,a4
	tst.l	d0
	rts

* .drive - a0 label, d0 first id (+1 "...", +2 Eject), a1 name text,
* a3 -> 3 longs for the gadgets; row d6.
.drive	move.w	SwGx,gng_LeftEdge(a5)
	move.w	d6,gng_TopEdge(a5)
	move.w	SwGw,d1
	sub.w	#28+52+8,d1
	move.w	d1,gng_Width(a5)
	move.w	SwRowH,gng_Height(a5)
	move.l	a0,gng_GadgetText(a5)
	move.w	d0,gng_GadgetID(a5)
	move.l	#PLACETEXT_LEFT,gng_Flags(a5)
	move.l	a1,.tgText+4
	move.w	d0,-(sp)
	moveq.l	#TEXT_KIND,d0
	move.l	a4,a0
	move.l	a5,a1
	lea	.tgText,a2
	move.l	_GadToolsBase,a6
	jsr	_LVOCreateGadgetA(a6)
	move.l	d0,a4
	move.l	d0,(a3)+
	move.w	(sp)+,d0
	move.w	SwGx,d1				;"..."
	add.w	SwGw,d1
	sub.w	#28+52+4,d1
	move.w	d1,gng_LeftEdge(a5)
	move.w	#28,gng_Width(a5)
	move.l	#.tDots,gng_GadgetText(a5)
	addq.w	#1,d0
	move.w	d0,gng_GadgetID(a5)
	move.l	#PLACETEXT_IN,gng_Flags(a5)
	move.w	d0,-(sp)
	bsr	.button
	move.l	a4,(a3)+
	move.w	(sp)+,d0
	move.w	SwGx,d1				;Eject
	add.w	SwGw,d1
	sub.w	#52,d1
	move.w	d1,gng_LeftEdge(a5)
	move.w	#52,gng_Width(a5)
	move.l	#.tEject,gng_GadgetText(a5)
	addq.w	#1,d0
	move.w	d0,gng_GadgetID(a5)
	bsr	.button
	move.l	a4,(a3)+
	add.w	SwStep,d6
	rts

* .d2on - d0.b <> 0: the Drive 2 row can be used (second drive on)
.d2on	tst.b	SwSession
	beq.b	.don
	tst.l	disk_Buffer2
	sne	d0
	rts
.don	move.b	EdTwo,d0
	rts

* .d2set - enable / disable the Drive 2 row (window open)
.d2set	movem.l	d0-d2/a0-a3/a6,-(sp)
	bsr	.d2on
	tst.b	d0
	seq	d0
	and.l	#1,d0
	move.l	d0,.tgDis+4
	moveq.l	#0,d2
.ds	lea	SwDrvG+16,a0			;"..." and Eject
	move.l	(a0,d2.w*4),a0
	move.l	SwWin,a1
	sub.l	a2,a2
	lea	.tgDis,a3
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_SetGadgetAttrsA(a6)
	addq.w	#1,d2
	cmp.w	#2,d2
	blo.b	.ds
	movem.l	(sp)+,d0-d2/a0-a3/a6
	rts

* .pgadd - put the open page's gadgets into the window and draw them
* .pglist - a1 = the open page's gadget list
.pglist	move.l	d0,-(sp)
	moveq.l	#0,d0
	move.b	SwPage,d0
	lea	SwPg1,a1
	move.l	(a1,d0.w*4),a1
	move.l	(sp)+,d0
	rts

.pgadd	bsr.b	.pglist
.pa	move.l	a1,-(sp)
	move.l	SwWin,a0
	moveq.l	#-1,d0
	moveq.l	#-1,d1
	sub.l	a2,a2
	CALLINT	AddGList
	move.l	(sp)+,a0
	move.l	SwWin,a1
	sub.l	a2,a2
	moveq.l	#-1,d0
	CALLINT	RefreshGList
	rts

* .page - d0 = page 0/1: swap the page gadgets, the tab looks pressed
.page	movem.l	d0-d3/a0-a2/a6,-(sp)
	cmp.b	SwPage,d0
	beq	.pgt				;same page: only the tab look
	move.l	d0,-(sp)
	bsr	.pglist
.pr	move.l	SwWin,a0
	moveq.l	#-1,d0
	CALLINT	RemoveGList
	move.l	SwWin,a0			;clear the page area
	moveq.l	#0,d0
	move.b	wd_BorderLeft(a0),d0
	moveq.l	#0,d1
	move.w	SwPgTop,d1
	subq.w	#2,d1
	moveq.l	#0,d2
	move.w	wd_Width(a0),d2
	moveq.l	#0,d3
	move.b	wd_BorderRight(a0),d3
	sub.w	d3,d2
	subq.w	#1,d2
	moveq.l	#0,d3
	move.w	SwPgBot,d3
	move.l	wd_RPort(a0),a1
	CALLGRAF EraseRect
	move.l	(sp)+,d0
	move.b	d0,SwPage
	bsr	.pgadd
	move.l	SwWin,a0
	sub.l	a1,a1
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_RefreshWindow(a6)
.pgt	move.l	SwTab1,a0
	and.w	#~GFLG_SELECTED,gg_Flags(a0)
	move.l	SwTab2,a0
	and.w	#~GFLG_SELECTED,gg_Flags(a0)
	move.l	SwTab3,a0
	and.w	#~GFLG_SELECTED,gg_Flags(a0)
	moveq.l	#0,d0
	move.b	SwPage,d0
	lea	SwTab1,a0
	move.l	(a0,d0.w*4),a0
.t0	or.w	#GFLG_SELECTED,gg_Flags(a0)
	move.l	SwTab1,a0
	move.l	SwWin,a1
	sub.l	a2,a2
	moveq.l	#3,d0
	CALLINT	RefreshGList
	movem.l	(sp)+,d0-d3/a0-a2/a6
	rts

* .askdisk - d0 = drive: ASL file requester for its disk image
.askdisk
	movem.l	d0-d5/a0-a3/a6,-(sp)
	move.l	d0,d4
	lea	.tAsk1,a0
	lea	EdDisk1,a3
	tst.w	d4
	beq.b	.ak
	lea	.tAsk2,a0
	lea	EdDisk2,a3
.ak	move.l	a0,.atT+4
	move.l	SwWin,.atW+4
	move.l	FileReq,a0
	lea	.atW,a1
	CALLASL	AslRequest
	tst.l	d0
	beq.b	.akx
	move.l	FileReq,a0			;drawer (as a full path) + file
	move.l	fr_Drawer(a0),a0
	move.l	a3,a1
	bsr	StrCpy
	move.l	a3,d1
	moveq.l	#ACCESS_READ,d2
	CALLDOS	Lock
	move.l	d0,d5
	beq.b	.rel				;(keep the name as given)
	move.l	d5,d1
	move.l	a3,d2
	move.l	#256,d3
	CALLDOS	NameFromLock
	move.l	d5,d1
	CALLDOS	UnLock
.rel	move.l	a3,d1
	move.l	FileReq,a0
	move.l	fr_File(a0),d2
	move.l	#256,d3
	CALLDOS	AddPart
	move.l	d4,d0
	bsr	DskName
	bsr	.dtext
.akx	movem.l	(sp)+,d0-d5/a0-a3/a6
	rts

* .eject - d0 = drive: no disk
.eject	move.l	a0,-(sp)
	lea	EdDisk1,a0
	tst.w	d0
	beq.b	.ej
	lea	EdDisk2,a0
.ej	clr.b	(a0)
	move.l	(sp)+,a0
	bsr	DskName
	bra	.dtext

* .dtext - d0 = drive: show its name in the window
.dtext	movem.l	d0-d1/a0-a3/a6,-(sp)
	lea	SwDrvG,a0
	lea	SwDn1,a1
	tst.w	d0
	beq.b	.dt
	lea	SwDrvG+12,a0
	lea	SwDn2,a1
.dt	move.l	(a0),a0
	move.l	a1,.tgTx+4
	move.l	SwWin,a1
	sub.l	a2,a2
	lea	.tgTx,a3
	move.l	_GadToolsBase,a6
	jsr	_LVOGT_SetGadgetAttrsA(a6)
	movem.l	(sp)+,d0-d1/a0-a3/a6
	rts

.tgTx	dc.l	GTTX_Text,0,TAG_DONE
.tgDis	dc.l	GA_Disabled,0,TAG_DONE
.atW	dc.l	ASLFR_Window,0
.atT	dc.l	ASLFR_TitleText,0
	dc.l	ASLFR_DoSaveMode,0,ASLFR_SleepWindow,1,TAG_DONE
.tAsk1	dc.b	"Disk for drive 1",0
.tAsk2	dc.b	"Disk for drive 2",0
.tEject	dc.b	"Eject",0
.tTab1	dc.b	"Apple",0
.tTab2	dc.b	"Drives, screen",0
.tTab3	dc.b	"Cards",0
.tCMouse	dc.b	"Mouse card, slot 4 (//e)",0
.tCClock	dc.b	"Clock card, slot 5",0
.tCPrint	dc.b	"Printer card, slot 1",0
.tCSer	dc.b	"Serial card, slot 2",0
.tCRam	dc.b	"1 MB memory (//e)",0
.tCRgb	dc.b	"RGB card modes (//e)",0
.tCTxt	dc.b	"RGB card text",0
.tDrv1	dc.b	"Drive 1",0
.tDrv2	dc.b	"Drive 2",0
	EVEN

.tgCy	dc.l	GTCY_Labels,0,GTCY_Active,0,TAG_DONE
.tgCb	dc.l	GTCB_Checked,0,TAG_DONE
.tgText	dc.l	GTTX_Text,0,GTTX_Border,1,TAG_DONE
.wt	dc.l	WA_Title,.title
.wL	dc.l	WA_Left,0
.wT	dc.l	WA_Top,0
.wW	dc.l	WA_Width,0
.wH	dc.l	WA_Height,0
.wS	dc.l	WA_PubScreen,0
.wG	dc.l	WA_Gadgets,0
	dc.l	WA_DragBar,1,WA_DepthGadget,1,WA_CloseGadget,1
	dc.l	WA_Activate,1,WA_SimpleRefresh,1
	dc.l	WA_IDCMP,IDCMP_GADGETUP!IDCMP_CLOSEWINDOW!IDCMP_REFRESHWINDOW
	dc.l	TAG_DONE
.title	dc.b	"A2 Settings",0
.tMach	dc.b	"Machine",0
.tSpeed	dc.b	"Speed",0
.tCtrl	dc.b	"Controller",0
.tUpper	dc.b	"Upper-case keys",0
.tSound	dc.b	"Sound",0
.tLights dc.b	"Drive lights",0
.tMono	dc.b	"Monochrome",0
.tTwo	dc.b	"Second drive",0
.tWp1	dc.b	"Write protect disk 1",0
.tWp2	dc.b	"Write protect disk 2",0
.tMode	dc.b	"Screen mode",0
.tStart	dc.b	"Settings at start",0
	EVEN
.labels	dc.l	.tMach,.tSpeed,.tCtrl,.tUpper,.tSound,.tLights,.tMono,.tTwo,.tMode,.tStart
	dc.l	.tDrv1,.tDrv2,.tWp1,.tWp2,.tCMouse,.tCClock,.tCPrint,.tCSer,.tCRam,.tCRgb,.tCTxt,0
.tDots	dc.b	"...",0
.tOkS	dc.b	"Start",0
.tOkU	dc.b	"Use",0
.tSave	dc.b	"Save",0
.tQuit	dc.b	"Quit",0
.tCancel dc.b	"Cancel",0
	EVEN


* SmName - SmNameBuf = name of ScreenModeID ("Default" if none)
SmName:
	movem.l	d0-d2/a0-a1,-(sp)
	lea	.def,a0
	move.l	ScreenModeID,d2
	cmp.l	#INVALID_ID,d2
	beq.b	.cp
	sub.l	a0,a0				;no handle: look up by mode ID
	lea	SmNameInfo,a1
	move.l	#nif_SIZEOF,d0
	move.l	#DTAG_NAME,d1
	CALLGRAF GetDisplayInfoData
	lea	.def,a0
	tst.l	d0
	beq.b	.cp
	lea	SmNameInfo+nif_Name,a0
.cp	lea	SmNameBuf,a1
	moveq.l	#31,d0
.c	move.b	(a0)+,(a1)+
	dbeq	d0,.c
	clr.b	(a1)
	movem.l	(sp)+,d0-d2/a0-a1
	rts
.def	dc.b	"Default",0
	EVEN

*---------------------------------------------------------------- data
SpeedVals	dc.l	50,100,150,200,-1
CyMachine	dc.l	CyTxM0,CyTxM1,CyTxM2,0
CySpeed		dc.l	CyTxS0,CyTxS1,CyTxS2,CyTxS3,CyTxS4,0
CyCtrl		dc.l	CyTxC0,CyTxC1,CyTxC2,CyTxC3,0
CyTxt		dc.l	CyTxT0,CyTxT1,CyTxT2,CyTxT3,0
CyTxT0	dc.b	"White",0
CyTxT1	dc.b	"Green",0
CyTxT2	dc.b	"Amber",0
CyTxT3	dc.b	"Blue",0
	EVEN
SwCyWords	dc.l	CyTxM0,CyTxM1,CyTxM2,CyTxS4,CyTxC2,CyTxC3,SmNameBuf,0
CyTxM0	dc.b	"Apple ][+",0
CyTxM1	dc.b	"Apple //e",0
CyTxM2	dc.b	"Enhanced //e",0
CyTxS0	dc.b	"50%",0
CyTxS1	dc.b	"100%",0
CyTxS2	dc.b	"150%",0
CyTxS3	dc.b	"200%",0
CyTxS4	dc.b	"Unlimited",0
CyTxC0	dc.b	"Joystick",0
CyTxC1	dc.b	"Mouse",0
CyTxC2	dc.b	"Analog joystick",0
CyTxC3	dc.b	"Atari paddles",0
PnMachine	dc.b	"A2.Machine",0
PnSpeed		dc.b	"A2.Speed",0
PnCtrl		dc.b	"A2.Controller",0
PnUpper		dc.b	"A2.UpperCase",0
PnSound		dc.b	"A2.Sound",0
PnTwo		dc.b	"A2.TwoDrives",0
PnStart		dc.b	"A2.SettingsAtStart",0
PnDisk1		dc.b	"A2.Disk1",0
PnDisk2		dc.b	"A2.Disk2",0
PnMono		dc.b	"A2.Monochrome",0
PnCMouse	dc.b	"A2.MouseCard",0
PnCClock	dc.b	"A2.ClockCard",0
PnCPrint	dc.b	"A2.PrinterCard",0
PnCSer		dc.b	"A2.SerialCard",0
PnCRam		dc.b	"A2.RamWorks",0
PnCRgb		dc.b	"A2.RgbCard",0
PnCTxt		dc.b	"A2.RgbText",0
SwPage		dc.b	0			;open tab (kept between windows)
	EVEN
SwPgTop		dc.w	0
SwPgBot		dc.w	0
	CNOP	0,4
SwPg1		dc.l	0			;page gadget lists (SwPage indexes them)
SwPg2		dc.l	0
SwPg3		dc.l	0
SwTab1		dc.l	0			;(and the tabs)
SwTab2		dc.l	0
SwTab3		dc.l	0
SwDrvG		dc.l	0,0,0,0,0,0		;drive 1, drive 2: text, "...", Eject
PrefDisk1	ds.b	256			;start disks (A2.Disk1/2)
PrefDisk2	ds.b	256
CurDisk1	ds.b	256			;what is in the drives now
CurDisk2	ds.b	256
EdDisk1		ds.b	256			;window edit copies
EdDisk2		ds.b	256
SwDn1		ds.b	48			;shown names
SwDn2		ds.b	48
	EVEN
PrefSpeed	dc.b	1			;index into SpeedVals
CurSpeed	dc.b	1
PrefCtrl	dc.b	0
PrefUpper	dc.b	0
PrefSound	dc.b	-1
SoundUse	dc.b	0			;SoundOK and sound on
PrefShowStart	dc.b	-1
PrefCMouse	dc.b	-1			;card fitted (cards page)
PrefCClock	dc.b	-1			;card fitted (cards page)
PrefCPrint	dc.b	-1			;card fitted (cards page)
PrefCSer	dc.b	-1			;card fitted (cards page)
PrefCRam	dc.b	-1			;card fitted (cards page)
PrefCRgb	dc.b	0			;RGB card modes followed (off unless asked for)
PrefCTxt	dc.b	0			;RGB card text: 0 white, 1 green, 2 amber, 3 blue
EdCTxt		dc.b	0
EdCMouse		dc.b	0
EdCClock		dc.b	0
EdCPrint		dc.b	0
EdCSer		dc.b	0
EdCRam		dc.b	0
EdCRgb		dc.b	0
SwSession	dc.b	0
EdIIe		dc.b	0
EdSpeed		dc.b	0
EdCtrl		dc.b	0
EdUpper		dc.b	0
EdSound		dc.b	0
EdLights	dc.b	0
EdMono		dc.b	0
EdTwo		dc.b	0
EdWp1		dc.b	0
EdWp2		dc.b	0
EdShow		dc.b	0
	EVEN
SwFh		dc.w	0
SwRowH		dc.w	0
SwStep		dc.w	0
SwX		dc.w	0
SwY		dc.w	0
SwGx		dc.w	0
SwGw		dc.w	0
	CNOP	0,4
_GadToolsBase	dc.l	0
SwScr		dc.l	0
SwFont		dc.l	0
SwVI		dc.l	0
SwGlist		dc.l	0
SwWin		dc.l	0
SwSmText	dc.l	0
SwResult	dc.l	0
SwNg		ds.b	gng_SIZEOF
	EVEN
PrefBuf		ds.b	8
SmNameBuf	ds.b	34
	EVEN
SmNameInfo	ds.b	nif_SIZEOF
	EVEN

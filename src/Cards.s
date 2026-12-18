***************************************************************************
* Cards.s - clock, printer, serial (A2 1.0, new code, GPL v3+). The ROMs are our own
* (CardFw.i, built by tools/cardfw.py).
*
* Clock, slot 5: looks like a Thunderclock to ProDOS (ID bytes, read entry
*   $C508). Reading $C0D0 gives the next character of "MM,WD,DD,HH,MN" and
*   Return - month, weekday (0 = Sunday), day, hour, minute, from the
*   Amiga's clock. The ROM puts the line into the input buffer, where
*   ProDOS takes it from. (ProDOS works the year out from the weekday.)
* Printer, slot 1: every character written to $C090 goes into a buffer the
*   main task appends to a file (ENV:A2.Printer, default RAM:A2.print):
*   the 6502 runs in a plain task and cannot call DOS. Text is stored with
*   bit 7 off and Return as line feed; ENV:A2.PrinterRaw = 1 stores the
*   bytes as sent.
* Serial, slot 2: see below.
* Each card is there only if ticked on the cards page of the settings
* window (PrefCClock, PrefCPrint, PrefCSer).
* Handlers run in the 6502 task: d0/d1/a0/a1 are scratch, keep the rest.
***************************************************************************

PRSIZE	EQU	16384			;printer buffer (power of 2)

	include	devices/serial.i

	SECTION	APPLEII,CODE
	CNOP	0,4

* CardInstall - once, main task, after the Disk II ROM is in Mem and before
* IIeInit copies the slot ROMs.
CardInstall:
	movem.l	d0-d1/a0-a1,-(sp)
	tst.b	PrefCClock			;(settings window, cards page)
	beq.b	.nc
	lea	ClockFw,a0
	move.l	#$c500,d0
	bsr	.rom
	move.l	#ClkRead,HardwareReadTbl+$d0*4
.nc	tst.b	PrefCPrint
	beq.b	.np
	lea	PrinterFw,a0
	move.l	#$c100,d0
	bsr	.rom
	move.l	#PrWrite,HardwareWriteTbl+$90*4
	lea	PnPrinter,a0			;where the printer's output goes
	lea	PrName,a1
	jsr	StrGet
	tst.b	PrName
	bne.b	.nm
	lea	.def,a0
	lea	PrName,a1
.cp	move.b	(a0)+,(a1)+
	bne.b	.cp
.nm	lea	PnPrRaw,a0
	jsr	PrefGet
	tst.l	d0
	sgt	PrRaw
.np	tst.b	PrefCSer
	beq.b	.x
	lea	SerialFw,a0
	move.l	#$c200,d0
	bsr	.rom
	move.l	#SerRSw1,HardwareReadTbl+$a1*4
	move.l	#SerRSw2,HardwareReadTbl+$a2*4
	lea	HardwareReadTbl+$a8*4,a0
	move.l	#SerRData,(a0)+
	move.l	#SerRStat,(a0)+
	move.l	#SerRCmd,(a0)+
	move.l	#SerRCtl,(a0)+
	addq.l	#8,a0
	move.l	#SerRChr,(a0)+
	move.l	#SerRAvl,(a0)+
	lea	HardwareWriteTbl+$a8*4,a0
	move.l	#SerWData,(a0)+
	move.l	#SerWStat,(a0)+
	move.l	#SerWCmd,(a0)+
	move.l	#SerWCtl,(a0)+
.x	movem.l	(sp)+,d0-d1/a0-a1
	rts
.rom	move.l	Mem_PtrVar,a1			;a0 = 256 bytes -> Mem + d0
	add.l	d0,a1
	moveq.l	#$100/4-1,d0
.r	move.l	(a0)+,(a1)+
	dbf	d0,.r
	rts
.def	dc.b	"RAM:A2.print",0
	EVEN

*------------------------------- clock ----------------------------------
	CNOP	0,4
ClkRead:
	moveq.l	#0,d1
	move.b	ClkIdx,d1
	bne	.have
	movem.l	d2-d7/a6,-(sp)
	moveq.l	#0,d0
	move.l	TimerBase,d1
	beq.b	.t0
	move.l	d1,a6
	lea	ClkTv,a0
	jsr	-66(a6)				;GetSysTime
	move.l	ClkTv,d0			;seconds since 1978-01-01
.t0	divul.l	#86400,d2:d0			;d0 = days, d2 = seconds of the day
	divu.w	#3600,d2
	move.w	d2,d4				;d4 = hour
	clr.w	d2
	swap	d2
	divu.w	#60,d2
	move.w	d2,d5				;d5 = minute
	move.l	d0,d1
	divul.l	#7,d7:d1			;d7 = weekday: 1978-01-01 was a Sunday
	move.l	#1978,d3			;d3 = year
.yr	moveq.l	#0,d6				;d6 = 1 in a leap year (good to 2099)
	move.w	d3,d1
	and.w	#3,d1
	seq	d6
	and.l	#1,d6
	move.l	#365,d2
	add.l	d6,d2
	cmp.l	d2,d0
	blo.b	.mo
	sub.l	d2,d0
	addq.l	#1,d3
	bra.b	.yr
.mo	lea	.len,a0				;d0 = day of the year, from 0
	moveq.l	#1,d2				;d2 = month
.ml	moveq.l	#0,d1
	move.b	(a0)+,d1
	cmp.w	#2,d2
	bne.b	.nf
	add.w	d6,d1				;February
.nf	cmp.l	d1,d0
	blo.b	.dy
	sub.l	d1,d0
	addq.w	#1,d2
	bra.b	.ml
.dy	addq.l	#1,d0				;day of the month
	move.l	d0,d3
	lea	ClkStr,a0
	move.w	d2,d0
	bsr	.two				;month
	move.w	d7,d0
	bsr	.two				;weekday
	move.w	d3,d0
	bsr	.two				;day
	move.w	d4,d0
	bsr	.two				;hour
	move.w	d5,d0
	bsr	.two				;minute
	move.b	#$8d,-1(a0)			;the last comma becomes Return
	movem.l	(sp)+,d2-d7/a6
	moveq.l	#0,d1
.have	lea	ClkStr,a0
	moveq.l	#0,d0
	move.b	(a0,d1.w),d0
	addq.b	#1,d1
	cmp.b	#$8d,d0
	bne.b	.st
	moveq.l	#0,d1
.st	move.b	d1,ClkIdx
	rts
* .two - d0.w 0-99 -> two digits and a comma at (a0)+
.two	and.l	#$ffff,d0
	divu.w	#10,d0
	add.b	#'0'+$80,d0
	move.b	d0,(a0)+
	swap	d0
	add.b	#'0'+$80,d0
	move.b	d0,(a0)+
	move.b	#','+$80,(a0)+
	rts
.len	dc.b	31,28,31,30,31,30,31,31,30,31,30,31
	EVEN

*------------------------------- printer --------------------------------
	CNOP	0,4
PrWrite:
	tst.b	PrRaw
	bne.b	.put
	and.b	#$7f,d1
	cmp.b	#10,d1				;line feed: Return already made one
	beq.b	.x
	cmp.b	#13,d1
	bne.b	.put
	moveq.l	#10,d1
.put	moveq.l	#0,d0
	move.w	PrHead,d0
	lea	PrBuf,a0
	move.b	d1,(a0,d0.l)
	addq.w	#1,d0
	and.w	#PRSIZE-1,d0
	cmp.w	PrTail,d0
	beq.b	.x				;full: the character is lost
	move.w	d0,PrHead
.x	rts

* PrFlush - main task (every tick, and on the way out): append what the
* printer card collected to the file.
PrFlush:
	movem.l	d0-d5/a0-a1/a6,-(sp)
	moveq.l	#0,d5
	move.w	PrHead,d5			;(one read: the 6502 moves it on)
	cmp.w	PrTail,d5
	beq	.x
	move.l	#PrName,d1
	move.l	#MODE_READWRITE,d2
	CALLDOS	Open
	move.l	d0,d4
	beq.b	.drop				;cannot open: forget the output
	move.l	d4,d1
	moveq.l	#0,d2
	moveq.l	#OFFSET_END,d3
	CALLDOS	Seek
	moveq.l	#0,d0
	move.w	PrTail,d0
	cmp.w	d0,d5
	bhs.b	.one
	move.l	#PRSIZE,d3			;wrapped: tail .. end of the buffer first
	sub.l	d0,d3
	add.l	#PrBuf,d0
	move.l	d0,d2
	move.l	d4,d1
	CALLDOS	Write
	moveq.l	#0,d0
.one	move.l	d5,d3
	sub.l	d0,d3
	beq.b	.cl
	add.l	#PrBuf,d0
	move.l	d0,d2
	move.l	d4,d1
	CALLDOS	Write
.cl	move.l	d4,d1
	CALLDOS	Close
.drop	move.w	d5,PrTail
.x	movem.l	(sp)+,d0-d5/a0-a1/a6
	rts

*------------------------------- serial ---------------------------------
* Super Serial Card, slot 2: a 6551 at $C0A8-$C0AB.
*   $C0A8 data   $C0A9 status (write: reset)   $C0AA command   $C0AB control
*   status: bit 3 a character waits, bit 4 ready to send, bit 7 interrupt;
*   DSR and DCD always read as present.
*   The IN#2 code in the ROM uses $C0AF (bit 7: a character waits), $C0AE.
* The Amiga side is serial.device (ENV:A2.SerialDevice / A2.SerialUnit),
* opened by the main task the first time the 6502 touches the chip, so a
* program that never does leaves the port alone. After that the 6502 task
* does the I/O itself with exec calls only: its requests reply to a port
* that signals nobody (PA_IGNORE) and are polled with CheckIO. Receive
* interrupts (command bit 1 clear, DTR on) go to the 6502 like the mouse
* card's. 8 data bits, no parity, 1 stop bit, no handshake; the control
* register sets the speed.

SERRX	EQU	256			;receive ring (power of 2)
SERTX	EQU	64			;send ring / bytes per write request

SerNeed	MACRO				;not open yet: ask the main task
	tst.b	SerOpen
	bne.b	.so\@
	st	SerWant
.so\@
	ENDM

	CNOP	0,4
SerRData:					;$C0A8 read
	bsr	SerPoll
	moveq.l	#0,d0
	move.w	SerRxTail,d1
	cmp.w	SerRxHead,d1
	beq.b	.old
	lea	SerRxBuf,a0
	move.b	(a0,d1.w),SerLast
	addq.w	#1,d1
	and.w	#SERRX-1,d1
	move.w	d1,SerRxTail
	bsr	SerIrqUpd
	moveq.l	#0,d0
.old	move.b	SerLast,d0
	rts

	CNOP	0,4
SerRStat:					;$C0A9 read
	SerNeed
	bsr	SerPoll
	moveq.l	#$10,d0				;ready to send
	move.w	SerRxTail,d1
	cmp.w	SerRxHead,d1
	beq.b	.e
	or.b	#$08,d0
.e	btst.b	#1,IrqLine
	beq.b	.x
	or.b	#$80,d0				;interrupt: reading the status ends it
	bclr.b	#1,IrqLine
.x	rts

	CNOP	0,4
SerRCmd	move.b	SerCmd,d0
	rts
	CNOP	0,4
SerRCtl	move.b	SerCtl,d0
	rts
* DIP switches, read as AppleWin does (SSC manual: 0 = switch ON).
*   $C0A1 SW1: bits 7-4 speed (14 = 9600), bits 1-0 mode (0 = communications)
*   $C0A2 SW2: 1 stop bit, 8 data bits, no parity (bits 7/5/3/2 = 0), no
*   automatic line feed (bit 1 = 1), bit 0 CTS: 0 = clear to send (no
*   handshake here, so always).
	CNOP	0,4
SerRSw1	moveq.l	#$e0,d0
	and.l	#$ff,d0
	rts
	CNOP	0,4
SerRSw2	moveq.l	#$02,d0
	rts
	CNOP	0,4
SerRChr	bra	SerRData			;$C0AE: the character for IN#2
	CNOP	0,4
SerRAvl	SerNeed					;$C0AF: bit 7 = a character waits
	bsr	SerPoll
	moveq.l	#0,d0
	move.w	SerRxTail,d1
	cmp.w	SerRxHead,d1
	beq.b	.x
	moveq.l	#-128,d0
.x	rts

	CNOP	0,4
SerWData:					;$C0A8 write
	SerNeed
	moveq.l	#0,d0
	move.w	SerTxHead,d0
	lea	SerTxBuf,a0
	move.b	d1,(a0,d0.w)
	addq.w	#1,d0
	and.w	#SERTX-1,d0
	cmp.w	SerTxTail,d0
	beq.b	.full				;full: the character is lost
	move.w	d0,SerTxHead
.full	bra	SerFlushTx

	CNOP	0,4
SerWStat:					;$C0A9 write: programmed reset
	and.b	#$e0,SerCmd
	bclr.b	#1,IrqLine
	rts

	CNOP	0,4
SerWCmd	SerNeed
	move.b	d1,SerCmd
	bra	SerIrqUpd

	CNOP	0,4
SerWCtl	SerNeed
	move.b	d1,SerCtl
	and.w	#$0f,d1
	move.w	d1,d0
	add.w	d0,d0
	move.w	.baud(pc,d0.w),d0
	beq.b	.x
	and.l	#$ffff,d0
	move.l	d0,SerBaud			;(SerTick sets it)
	st	SerSetB
.x	rts
.baud	dc.w	0,50,75,110,135,150,300,600,1200,1800,2400,3600,4800,7200,9600,19200

* SerReset - 6502 RESET.
SerReset:
	clr.b	SerCmd
	bclr.b	#1,IrqLine
	rts

* SerIrqUpd - a character waits and the program asked for interrupts.
SerIrqUpd:
	move.b	SerCmd,d0
	and.b	#3,d0
	cmp.b	#1,d0				;DTR on, receive interrupt enabled
	bne.b	.x
	move.w	SerRxTail,d0
	cmp.w	SerRxHead,d0
	beq.b	.x
	bset.b	#1,IrqLine
.x	rts

* SerTick - from RegulateWait (d3 = Cycles): keep the port moving while
* the program does not poll it. Keeps everything but d0/d1.
SerTick:
	tst.b	SerOpen
	beq.b	.x
	move.l	d3,d0
	sub.l	SerTickCyc,d0
	cmp.l	#1000,d0
	blo.b	.x
	move.l	d3,SerTickCyc
	movem.l	a0-a1,-(sp)
	move.l	d3,d0				;(poll now)
	sub.l	#1000,d0
	move.l	d0,SerPollCyc
	bsr	SerPoll
	bsr	SerFlushTx
	bsr	SerIrqUpd
	tst.b	SerSetB
	beq.b	.nb
	bsr	SerSetBaud
.nb	movem.l	(sp)+,a0-a1
.x	rts

* SerPoll - move what has arrived into the receive ring. Called a lot
* (status loops): at most every 200 cycles. Uses d0/d1/a0/a1.
SerPoll:
	tst.b	SerOpen
	beq	.x
	move.l	Cycles,d0
	sub.l	SerPollCyc,d0
	cmp.l	#200,d0
	blo	.x
	move.l	Cycles,SerPollCyc
	movem.l	d2/a6,-(sp)
	tst.b	SerRdBusy
	beq.b	.query
	lea	SerRd,a1			;the read still out: back yet?
	CALLEXEC CheckIO
	tst.l	d0
	beq	.done
	bsr	SerDrain
	sf	SerRdBusy
	bsr	.take
.query	move.w	SerRxHead,d2			;room in the ring (one place stays free)
	sub.w	SerRxTail,d2
	neg.w	d2
	subq.w	#1,d2
	and.w	#SERRX-1,d2
	beq	.done
	lea	SerQ,a1				;how much waits in the device?
	move.w	#SDCMD_QUERY,IO_COMMAND(a1)
	bsr	SerDoIO
	move.l	SerQ+IO_ACTUAL,d0
	beq.b	.done
	cmp.l	#64,d0
	bls.b	.n1
	moveq.l	#64,d0
.n1	cmp.w	d2,d0
	bls.b	.n2
	move.w	d2,d0
.n2	lea	SerRd,a1
	move.w	#CMD_READ,IO_COMMAND(a1)
	move.l	d0,IO_LENGTH(a1)
	move.l	#SerRdBuf,IO_DATA(a1)
	clr.b	IO_FLAGS(a1)
	move.l	IO_DEVICE(a1),a6
	jsr	DEV_BEGINIO(a6)
	lea	SerRd,a1
	CALLEXEC CheckIO
	tst.l	d0
	bne.b	.got
	st	SerRdBusy			;(not there after all: next time)
	bra.b	.done
.got	bsr	SerDrain
	bsr	.take
.done	movem.l	(sp)+,d2/a6
.x	rts
.take	move.l	SerRd+IO_ACTUAL,d1		;SerRdBuf -> ring
	beq.b	.tx
	lea	SerRdBuf,a0
	lea	SerRxBuf,a1
	moveq.l	#0,d0
	move.w	SerRxHead,d0
.tl	move.b	(a0)+,(a1,d0.w)
	addq.w	#1,d0
	and.w	#SERRX-1,d0
	subq.l	#1,d1
	bne.b	.tl
	move.w	d0,SerRxHead
.tx	rts

* SerFlushTx - send what is in the send ring, if the last write is done.
SerFlushTx:
	tst.b	SerOpen
	beq	.x
	movem.l	d2/a6,-(sp)
	tst.b	SerWrBusy
	beq.b	.idle
	lea	SerWr,a1
	CALLEXEC CheckIO
	tst.l	d0
	beq.b	.done
	bsr	SerDrain
	sf	SerWrBusy
.idle	moveq.l	#0,d2
	moveq.l	#0,d0
	move.w	SerTxTail,d0
	lea	SerTxBuf,a0
	lea	SerTxOut,a1
.cp	cmp.w	SerTxHead,d0
	beq.b	.go
	move.b	(a0,d0.w),(a1)+
	addq.w	#1,d0
	and.w	#SERTX-1,d0
	addq.l	#1,d2
	bra.b	.cp
.go	move.w	d0,SerTxTail
	tst.l	d2
	beq.b	.done
	lea	SerWr,a1
	move.w	#CMD_WRITE,IO_COMMAND(a1)
	move.l	d2,IO_LENGTH(a1)
	move.l	#SerTxOut,IO_DATA(a1)
	clr.b	IO_FLAGS(a1)
	move.l	IO_DEVICE(a1),a6
	jsr	DEV_BEGINIO(a6)
	st	SerWrBusy
.done	movem.l	(sp)+,d2/a6
.x	rts

* SerSetBaud - the speed the control register asked for, once nothing is
* in flight (the device refuses it otherwise).
SerSetBaud:
	tst.b	SerRdBusy
	bne.b	.x
	tst.b	SerWrBusy
	bne.b	.x
	sf	SerSetB
	move.l	a6,-(sp)
	lea	SerQ,a1
	move.l	SerBaud,IO_BAUD(a1)
	move.b	#8,IO_READLEN(a1)
	move.b	#8,IO_WRITELEN(a1)
	move.b	#1,IO_STOPBITS(a1)
	move.b	#SERF_XDISABLED,IO_SERFLAGS(a1)
	move.w	#SDCMD_SETPARAMS,IO_COMMAND(a1)
	bsr.b	SerDoIO
	move.l	(sp)+,a6
.x	rts

* SerDoIO - a1 = request with a command that completes at once (QUERY,
* SETPARAMS): do it and wait for it by polling. Uses d0/d1/a0/a1/a6.
SerDoIO:
	move.l	a1,-(sp)
	move.b	#IOF_QUICK,IO_FLAGS(a1)
	move.l	IO_DEVICE(a1),a6
	jsr	DEV_BEGINIO(a6)
	move.l	(sp),a1
	btst.b	#IOB_QUICK,IO_FLAGS(a1)
	bne.b	.x				;done on the spot
.w	move.l	(sp),a1
	CALLEXEC CheckIO
	tst.l	d0
	beq.b	.w
	bsr.b	SerDrain
.x	addq.l	#4,sp
	rts

* SerDrain - take the replies off our port.
SerDrain:
	move.l	a6,-(sp)
.l	lea	SerPort,a0
	CALLEXEC GetMsg
	tst.l	d0
	bne.b	.l
	move.l	(sp)+,a6
	rts

* SerMain - main task, every tick: open the device when the 6502 asked.
SerMain:
	tst.b	SerWant
	beq	.x
	tst.b	SerOpen
	bne	.x
	tst.b	SerFail
	bne	.x
	movem.l	d0-d2/a0-a2/a6,-(sp)
	lea	SerPort,a0			;a port that signals nobody
	move.b	#NT_MSGPORT,LN_TYPE(a0)
	move.b	#PA_IGNORE,MP_FLAGS(a0)
	lea	MP_MSGLIST(a0),a1
	move.l	a1,LH_TAILPRED(a1)
	lea	LH_TAIL(a1),a2
	move.l	a2,LH_HEAD(a1)
	clr.l	LH_TAIL(a1)
	lea	PnSerDev,a0			;device name and unit
	lea	SerName,a1
	jsr	StrGet
	tst.b	SerName
	bne.b	.nm
	lea	.def,a0
	lea	SerName,a1
.cp	move.b	(a0)+,(a1)+
	bne.b	.cp
.nm	lea	PnSerUnit,a0
	jsr	PrefGet
	tst.l	d0
	bpl.b	.un
	moveq.l	#0,d0
.un	lea	SerRd,a1
	move.b	#NT_MESSAGE,LN_TYPE(a1)
	move.w	#IOEXTSER_SIZE,MN_LENGTH(a1)
	move.l	#SerPort,MN_REPLYPORT(a1)
	lea	SerName,a0
	moveq.l	#0,d1
	CALLEXEC OpenDevice
	tst.l	d0
	beq.b	.ok
	st	SerFail
	move.l	#.msg,NewStatusMsgPtr
	bra.b	.out
.ok	lea	SerRd,a0			;the same request three times: read,
	lea	SerWr,a1			;  write, query / set
	lea	SerQ,a2
	moveq.l	#IOEXTSER_SIZE-1,d0
.dup	move.b	(a0),(a1)+
	move.b	(a0)+,(a2)+
	dbf	d0,.dup
	st	SerSetB				;(SerBaud: 9600 unless the control
	st	SerOpen				;  register said otherwise by now)
.out	movem.l	(sp)+,d0-d2/a0-a2/a6
.x	rts
.def	dc.b	"serial.device",0
.msg	dc.b	"      NO SERIAL DEVICE",0,25
	EVEN

* SerClose - main task, on the way out (the 6502 task is gone).
SerClose:
	tst.b	SerOpen
	beq.b	.x
	movem.l	d0-d1/a0-a1/a6,-(sp)
	sf	SerOpen
	lea	SerRd,a1
	bsr.b	.abort
	lea	SerWr,a1
	bsr.b	.abort
	lea	SerRd,a1
	CALLEXEC CloseDevice
	movem.l	(sp)+,d0-d1/a0-a1/a6
.x	rts
.abort	move.l	a1,-(sp)			;a1 = request: stop it if it is out
	CALLEXEC CheckIO
	tst.l	d0
	bne.b	.ad
	move.l	(sp),a1
	CALLEXEC AbortIO
.aw	move.l	(sp),a1
	CALLEXEC CheckIO
	tst.l	d0
	beq.b	.aw
.ad	addq.l	#4,sp
	rts

PnSerDev	dc.b	"A2.SerialDevice",0
PnSerUnit	dc.b	"A2.SerialUnit",0
	CNOP	0,4
SerBaud		dc.l	9600
SerTickCyc	dc.l	0
SerPollCyc	dc.l	0
SerRxHead	dc.w	0
SerRxTail	dc.w	0
SerTxHead	dc.w	0
SerTxTail	dc.w	0
SerCmd		dc.b	0		;6551 command register
SerCtl		dc.b	0		;6551 control register
SerLast		dc.b	0		;the last character read
SerWant		dc.b	0		;the 6502 touched the chip
SerOpen		dc.b	0		;device open, requests ready
SerFail		dc.b	0		;could not open it
SerRdBusy	dc.b	0
SerWrBusy	dc.b	0
SerSetB		dc.b	0		;speed to be set
	CNOP	0,4
SerPort		ds.b	MP_SIZE
	CNOP	0,4
SerRd		ds.b	IOEXTSER_SIZE
	CNOP	0,4
SerWr		ds.b	IOEXTSER_SIZE
	CNOP	0,4
SerQ		ds.b	IOEXTSER_SIZE
SerRdBuf	ds.b	64
SerTxOut	ds.b	SERTX
SerTxBuf	ds.b	SERTX
SerRxBuf	ds.b	SERRX
SerName		ds.b	256

PnPrinter	dc.b	"A2.Printer",0
PnPrRaw		dc.b	"A2.PrinterRaw",0
	CNOP	0,4
ClkTv		dc.l	0,0		;struct timeval
PrHead		dc.w	0		;next free place in PrBuf (6502 task)
PrTail		dc.w	0		;next character to write out (main task)
ClkIdx		dc.b	0		;next character of ClkStr
PrRaw		dc.b	0
ClkStr		ds.b	16
PrName		ds.b	256
	CNOP	0,4
	include	"CardFw.i"

	SECTION	A2KBSS,BSS
PrBuf		ds.b	PRSIZE
	SECTION	APPLEII,CODE
	CNOP	0,4

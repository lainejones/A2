*-----------------------------------------------------------------------
* WozBits.s (v1.0) - bit-level disk for WOZ images.
*
* A WOZ disk is read and written bit by bit, in step with the 6502: the
* disk turns one bit cell every 4 cycles whether or not anything reads it,
* and the latch at $C0EC shows what the controller's shift register holds
* at that moment. Copy protections that count bits, time nibbles, look for
* sync of odd lengths or check track-to-track alignment see what a real
* drive would show. Other formats keep the nibble model (AppleII.s).
*
* The read side is a simplified Disk II sequencer (LSS):
*   - each bit cell shifts the bit in; leading zeros vanish (self-sync)
*   - when bit 7 is set the nibble is complete: it stays in the latch for
*     BIT_HOLD cells while the next bits gather behind it, then the latch
*     shows those bits (bit 7 clear) until the next nibble is complete
*   - after more than 3 zero bits in a row the MC3470 read amplifier
*     makes up random bits, as on a real drive (empty tracks read noise)
* The write side shifts the write latch out, bit 7 first, one bit a cell;
* STA $C08D,X / $C08F,X (Q6 high) loads it. Writes go to the disk in
* memory only: A2 does not save WOZ files.
*
* Each drive keeps its own copy of the WOZ file (the file is read into the
* instruction-table area, which is rebuilt after loading) and, for each
* half-track head position 0-68, a pointer to that position's bitstream
* and its length in bits (TMAP, exact quarter track; none = empty).
* Moving to a track of another length keeps the angle (pos * new / old).
*-----------------------------------------------------------------------

BIT_HOLD	EQU	2			;cells a complete nibble stays
BIT_EMPTY	EQU	51200			;bits in an empty (unrecorded) track
WB_POS		EQU	69			;head positions per drive

	CNOP	0,4

* BitSync - turn the disk from BitCyc up to now (Cycles): read mode runs
* the sequencer, write mode writes. Keeps every register.
BitSync:
	move.l	d0,-(sp)
	move.l	Cycles,d0
	sub.l	BitCyc,d0
	lsr.l	#2,d0				;whole bit cells since last time
	bne.b	.go
	move.l	(sp)+,d0
	rts
.go	move.l	d1,-(sp)
	move.l	d0,d1
	lsl.l	#2,d1
	add.l	d1,BitCyc			;(the remainder waits for next time)
	tst.b	disk_Q7
	bne.b	.cells
	tst.b	BitQ6Hi
	bne.b	.move				;Q6 high: the latch stays clear
	tst.b	BitLive
	bne.b	.cells				;bit by bit until back in step
	tst.l	BitTbl
	beq.b	.cells
.move	add.l	BitPos,d0			;track table: the head just moves on
	cmp.l	BitLen,d0
	blo.b	.p
	divul.l	BitLen,d1:d0
	move.l	d1,d0
.p	move.l	d0,BitPos
	bra.b	.x
.cells	bsr.b	BitCells
.x	move.l	(sp)+,d1
	move.l	(sp)+,d0
	rts

* BitCells - d0.l = cells (> 0): turn the disk that far. Keeps every
* register except d0.
BitCells:
	movem.l	d1-d7/a2-a3,-(sp)
	move.l	d0,d6				;d6 = cells to do
	move.l	BitPos,d2			;d2 = bit position
	move.l	BitLen,d4			;d4 = bits in this track
	move.l	BitTrk,a2			;a2 -> bitstream (0 = empty track)
	tst.b	disk_Q7
	bne	.write

	moveq.l	#0,d5
	move.b	BitR,d5				;d5 = latch / shift register
	move.b	BitS,d3				;d3 = bits behind a held nibble
	move.b	BitHold,d7			;d7 = cells the nibble still stays
	move.w	BitZero,a3			;a3 = zero bits in a row
	cmp.l	#64,d6
	bls.b	.rbit
	move.l	d6,d0				;long gap: skip all but the last
	sub.l	#48,d0				;  48 cells (enough to sync again)
	divul.l	d4,d1:d0			;d1 = skip mod track length
	add.l	d1,d2
	cmp.l	d4,d2
	blo.b	.skp
	sub.l	d4,d2
.skp	moveq.l	#48,d6
	moveq.l	#0,d5
	moveq.l	#0,d3
	moveq.l	#0,d7
	sub.l	a3,a3

.rbit	moveq.l	#0,d0				;the bit under the head
	cmp.w	#0,a2
	beq.b	.zero
	move.l	d2,d1
	lsr.l	#3,d1
	move.l	d2,d0
	not.b	d0				;bit 7-(pos&7), first bit = bit 7
	btst	d0,(a2,d1.l)
	beq.b	.zero
	moveq.l	#1,d0
	sub.l	a3,a3
	bra.b	.lss
.zero	addq.w	#1,a3
	moveq.l	#0,d0
	cmp.w	#3,a3
	bls.b	.lss
	move.w	BitRnd,d1			;MC3470 noise: a 1 now and then
	lsr.w	#1,d1
	bcc.b	.nf
	eor.w	#$b400,d1
.nf	move.w	d1,BitRnd
	and.w	#3,d1
	bne.b	.lss
	moveq.l	#1,d0

.lss	tst.b	d7
	beq.b	.shift
	add.b	d3,d3				;nibble held: gather behind it
	or.b	d0,d3
	subq.b	#1,d7
	bne.b	.next
	move.b	d3,d5				;hold over: the latch moves on
	bra.b	.next
.shift	add.b	d5,d5
	or.b	d0,d5
	tst.b	d5
	bpl.b	.next
	moveq.l	#BIT_HOLD,d7			;nibble complete
	moveq.l	#0,d3
	clr.b	BitTaken			;(a new one: not read yet)
.next	addq.l	#1,d2
	cmp.l	d4,d2
	blo.b	.nw
	moveq.l	#0,d2
.nw	subq.l	#1,d6
	bne.b	.rbit

	move.b	d5,BitR
	move.b	d3,BitS
	move.b	d7,BitHold
	move.w	a3,BitZero
	bra.b	.done

.write	move.b	BitW,d5				;d5 = write shift register
	cmp.l	d4,d6
	bls.b	.wok
	move.l	d4,d6				;(more than a turn: one is enough)
.wok	tst.b	disk_Motor
	beq.b	.wnone
	move.w	disk_DriveW,d0			;write protected: as if no track
	tst.b	(disk_WProt.l,d0.w)
	bne.b	.wnone
	cmp.w	#0,a2
	beq.b	.wnone
	move.l	d2,a3				;(what is written: for the table)
	move.l	d6,d7
	bra.b	.wbit
.wnone	moveq.l	#0,d5				;motor off / no track: nothing
	add.l	d6,d2				;  written, the disk still turns
.wmod	cmp.l	d4,d2
	blo.b	.wend
	sub.l	d4,d2
	bra.b	.wmod
.wbit	move.l	d2,d1
	lsr.l	#3,d1
	move.l	d2,d0
	not.b	d0
	add.b	d5,d5				;bit 7 out first
	bcs.b	.w1
	bclr	d0,(a2,d1.l)
	bra.b	.wn
.w1	bset	d0,(a2,d1.l)
.wn	addq.l	#1,d2
	cmp.l	d4,d2
	blo.b	.wc
	moveq.l	#0,d2
.wc	subq.l	#1,d6
	bne.b	.wbit
	move.l	a3,d0
	move.l	d7,d1
	bsr	BitDirty
.wend	move.b	d5,BitW
	clr.b	BitR				;reading starts from nothing
	clr.b	BitHold

.done	move.l	d2,BitPos
	movem.l	(sp)+,d1-d7/a2-a3
	rts

*-----------------------------------------------------------------------
* The hardware side, called from AppleII.s when the selected drive holds a
* WOZ disk (disk_Woz).

* WozC0EC - Q6 low: the latch (read) / shift (write)
* With a track table a read is a look-up. And when the 6502 sits in the
* usual "LDA $C08C,X / BPL *-3" loop with no nibble ready, the loop is run
* ahead in one go: the clock moves on by 7 cycles a turn of the loop to
* the read that sees the next nibble (FF_MAX turns at most, and never
* into a noise stretch), so the 6502 takes the loop once per nibble
* instead of four or five times, and arrives at the same cycle count.
*
* Q6 high in read mode (LDA $C08D,X) clears the latch: the sequencer
* shifts the write-protect sense in instead of disk bits, and when Q6
* goes low again the next 1 bit starts a nibble wherever it falls. The
* "E7 bit slip" protection (Summer Games) reads D5 E7 E7 E7, touches
* $C08D, and expects the following E7s, framed anew, to read as
* EE/FC/E7. From the clear the disk runs bit by bit (BitLive) until a
* nibble completes at the same place and with the same value as in the
* track table; then the table takes over again.
FF_MAX	EQU	64
WozC0EC:
	tst.b	BitQ6Hi
	beq.b	.q6l
	bsr	BitSync				;bits that passed with Q6 high
	sf	BitQ6Hi
.q6l	tst.b	disk_Q7
	bne.b	.slow
	tst.b	BitLive
	bne.b	.live
	tst.l	BitTbl
	beq.b	.slow
	bsr	BitLook
	bmi.b	.got
	cmp.w	#$10fb,(PCount)			;next: BPL back to this read?
	bne.b	.x
	bsr	BitRunAhead
	beq.b	.x
	bsr	BitLook
	bpl.b	.x
.got	move.l	BitPos,BitTakenRaw		;the CPU has this nibble
	rts
.slow	bsr	BitSync				;(writing, or an empty track)
	moveq.l	#0,d0
	move.b	BitR,d0
	bpl.b	.x
	st	BitTaken			;the CPU has this nibble
.x	rts
.live	bsr	BitSync				;after a latch clear
	moveq.l	#0,d0
	move.b	BitR,d0
	bpl.b	.x
	st	BitTaken
	tst.l	BitTbl				;back in step with the table?
	beq.b	.x
	cmp.b	#BIT_HOLD,BitHold		;  a nibble complete just now,
	bne.b	.x
	move.l	BitTbl,a0
	move.l	BitPos,d1
	cmp.b	(a0,d1.l),d0			;  the table has it here too
	bne.b	.x
	subq.l	#1,d1
	bpl.b	.pv
	move.l	BitLen,d1
	subq.l	#1,d1
.pv	tst.b	(a0,d1.l)			;  and not one cell earlier
	bmi.b	.x
	sf	BitLive
	rts

* WozQ6H - Q6 set high ($C08D read or write): in read mode the latch is
* cleared and stays so until Q6 goes low (WozC0EC). Keeps d1.
WozQ6H:
	tst.b	disk_Q7
	bne.b	.x
	bsr	BitSync
	clr.b	BitR
	clr.b	BitS
	clr.b	BitHold
	clr.w	BitZero
	st	BitLive
	st	BitQ6Hi
.x	rts

* BitLook - track table read: the disk turns to now, d0.l = the latch
* there (flags from it), BitPos = that position. Uses d0-d1/a0.
BitLook:
	move.l	Cycles,d0
	sub.l	BitCyc,d0
	lsr.l	#2,d0				;bit cells since last time
	beq.b	.now
	move.l	d0,d1
	lsl.l	#2,d1
	add.l	d1,BitCyc
	add.l	BitPos,d0
	cmp.l	BitLen,d0
	blo.b	.p
	divul.l	BitLen,d1:d0
	move.l	d1,d0
.p	move.l	d0,BitPos
.now	tst.b	BitDirtyF
	beq.b	.clean
	bsr	BitFresh			;(written to: rebuild that part)
.clean	move.l	BitPos,d1
	move.l	BitNoise,a0
	move.l	d1,d0
	lsr.l	#3,d0
	btst	d1,(a0,d0.l)
	bne.b	.noise				;the latch here is noise: new noise
	move.l	BitTbl,a0
	moveq.l	#0,d0
	move.b	(a0,d1.l),d0
	rts
.noise	move.w	BitRnd,d0			;random bits, bit 7 about a
	lsr.w	#1,d0				;  quarter of the time (a held
	bcc.b	.nf				;  nibble shows for 2 of ~8 cells)
	eor.w	#$b400,d0
.nf	move.w	d0,BitRnd
	move.w	d0,d1
	and.l	#$7f,d0
	and.w	#$0300,d1
	bne.b	.t
	or.b	#$80,d0
.t	tst.b	d0
	rts

* BitRunAhead - the 6502 polls in LDA/BPL: find the first later turn of
* the loop (7 cycles each) that reads a complete nibble and move the clock
* there. Z set if nothing was skipped. Uses d0-d1/a0, keeps the rest
* (except Cycles, which it moves on).
BitRunAhead:
	movem.l	d2/d4-d5/a1,-(sp)
	move.l	Cycles,d2
	sub.l	BitCyc,d2			;0-3 cycles into the current cell
	move.l	BitTbl,a0
	move.l	BitNoise,a1
	moveq.l	#0,d5				;d5 = turns of the loop
.f	addq.l	#1,d5
	addq.l	#7,d2
	move.l	d2,d4
	lsr.l	#2,d4
	add.l	BitPos,d4
	cmp.l	BitLen,d4
	blo.b	.w
	sub.l	BitLen,d4
.w	move.l	d4,d0
	lsr.l	#3,d0
	btst	d4,(a1,d0.l)
	bne.b	.stop				;noise there: the 6502 reads it live
	tst.b	(a0,d4.l)
	bmi.b	.add				;a nibble: go there
	cmp.w	#FF_MAX,d5
	blo.b	.f
	bra.b	.add
.stop	subq.l	#1,d5
	beq.b	.none
.add	move.l	d5,d0
	mulu.w	#7,d0
	add.l	d0,Cycles
	moveq.l	#1,d0				;(Z clear)
	movem.l	(sp)+,d2/d4-d5/a1
	rts
.none	moveq.l	#0,d0				;(Z set)
	movem.l	(sp)+,d2/d4-d5/a1
	rts

* WozLoad - d1 = byte written with Q6 high: in write mode it is loaded
WozLoad:
	tst.b	disk_Q7
	beq	WozQ6H				;read mode: a latch clear
	bsr	BitSync
	move.b	d1,BitW
	rts

* BitNextNib - $C028/$C029/$C02A (A2's patched boot PROM and RWTS): the
* next whole nibble at once, as v1.3 did: the head goes on from where the
* last read left it, not by the clock (patched loaders take their own time
* between reads), and no bit is skipped either (loaders mix these with
* real $C08C reads). A complete nibble the CPU has not read yet is the
* answer, else the disk turns on, cell by cell, to the next one; the
* clock then carries on from now.
BitNextNib:
	sf	BitLive				;(A2's own loaders: the table)
	sf	BitQ6Hi
	tst.b	disk_Q7
	bne	BitNextSlow
	tst.l	BitTbl
	beq	BitNextSlow
	move.l	d2,-(sp)
	bsr	BitFresh
	move.l	BitTbl,a0
	move.l	BitTakenRaw,d1			;a $C08C read took a nibble: where
	bmi.b	.raw				;  did that one begin?
	bsr	NibStart
	move.l	d1,BitTakenPos
	move.l	#-1,BitTakenRaw
.raw	move.l	BitPos,d1
	tst.b	(a0,d1.l)
	bpl.b	.scan
	move.l	d1,d2
	bsr	NibStart			;in a complete nibble: read yet?
	cmp.l	BitTakenPos,d1
	beq.b	.taken
	move.l	d1,BitTakenPos
	move.l	d2,d1
	bra.b	.got
.taken	move.l	d2,d1
.s1	addq.l	#1,d1				;past the rest of it
	cmp.l	BitLen,d1
	blo.b	.s1b
	moveq.l	#0,d1
.s1b	tst.b	(a0,d1.l)
	bmi.b	.s1
.scan	move.l	BitLen,d2			;on to the next one
	add.l	d2,d2
.s2	addq.l	#1,d1
	cmp.l	BitLen,d1
	blo.b	.s2b
	moveq.l	#0,d1
.s2b	tst.b	(a0,d1.l)
	bmi.b	.found
	subq.l	#1,d2
	bne.b	.s2
.found	move.l	d1,BitTakenPos
.got	move.l	d1,BitPos
	move.l	Cycles,BitCyc
	moveq.l	#0,d0
	move.b	(a0,d1.l),d0
	move.b	d0,disk_LastNib
	move.l	(sp)+,d2
	rts

BitNextSlow:					;(writing, or an empty track)
	move.l	d2,-(sp)
	tst.b	BitTaken
	bne.b	.turn
	tst.b	BitHold
	beq.b	.turn
	tst.b	BitR
	bmi.b	.got				;complete and not read yet
.turn	move.l	#BIT_EMPTY*2,d2			;(at most two turns of noise)
.l	moveq.l	#1,d0
	bsr	BitCells
	cmp.b	#BIT_HOLD,BitHold
	bne.b	.n
	tst.b	BitR
	bmi.b	.got
.n	subq.l	#1,d2
	bne.b	.l
.got	move.l	Cycles,BitCyc
	st	BitTaken
	move.l	(sp)+,d2
	moveq.l	#0,d0
	move.b	BitR,d0
	move.b	d0,disk_LastNib
	rts

* BitTrkSet - d1.w = drive: bitstream for its head position. A track of
* another length keeps the angle. Keeps every register.
BitTrkSet:
	movem.l	d0-d2/a0,-(sp)
	moveq.l	#0,d0
	move.b	(disk_Phase.l,d1.w),d0
	move.w	d1,d2
	mulu.w	#WB_POS,d2
	add.w	d0,d2
	move.l	(WbPtr.l,d2.w*4),a0
	move.l	(WbBits.l,d2.w*4),d2
	bne.b	.has
	sub.l	a0,a0
	move.l	#BIT_EMPTY,d2
.has	cmp.l	BitTrk,a0
	bne.b	.new
	cmp.l	BitLen,d2
	beq.b	.x
.new	move.l	BitPos,d0
	mulu.l	d2,d0				;pos * new length (< 2^32)
	move.l	BitLen,d1
	beq.b	.z
	divu.l	d1,d0				;/ old length
	cmp.l	d2,d0
	blo.b	.set
.z	moveq.l	#0,d0
.set	move.l	d0,BitPos
	move.l	a0,BitTrk
	move.l	d2,BitLen
.x	movem.l	(sp)+,d0-d2/a0
	bra	BitTblFind			;(and its latch table)

*-----------------------------------------------------------------------
* Track tables. Running the sequencer bit by bit on every latch read cost
* the 68k a loop per 4 Apple cycles. Instead, when the head reaches a
* track, the sequencer runs once over the whole track and the latch value
* at every bit position goes into a table (a byte per bit); a read is then
* "how far has the disk turned, look it up". A full build warms up for a
* whole turn first (see BuildRun). WT_N tracks are kept (stepping back and
* forth rebuilds nothing). Writing marks the written stretch, and only
* that part (plus a margin) is rebuilt. Where the latch depends on MC3470
* noise (long zero stretches, and NOISE_TAIL bits after them) a bit map
* next to the table marks the position, and a read there makes up fresh
* noise, so weak bits differ every turn (Karateka checks that); King's
* Quest has such stretches on every track, so "weak bits: bit by bit"
* would have meant no table at all. An empty track keeps the bit-by-bit
* path.

WT_N	EQU	4				;tracks kept (a power of two)
WT_MARG	EQU	128				;margin around a rebuilt stretch
NOISE_TAIL EQU	24				;bits after noise still shaped by it
WT_WARM	EQU	2048				;bits a full build runs before recording

* BitTblFind - the table for BitTrk/BitLen: from the cache, or built now.
* No memory: BitTbl = 0 (the bit-by-bit path). Keeps every register.
BitTblFind:
	movem.l	d0-d4/a0-a1/a6,-(sp)
	move.l	BitTrk,d2
	beq	.none
	move.l	BitLen,d3
	moveq.l	#WT_N-1,d4
.f	cmp.l	(WtKey.l,d4.w*4),d2
	bne.b	.nf
	cmp.l	(WtLen.l,d4.w*4),d3
	beq	.use
.nf	dbf	d4,.f
	moveq.l	#0,d4				;a slot: round robin
	move.w	WtNext,d4
	addq.w	#1,WtNext
	and.w	#WT_N-1,WtNext
	clr.l	(WtKey.l,d4.w*4)
	cmp.l	(WtCap.l,d4.w*4),d3
	bls.b	.room
	move.l	(WtBuf.l,d4.w*4),d0		;too small: a bigger one
	beq.b	.alloc
	move.l	d0,a1
	move.l	(WtCap.l,d4.w*4),d0
	bsr	TblSize
	CALLEXEC FreeMem
	clr.l	(WtBuf.l,d4.w*4)
	clr.l	(WtCap.l,d4.w*4)
.alloc	move.l	d3,d0
	bsr	TblSize				;table + noise map
	moveq.l	#0,d1				;MEMF_ANY
	CALLEXEC AllocMem
	tst.l	d0
	beq	.none
	move.l	d0,(WtBuf.l,d4.w*4)
	move.l	d3,(WtCap.l,d4.w*4)
.room	move.l	d2,(WtKey.l,d4.w*4)
	move.l	d3,(WtLen.l,d4.w*4)
	clr.l	(WtCnt.l,d4.w*4)
	clr.l	BrStart				;full build: settle, then a turn
	move.l	#WT_WARM,BrWarm			;  (more if the seam shows)
	move.l	d3,BrWrite
	st	BrTurn
	bsr	BuildRun
.use	cmp.w	BitIdx,d4
	beq.b	.same
	move.l	#-1,BitTakenPos			;(another track: nothing read yet)
	move.l	#-1,BitTakenRaw
.same	move.w	d4,BitIdx
	tst.l	(WtCnt.l,d4.w*4)
	sne	BitDirtyF			;(written to while not current)
	move.l	(WtBuf.l,d4.w*4),a0
	move.l	a0,BitTbl
	add.l	(WtCap.l,d4.w*4),a0
	move.l	a0,BitNoise			;noise map after the table
	bra.b	.x
.none	move.w	#-1,BitIdx
	clr.l	BitTbl
.x	movem.l	(sp)+,d0-d4/a0-a1/a6
	rts

* LSSBIT - one bit cell of the sequencer for BuildRun: the bit at d2
* (a2 -> bitstream), latch d5, held bits d3, hold cells d7, zero run a3,
* noise tail a5; d2 moves on (wraps at d4). Uses d0-d1.
LSSBIT	MACRO
	cmp.w	#0,a5
	beq.b	.b0\@
	subq.w	#1,a5
.b0\@	bfextu	(a2){d2:1},d0			;(bit 0 = bit 7 of the first byte)
	bne.b	.one\@
	addq.w	#1,a3
	cmp.w	#3,a3
	bls.b	.lss\@
	bsr	BrNoiseBit			;MC3470 noise (rare)
	bra.b	.lss\@
.one\@	sub.l	a3,a3				;(.l: sub.w on An leaves the top)
.lss\@	tst.b	d7
	beq.b	.sh\@
	add.b	d3,d3				;nibble held: gather behind it
	or.b	d0,d3
	subq.b	#1,d7
	bne.b	.adv\@
	move.b	d3,d5				;hold over: the latch moves on
	bra.b	.adv\@
.sh\@	add.b	d5,d5
	or.b	d0,d5
	bpl.b	.adv\@
	moveq.l	#BIT_HOLD,d7			;nibble complete
	moveq.l	#0,d3
.adv\@	addq.l	#1,d2
	cmp.l	d4,d2
	blo.b	.ok\@
	moveq.l	#0,d2
.ok\@
	ENDM

* BuildRun - d4.w = slot: the sequencer over its bitstream from BrStart,
* first BrWarm bits only to settle, then BrWrite bits recorded in the
* table: table[p] = the latch with the bits before p (as BitCells leaves
* it: bit p not yet under the head), and in the noise map whether that
* latch came from MC3470 noise.
* A full build (BrTurn set, BrWrite = a turn) checks the seam: back where
* the recording began, the sequencer must be in the state it began in -
* then the table is the steady state of a disk that keeps turning. If not,
* it records the next turn from there (up to WT_TURNS). Usually the first
* turn is already seamless (about 1.04 turns of work; a whole turn of
* warm-up first cost two). Where nibbles follow each other with no sync
* gap (Karateka's loader) the framing depends on what came before and a
* second turn is needed; a fixed warm-up left a seam there, and so did
* starting at the first "empty latch" state (Prince of Persia).
* Keeps every register.
WT_TURNS EQU	3
BuildRun:
	movem.l	d0-d7/a0-a3/a5,-(sp)
	move.l	(WtKey.l,d4.w*4),a2		;a2 -> bitstream
	move.l	(WtBuf.l,d4.w*4),a1		;a1 -> table
	move.l	a1,a0
	add.l	(WtCap.l,d4.w*4),a0		;a0 -> noise map, a bit per position
	move.l	(WtLen.l,d4.w*4),d4		;d4 = bits in the track
	move.l	BrStart,d2			;d2 = position
	moveq.l	#0,d5				;d5 = latch
	moveq.l	#0,d3				;d3 = bits behind a held nibble
	moveq.l	#0,d7				;d7 = cells the nibble still stays
	sub.l	a3,a3				;a3 = zero bits in a row
	sub.l	a5,a5				;a5 = bits still shaped by noise
	move.l	BrWarm,d6
	beq.b	.rec
.warm	LSSBIT
	subq.l	#1,d6
	bne	.warm
.rec	tst.b	BrTurn
	beq	.part
	move.l	d4,d0				;full: clear the whole noise map
	lsr.l	#5,d0
	move.l	a0,a3
.cl	clr.l	(a3)+
	dbf	d0,.cl
	sub.l	a3,a3
	move.b	#WT_TURNS,BrTurns
.turn	move.b	d5,BrR				;the state the turn starts in
	move.b	d3,BrS
	move.b	d7,BrH
	move.l	BrWrite,d6
.rf	move.b	d5,(a1,d2.l)
	cmp.w	#0,a5
	beq.b	.rfn
	move.l	d2,d0
	lsr.l	#3,d0
	bset	d2,(a0,d0.l)
.rfn	LSSBIT
	subq.l	#1,d6
	bne	.rf
	cmp.b	BrR,d5				;back at the start: same state?
	bne.b	.again
	cmp.b	BrS,d3
	bne.b	.again
	cmp.b	BrH,d7
	beq.b	.done				;seamless
.again	subq.b	#1,BrTurns
	bne	.turn
	bra.b	.done

.part	move.l	BrWrite,d6			;a written stretch: clear and set
	beq.b	.done				;  its noise bits as it goes
.rl	move.b	d5,(a1,d2.l)
	move.l	d2,d0
	lsr.l	#3,d0
	cmp.w	#0,a5
	beq.b	.clr
	bset	d2,(a0,d0.l)
	bra.b	.bt
.clr	bclr	d2,(a0,d0.l)
.bt	LSSBIT
	subq.l	#1,d6
	bne	.rl
.done	movem.l	(sp)+,d0-d7/a0-a3/a5
	rts

* BrNoiseBit - BuildRun: a zero bit in a long zero run; the MC3470 makes up
* a 1 now and then. d0 = the bit, a5 = NOISE_TAIL. Uses d1.
BrNoiseBit:
	move.w	#NOISE_TAIL,a5
	moveq.l	#0,d0
	move.w	BitRnd,d1
	lsr.w	#1,d1
	bcc.b	.nf
	eor.w	#$b400,d1
.nf	move.w	d1,BitRnd
	and.w	#3,d1
	bne.b	.x
	moveq.l	#1,d0
.x	rts
* TblSize - d0 = track bits -> d0 = bytes for its table and noise map
TblSize:
	move.l	d1,-(sp)
	move.l	d0,d1
	lsr.l	#3,d1
	add.l	d1,d0
	add.l	#16,d0
	move.l	(sp)+,d1
	rts

* BitDirty - d0 = first bit written, d1 = bits: mark them for a rebuild of
* the current table. Keeps every register except d0-d1.
BitDirty:
	movem.l	d2-d3/a0,-(sp)
	move.w	BitIdx,d2
	bmi.b	.x
	st	BitDirtyF
	lea	(WtCnt.l,d2.w*4),a0
	tst.l	(a0)
	bne.b	.more
	move.l	d0,(WtLo.l,d2.w*4)		;first stretch
	move.l	d1,(a0)
	bra.b	.cap
.more	move.l	d0,d3				;goes on from the first one
	sub.l	(WtLo.l,d2.w*4),d3
	bpl.b	.pos
	add.l	BitLen,d3
.pos	add.l	d1,d3
	cmp.l	(a0),d3
	bls.b	.cap
	move.l	d3,(a0)
.cap	move.l	BitLen,d3
	cmp.l	(a0),d3
	bhs.b	.x
	move.l	d3,(a0)
.x	movem.l	(sp)+,d2-d3/a0
	rts

* BitFresh - the current table again where it was written to. Keeps every
* register.
BitFresh:
	clr.b	BitDirtyF			;(this table is fresh after this;
	move.l	d4,-(sp)			;  BitTblFind sets it for another)
	move.w	BitIdx,d4
	bmi	.x
	tst.l	(WtCnt.l,d4.w*4)
	beq	.x
	movem.l	d0-d2,-(sp)
	move.l	(WtCnt.l,d4.w*4),d1
	clr.l	(WtCnt.l,d4.w*4)
	move.l	(WtLen.l,d4.w*4),d2
	move.l	d1,d0
	add.l	#2*WT_MARG,d0
	cmp.l	d2,d0
	blo.b	.part
	clr.l	BrStart				;most of it: all of it
	move.l	#WT_WARM,BrWarm
	move.l	d2,BrWrite
	st	BrTurn
	bra.b	.run
.part	move.l	(WtLo.l,d4.w*4),d0
	sub.l	#WT_MARG,d0			;settle on what came before
	bpl.b	.s
	add.l	d2,d0
.s	move.l	d0,BrStart
	move.l	#WT_MARG,BrWarm
	add.l	#WT_MARG,d1			;and run a little past the end
	move.l	d1,BrWrite
	clr.b	BrTurn
.run	bsr	BuildRun
	movem.l	(sp)+,d0-d2
.x	move.l	(sp)+,d4
	rts

* NibStart - a0 -> table, d1 = a position where bit 7 is set: d1 = where
* that nibble became complete. Keeps every register except d1.
NibStart:
	move.l	d2,-(sp)
	moveq.l	#3,d2
.l	subq.l	#1,d1
	bpl.b	.w
	move.l	BitLen,d1
	subq.l	#1,d1
.w	tst.b	(a0,d1.l)
	bpl.b	.back
	subq.w	#1,d2
	bne.b	.l
	bra.b	.x
.back	addq.l	#1,d1
	cmp.l	BitLen,d1
	blo.b	.x
	moveq.l	#0,d1
.x	move.l	(sp)+,d2
	rts

* BitTblDrop - forget every table (a WOZ copy is going). Keeps registers.
BitTblDrop:
	move.l	d0,-(sp)
	moveq.l	#WT_N-1,d0
.l	clr.l	(WtKey.l,d0.w*4)
	clr.l	(WtCnt.l,d0.w*4)
	dbf	d0,.l
	move.w	#-1,BitIdx
	clr.l	BitTbl
	clr.l	BitTrk
	move.l	(sp)+,d0
	rts

*-----------------------------------------------------------------------
* WozBitsLoad - from WozTracks: copy the parsed WOZ (WozBase/WozLen) for
* the Dest drive and point every head position at its bitstream. No
* memory: the drive stays on the nibble model.
WozBitsLoad:
	movem.l	d0-d7/a0-a6,-(sp)
	jsr	DestDrive
	move.w	d1,d7				;d7 = drive
	move.l	WozLen,d0
	moveq.l	#0,d1				;MEMF_ANY
	CALLEXEC AllocVec
	tst.l	d0
	beq	.x
	move.l	d0,a5				;a5 -> the drive's copy
	move.l	d0,(WbCopy.l,d7.w*4)
	move.l	WozBase,a0
	move.l	a5,a1
	move.l	WozLen,d0
	CALLEXEC CopyMem
	move.w	d7,d5
	mulu.w	#WB_POS,d5			;d5 = first table entry
	moveq.l	#0,d6				;d6 = head position (half tracks)
.p	move.w	d6,d0
	add.w	d0,d0				;quarter track
	move.l	WozTmap,a0
	moveq.l	#0,d1
	move.b	(a0,d0.w),d1
	moveq.l	#0,d2				;bits (0 = none)
	sub.l	a1,a1
	cmp.b	#$ff,d1
	beq.b	.st
	move.l	d1,d0
	bsr	WozTrkBits			;a0 -> bitstream in the file, d0 bits
	move.l	d0,d2
	beq.b	.st
	move.l	a0,a1
	sub.l	WozBase,a1
	add.l	a5,a1				;the same place in the copy
.st	move.l	a1,(WbPtr.l,d5.w*4)
	move.l	d2,(WbBits.l,d5.w*4)
	addq.w	#1,d5
	addq.w	#1,d6
	cmp.w	#WB_POS,d6
	blo.b	.p
	move.b	#1,(disk_Woz.l,d7.w)
	clr.l	BitTrk				;(BitTrkSet takes it from here)
	move.l	#BIT_EMPTY,BitLen
	clr.l	BitPos
.x	movem.l	(sp)+,d0-d7/a0-a6
	rts

* WozTrkBits - d0 = TRKS index: a0 -> its bitstream, d0 = bits (0 if none
* or not wholly inside the file). Uses d0-d1/a0.
WozTrkBits:
	cmp.b	#'1',WozVer
	bne.b	.v2
	mulu.w	#6656,d0			;WOZ1: 6656-byte track records
	move.l	WozTrks,a0
	add.l	d0,a0
	moveq.l	#0,d0
	move.b	6649(a0),d0			;bit count (LE word at 6648)
	lsl.w	#8,d0
	move.b	6648(a0),d0
	bra.b	.chk
.v2	move.l	WozTrks,a0			;WOZ2: 8-byte TRK entries
	lea	(a0,d0.w*8),a0
	moveq.l	#0,d1
	move.b	1(a0),d1			;starting block (LE word)
	lsl.w	#8,d1
	move.b	(a0),d1
	move.b	7(a0),d0			;bit count (LE long)
	lsl.l	#8,d0
	move.b	6(a0),d0
	lsl.l	#8,d0
	move.b	5(a0),d0
	lsl.l	#8,d0
	move.b	4(a0),d0
	lsl.l	#8,d1
	add.l	d1,d1				;block * 512
	move.l	WozBase,a0
	add.l	d1,a0
.chk	tst.l	d0
	beq.b	.x
	move.l	d0,d1				;whole bitstream inside the file?
	addq.l	#7,d1
	lsr.l	#3,d1
	add.l	a0,d1
	sub.l	WozBase,d1
	cmp.l	WozLen,d1
	bls.b	.x
	moveq.l	#0,d0
.x	rts

* WozBitsFree - d1.w = drive: forget its WOZ bits (another disk, eject,
* exit). Keeps every register.
WozBitsFree:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	clr.b	(disk_Woz.l,d1.w)
	lea	(WbCopy.l,d1.w*4),a0
	move.l	(a0),d0
	beq.b	.x
	bsr	BitTblDrop			;(tables point into the copy)
	clr.l	(a0)
	move.l	d0,a1
	CALLEXEC FreeVec
.x	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

FreeWozBits:					;at exit: both drives, tables
	movem.l	d0-d2/a0-a1/a6,-(sp)
	moveq.l	#0,d1
	bsr	WozBitsFree
	moveq.l	#1,d1
	bsr	WozBitsFree
	bsr	BitTblDrop
	moveq.l	#WT_N-1,d2
.l	move.l	(WtBuf.l,d2.w*4),d0
	beq.b	.n
	move.l	d0,a1
	move.l	(WtCap.l,d2.w*4),d0
	bsr	TblSize
	CALLEXEC FreeMem
	clr.l	(WtBuf.l,d2.w*4)
	clr.l	(WtCap.l,d2.w*4)
.n	dbf	d2,.l
	movem.l	(sp)+,d0-d2/a0-a1/a6
	rts

	CNOP	0,4
BitTrk		dc.l	0			;current bitstream (0 = empty)
BitLen		dc.l	BIT_EMPTY		;its length in bits
BitPos		dc.l	0			;bit under the head
BitCyc		dc.l	0			;Cycles at BitPos
BitTbl		dc.l	0			;current track's latch table (0: none)
BitNoise		dc.l	0			;  and its noise map
BitTakenPos	dc.l	-1			;where the last nibble read began
BitTakenRaw	dc.l	-1			;  (a $C08C read: position, -1 none)
BitDirtyF	dc.b	0			;a table has a written stretch
BrTurn		dc.b	0			;BuildRun: a full turn, seam check
BrTurns		dc.b	0			;  turns left
BrR		dc.b	0			;  state the turn began in
BrS		dc.b	0
BrH		dc.b	0
	EVEN
BrStart		dc.l	0			;BuildRun: first bit
BrWarm		dc.l	0			;  bits only to settle
BrWrite		dc.l	0			;  bits recorded
WtKey		dcb.l	WT_N,0			;table cache: bitstream
WtLen		dcb.l	WT_N,0			;  its bits
WtBuf		dcb.l	WT_N,0			;  the table (AllocMem, WtCap+16)
WtCap		dcb.l	WT_N,0			;  table size
WtLo		dcb.l	WT_N,0			;  written stretch: first bit
WtCnt		dcb.l	WT_N,0			;  and its bits (0: clean)
WtNext		dc.w	0			;next slot to reuse
BitIdx		dc.w	-1			;current slot (-1: none)
WbCopy		dc.l	0,0			;each drive's copy of its WOZ file
WbPtr		dcb.l	2*WB_POS,0		;bitstream per head position
WbBits		dcb.l	2*WB_POS,0		;and its length (0 = none)
BitZero		dc.w	0			;zero bits in a row
BitRnd		dc.w	$1d2b			;noise generator
disk_Woz	dc.b	0,0			;drive holds a WOZ (bit level)
BitR		dc.b	0			;latch
BitS		dc.b	0			;bits behind a held nibble
BitHold		dc.b	0			;cells the held nibble stays
BitW		dc.b	0			;write shift register
BitTaken	dc.b	0			;the CPU has read the held nibble
BitLive		dc.b	0			;bit by bit after a latch clear
BitQ6Hi		dc.b	0			;Q6 high in read mode: latch clear
	EVEN

*-------------------------------------------------------------------------*
* DiskFormats.s - disk image formats (v1.0)
*
*   DOS order   .dsk .do (and any other name)   143,360 bytes
*   ProDOS order .po                           143,360 bytes
*   Nibble      .nib                           232,960 bytes (35 x $1A00)
*   2IMG        .2mg  64 byte header + DOS, ProDOS or nibble data
*   DDD         name ending '>'  (Compress.s / Decompress.s, unchanged)
*   WOZ         .woz  WOZ1 / WOZ2 (5.25"), read only: each whole track's
*               bitstream is turned into nibbles the way the disk
*               controller's shift register does (two revolutions, the
*               second kept), and the track wraps at its own length
*               (disk_TkLen). Half/quarter tracks and bit timing are lost.
*
* Tracks are stored as raw nibbles, disk_TrackLen ($1A00, the .nib track
* size) bytes each. Sector images fill the first 16*$18A bytes of a track
* (EncodeSector); the rest is $FF sync, written by FillDiskFF.
*-------------------------------------------------------------------------*

	SECTION	APPLEII,CODE

FMT_DOS		equ	0
FMT_PRODOS	equ	1
FMT_NIB		equ	2
FMT_2MG		equ	3
FMT_DDD		equ	4
FMT_WOZ		equ	5

SECTOR_IMG_LEN	equ	143360
NIB_IMG_LEN	equ	35*disk_TrackLen	;232,960
TWOIMG_HDRLEN	equ	64

	CNOP	0,4
*-----------------------------------------------------------------------
* GetExtFormat - disk format from a file name
* Enter: a0 -> name.  Return: d0 = FMT_xxx (DOS when nothing else fits)
*                            d1 = 1 if the name has a disk image extension
GetExtFormat:
	move.l	a0,a1
.end	tst.b	(a1)+
	bne.b	.end
	subq.l	#1,a1				;a1 -> NUL
	move.l	a1,d0
	sub.l	a0,d0				;d0 = length
	beq.b	.dos
	cmp.b	#'>',-1(a1)
	beq.b	.ddd
	cmp.l	#4,d0
	blo.b	.dos
	move.l	-4(a1),d1			;last 4 chars, lower-cased
	or.l	#$00202020,d1			;(leaves the '.' alone)
	cmp.l	#'.nib',d1
	beq	.nib
	cmp.l	#'.2mg',d1
	beq.b	.twomg
	cmp.l	#'.dsk',d1
	beq.b	.dosx
	cmp.l	#'.woz',d1
	beq.b	.woz
	and.l	#$00ffffff,d1
	cmp.l	#'.po'&$00ffffff,d1
	beq.b	.po
	cmp.l	#'.do'&$00ffffff,d1
	beq.b	.dosx
.dos	moveq.l	#FMT_DOS,d0			;unknown name: DOS order, no extension
	moveq.l	#0,d1
	rts
.dosx	moveq.l	#FMT_DOS,d0
	bra.b	.known
.po	moveq.l	#FMT_PRODOS,d0
	bra.b	.known
.nib	moveq.l	#FMT_NIB,d0
	bra.b	.known
.twomg	moveq.l	#FMT_2MG,d0
	bra.b	.known
.ddd	moveq.l	#FMT_DDD,d0
	bra.b	.known
.woz	moveq.l	#FMT_WOZ,d0
.known	moveq.l	#1,d1
	rts

*-----------------------------------------------------------------------
* GetLE32 - little-endian long at a0 -> d0
GetLE32:
	move.b	3(a0),d0
	lsl.l	#8,d0
	move.b	2(a0),d0
	lsl.l	#8,d0
	move.b	1(a0),d0
	lsl.l	#8,d0
	move.b	(a0),d0
	rts

*-----------------------------------------------------------------------
* IdentifyDiskFile - decide what a loaded file is
* Enter: a0 -> file data, d0 = bytes read, a1 -> file name
* Return: d0 = FMT_xxx, -1 if this is not a disk image, or -2 if it is a
*         disk image A2 cannot use (disk name or 2IMG header, wrong size:
*         3.5" and hard disk images); a0 -> start of the track/sector data
IdentifyDiskFile:
	movem.l	d2-d4/a2,-(sp)
	move.l	d0,d2				;d2 = size
	move.l	a0,a2				;a2 -> data
	moveq.l	#1,d4				;d4 = "looks like a disk image"
	cmp.l	#'2IMG',(a2)
	beq	.twomg
	cmp.l	#'WOZ1',(a2)
	beq.b	.woz
	cmp.l	#'WOZ2',(a2)
	beq.b	.woz
	move.l	a1,a0
	bsr	GetExtFormat
	move.l	d0,d3				;d3 = format by name
	move.l	d1,d4
	cmp.l	#NIB_IMG_LEN,d2
	beq	.nib
	cmp.l	#SECTOR_IMG_LEN,d2
	beq.b	.sect
	cmp.l	#FMT_DDD,d3			;DDD files have no fixed size
	beq	.ok
	bra	.no
.nib	moveq.l	#FMT_NIB,d3
	bra	.ok
.sect	bsr	SniffOrder			;ProDOS directory says which order it is?
	tst.l	d0
	bmi.b	.byname
	move.l	d0,d3
	bra	.ok
.byname	cmp.l	#FMT_PRODOS,d3			;.po -> ProDOS order, else DOS order
	beq	.ok
	moveq.l	#FMT_DOS,d3
	bra	.ok

.woz	cmp.l	#$ff0a0d0a,4(a2)
	bne	.no
	move.l	a2,a0
	move.l	d2,d0
	bsr	WozParse
	tst.l	d0
	bne	.no				;not a 5.25" WOZ we can read
	moveq.l	#FMT_WOZ,d3
	bra	.ok

.twomg	lea	$0c(a2),a0			;image format: 0 DOS, 1 ProDOS, 2 nibble
	bsr	GetLE32
	move.l	d0,d3
	cmp.l	#FMT_NIB,d3
	bhi.b	.no
	lea	$18(a2),a0			;data offset
	bsr	GetLE32
	cmp.l	d2,d0
	bhs.b	.no
	move.l	d0,d1
	lea	$1c(a2),a0			;data length
	bsr	GetLE32
	tst.l	d0
	bne.b	.len
	lea	$14(a2),a0			;0: ProDOS block count * 512
	bsr	GetLE32
	lsl.l	#8,d0
	add.l	d0,d0
.len	add.l	d1,a2				;a2 -> data
	add.l	d1,d0
	cmp.l	d2,d0				;must fit in what was read
	bhi.b	.no
	sub.l	d1,d0				;d0 = data length again
	cmp.l	#FMT_NIB,d3
	beq.b	.2nib
	cmp.l	#SECTOR_IMG_LEN,d0
	beq.b	.ok
	bra.b	.no
.2nib	cmp.l	#NIB_IMG_LEN,d0
	beq.b	.ok
.no	moveq.l	#-1,d3
	tst.l	d4
	beq.b	.ok
	moveq.l	#-2,d3
.ok	move.l	d3,d0
	move.l	a2,a0
	movem.l	(sp)+,d2-d4/a2
	rts

*-----------------------------------------------------------------------
* SniffOrder - which sector order a 140K image really is, from ProDOS's
* volume directory (block 2): at file $400 in ProDOS order, at DOS sector 11
* ($B00) in DOS order. Many old archives have the wrong extension.
* Enter: a2 -> image data.  Return: d0 = FMT_PRODOS / FMT_DOS, or -1 (unsure)
SniffOrder:
	lea	$400(a2),a0
	bsr.b	IsVolDir
	move.l	d0,-(sp)			;looks right in ProDOS order (IsVolDir uses d1)
	lea	$b00(a2),a0
	bsr.b	IsVolDir			;d0 = looks right in DOS order
	move.l	(sp)+,d1
	cmp.l	d0,d1
	beq.b	.unsure				;neither (a DOS 3.3 disk) or both
	tst.l	d1
	bne.b	.po
	moveq.l	#FMT_DOS,d0
	rts
.po	moveq.l	#FMT_PRODOS,d0
	rts
.unsure	moveq.l	#-1,d0
	rts

* IsVolDir - a0 -> 512-byte block: ProDOS volume directory key block?
* (prev block 0, storage type $F, name length 1-15, name A-Z then A-Z 0-9 .)
IsVolDir:
	moveq.l	#0,d0
	tst.w	(a0)				;previous block pointer = 0
	bne.b	.no
	move.b	4(a0),d1
	move.b	d1,d0
	and.b	#$f0,d0
	cmp.b	#$f0,d0
	bne.b	.no0
	and.w	#$0f,d1
	beq.b	.no0
	subq.w	#1,d1				;dbf count
	lea	5(a0),a1
	move.b	(a1),d0
	cmp.b	#'A',d0
	blo.b	.no0
	cmp.b	#'Z',d0
	bhi.b	.no0
.ch	move.b	(a1)+,d0
	cmp.b	#'.',d0
	beq.b	.okc
	cmp.b	#'0',d0
	blo.b	.no0
	cmp.b	#'9',d0
	bls.b	.okc
	cmp.b	#'A',d0
	blo.b	.no0
	cmp.b	#'Z',d0
	bhi.b	.no0
.okc	dbf	d1,.ch
	moveq.l	#1,d0
	rts
.no0	moveq.l	#0,d0
.no	rts

*-----------------------------------------------------------------------
* FillDiskFF - fill the whole Dest_Disk_Buffer with $FF (sync)
FillDiskFF:
	move.l	Dest_Disk_Buffer,a0
	move.l	#NIB_IMG_LEN/4-1,d0
	moveq.l	#-1,d1
.lp	move.l	d1,(a0)+
	dbf	d0,.lp
	bra	ResetTkLen			;(every track $1A00 long again)

*-----------------------------------------------------------------------
* LoadDiskImage - build the nibble image in Dest_Disk_Buffer
* Enter: a0 -> image data, d0 = FMT_DOS / FMT_PRODOS / FMT_NIB
LoadDiskImage:
	movem.l	d2-d4/a2-a5,-(sp)
	move.l	a0,a5				;a5 -> source
	move.l	d0,d4				;d4 = format
	cmp.l	#FMT_NIB,d4
	beq	.nib
	cmp.l	#FMT_WOZ,d4
	beq	.woz

	bsr	FillDiskFF
	move.l	#254,D_VolumeNum
	moveq.l	#0,d3				;d3 = track
.trk	moveq.l	#15,d2				;d2 = sector in the file
.sec	move.l	d3,d0
	lsl.l	#8,d0
	lsl.l	#4,d0				;track * $1000
	move.l	d2,d1
	lsl.l	#8,d1				;+ sector * $100
	add.l	d1,d0
	lea	(a5,d0.l),a0
	jsr	Nibbleize			;a0 -> 342 nibble-ized bytes
	move.l	d3,d0
	move.l	d2,d1				;DOS logical sector...
	cmp.l	#FMT_PRODOS,d4
	bne.b	.enc
	lea	ProDosToDos,a1			;...or the one this ProDOS sector maps to
	move.b	(a1,d1.w),d1
.enc	jsr	EncodeSector
	dbf	d2,.sec
	addq.l	#1,d3
	cmp.l	#34,d3
	bls.b	.trk
	bra	.done

.woz	bsr	FillDiskFF
	bsr	WozTracks
	bra	.done

.nib	move.l	Dest_Disk_Buffer,a0		;raw nibbles: straight copy
	move.l	#NIB_IMG_LEN/4-1,d0
.cp	move.l	(a5)+,(a0)+
	dbf	d0,.cp
	bsr	ResetTkLen

.done	movem.l	(sp)+,d2-d4/a2-a5
	rts

*-----------------------------------------------------------------------
* SaveDiskImage - write Src_Disk_Buffer as an image file's contents
* Enter: a0 -> destination buffer (>= NIB_IMG_LEN), d0 = FMT_xxx (not DDD)
* Return: d0 = bytes to write, 0 if the sectors could not be decoded
SaveDiskImage:
	movem.l	d2-d4/a2-a5,-(sp)
	move.l	a0,a5
	move.l	d0,d4
	moveq.l	#0,d0				;WOZ: never written (it would lose
	cmp.l	#FMT_WOZ,d4			;  what the WOZ file has)
	beq	.done
	cmp.l	#FMT_NIB,d4
	beq	.nib
	cmp.l	#FMT_2MG,d4
	bne.b	.sect

	lea	TwoImgHeader,a1			;.2mg: header, then DOS-order sectors
	moveq.l	#TWOIMG_HDRLEN/4-1,d0
.hdr	move.l	(a1)+,(a5)+
	dbf	d0,.hdr
	move.l	a5,a0
	jsr	PlainDiskImage_Save
	tst.l	d0
	beq	.done
	add.l	#TWOIMG_HDRLEN,d0
	bra	.done

.sect	move.l	a5,a0				;DOS order (ReadTrack scans each track)
	jsr	PlainDiskImage_Save
	tst.l	d0
	beq	.done
	cmp.l	#FMT_PRODOS,d4
	bne.b	.done
	moveq.l	#34,d3				;reorder each track for ProDOS
.ptrk	move.l	d3,d0
	lsl.l	#8,d0
	lsl.l	#4,d0
	lea	(a5,d0.l),a2			;a2 -> track in the buffer
	lea	SaveTrackTmp,a1
	move.w	#$1000/4-1,d0
.c1	move.l	(a2)+,(a1)+
	dbf	d0,.c1
	sub.l	#$1000,a2
	moveq.l	#0,d2				;d2 = sector in the file
.psec	lea	ProDosToDos,a1
	moveq.l	#0,d0
	move.b	(a1,d2.w),d0			;DOS sector that holds it
	lsl.l	#8,d0
	lea	SaveTrackTmp,a1
	add.l	d0,a1
	moveq.l	#$100/4-1,d0
.c2	move.l	(a1)+,(a2)+
	dbf	d0,.c2
	addq.l	#1,d2
	cmp.l	#15,d2
	bls.b	.psec
	dbf	d3,.ptrk
	move.l	#SECTOR_IMG_LEN,d0
	bra	.done

.nib	move.l	Src_Disk_Buffer,a0
	move.l	#NIB_IMG_LEN/4-1,d0
.cp	move.l	(a0)+,(a5)+
	dbf	d0,.cp
	move.l	#NIB_IMG_LEN,d0

.done	movem.l	(sp)+,d2-d4/a2-a5
	rts

* ProDOS-order file sector -> DOS 3.3 logical sector (its own inverse)
ProDosToDos	dc.b	0,14,13,12,11,10,9,8,7,6,5,4,3,2,1,15

	CNOP	0,4
* 2IMG header for saving: DOS order, 143,360 bytes of data at offset 64.
* All fields little-endian.
TwoImgHeader:
	dc.b	"2IMG"				;$00 magic
	dc.b	"A2K!"				;$04 creator
	dc.b	TWOIMG_HDRLEN,0			;$08 header size
	dc.b	1,0				;$0A version
	dc.b	FMT_DOS,0,0,0			;$0C image format
	dc.b	0,0,0,0				;$10 flags
	dc.b	0,0,0,0				;$14 ProDOS blocks (0 for DOS order)
	dc.b	TWOIMG_HDRLEN,0,0,0		;$18 data offset
	dc.b	$00,$30,$02,$00			;$1C data length 143,360 = $23000
	dcb.b	TWOIMG_HDRLEN-$20,0		;comment / creator data: none

*-----------------------------------------------------------------------
* ReadDiskFile - d1 = open file: read it into InstTbl_Var (256K), or, for a
* WOZ file that does not fit (half tracks), into a buffer of its own size.
* Return: a0 = ImgBuf = data, d0 = bytes read. FreeDiskFile when done.
ReadDiskFile:
	movem.l	d1-d5/a1/a6,-(sp)
	move.l	d1,d4
	move.l	InstTbl_Var,d2
	move.l	d2,ImgBuf
	move.l	#262140,d3
	CALLDOS	Read
	move.l	d0,d5
	cmp.l	#262140,d5
	bne.b	.x				;fitted
	move.l	InstTbl_Var,a0
	cmp.w	#'WO',(a0)
	bne.b	.x
	cmp.b	#'Z',2(a0)
	bne.b	.x
	move.l	d4,d1				;size: seek to the end and back
	moveq.l	#0,d2
	moveq.l	#OFFSET_END,d3
	CALLDOS	Seek
	move.l	d4,d1
	moveq.l	#0,d2
	moveq.l	#OFFSET_BEGINNING,d3
	CALLDOS	Seek				;d0 = old position = size
	move.l	d0,ImgSize
	ble.b	.x
	moveq.l	#0,d1				;MEMF_ANY
	CALLEXEC AllocVec
	tst.l	d0
	beq.b	.x				;no memory: the first 256K it is
	move.l	d0,ImgBuf
	move.l	d0,ImgAlloc
	move.l	d4,d1
	move.l	d0,d2
	move.l	ImgSize,d3
	CALLDOS	Read
	move.l	d0,d5
.x	move.l	ImgBuf,a0
	move.l	d5,d0
	movem.l	(sp)+,d1-d5/a1/a6
	rts

FreeDiskFile:
	move.l	ImgAlloc,d0
	beq.b	.x
	move.l	d0,a1
	CALLEXEC FreeVec
	clr.l	ImgAlloc
	move.l	InstTbl_Var,ImgBuf
.x	rts

	CNOP	0,4
ImgBuf		dc.l	0
ImgAlloc	dc.l	0
ImgSize		dc.l	0

*-----------------------------------------------------------------------
* WozParse - a0 -> WOZ file, d0 = bytes read: find INFO, TMAP and TRKS.
* Return: d0 = 0 usable (5.25" disk), -1 not.
WozParse:
	movem.l	d2-d4/a2-a3,-(sp)
	move.l	a0,a3
	move.l	a0,WozBase
	move.l	d0,WozLen
	clr.l	WozInfo
	clr.l	WozTmap
	clr.l	WozTrks
	move.b	3(a3),WozVer			;'1' or '2'
	moveq.l	#12,d2				;first chunk
.ch	move.l	d2,d0
	addq.l	#8,d0
	cmp.l	WozLen,d0
	bhi.b	.end
	lea	(a3,d2.l),a2			;chunk header: id, size (LE)
	lea	4(a2),a0
	bsr	GetLE32
	move.l	d0,d4
	cmp.l	WozLen,d4
	bhi.b	.end				;nonsense size: stop
	lea	8(a2),a1			;chunk data
	cmp.l	#'INFO',(a2)
	bne.b	.c1
	move.l	a1,WozInfo
.c1	cmp.l	#'TMAP',(a2)
	bne.b	.c2
	move.l	a1,WozTmap
.c2	cmp.l	#'TRKS',(a2)
	bne.b	.c3
	move.l	a1,WozTrks
.c3	addq.l	#8,d2
	add.l	d4,d2
	bra.b	.ch
.end	tst.l	WozInfo
	beq.b	.fail
	tst.l	WozTmap
	beq.b	.fail
	tst.l	WozTrks
	beq.b	.fail
	move.l	WozInfo,a0
	cmp.b	#1,1(a0)			;disk type 1 = 5.25"
	bne.b	.fail
	tst.b	2(a0)				;INFO: write protected
	sne	WozWP				;  (SetDiskProt takes it)
	moveq.l	#0,d0
	bra.b	.x
.fail	moveq.l	#-1,d0
.x	movem.l	(sp)+,d2-d4/a2-a3
	rts

*-----------------------------------------------------------------------
* WozTracks - nibbles for the parsed WOZ into the Dest_Disk_Buffer drive
* (already $FF, lengths reset): whole tracks 0-34 into the disk buffer
* (an empty slot takes the nearest quarter/half track), then half tracks
* t+0.5 whose data differs from track t into that drive's half-track
* buffer (disk_HalfBuf, allocated on first use), lengths in disk_HalfLen.
WozTracks:
	movem.l	d2-d7/a2-a6,-(sp)
	bsr	TkLenTbl
	move.l	a0,a6				;a6 -> whole-track lengths
	moveq.l	#0,d7				;track
.t	move.w	d7,d0
	lsl.w	#2,d0				;quarter track t*4
	lea	WozOfsW,a1
	bsr	WozIdx
	move.w	d0,(WozWIdx.l,d7.w*2)		;(-1: none)
	bmi.b	.nx
	move.l	d7,d1
	mulu.w	#disk_TrackLen,d1
	move.l	Dest_Disk_Buffer,a3
	add.l	d1,a3
	bsr	WozDecode
	tst.w	d6
	beq.b	.nx
	move.w	d6,(a6,d7.w*2)			;the track wraps here
.nx	addq.w	#1,d7
	cmp.w	#35,d7
	blo.b	.t

	bsr	HalfLenTbl
	move.l	a0,a5				;a5 -> half-track lengths
	moveq.l	#0,d7				;half track d7 + 0.5
.h	move.w	d7,d0
	lsl.w	#2,d0
	addq.w	#2,d0				;quarter track t*4+2
	lea	WozOfsH,a1
	bsr	WozIdx
	bmi.b	.hn
	cmp.w	(WozWIdx.l,d7.w*2),d0
	beq.b	.hn				;same data as the track below
	bsr	HalfBufPtr			;a3 -> this drive's half buffer
	beq.b	.hn				;(no memory: whole tracks only)
	move.l	d7,d1
	mulu.w	#disk_TrackLen,d1
	add.l	d1,a3
	bsr	WozDecode
	tst.w	d6
	beq.b	.hn
	move.w	d6,(a5,d7.w*2)
.hn	addq.w	#1,d7
	cmp.w	#34,d7
	blo.b	.h
	jsr	WozBitsLoad			;bit-level copy (WozBits.s)
	bsr	RefreshTkLen
	movem.l	(sp)+,d2-d7/a2-a6
	rts

WozOfsW	dc.b	0,1,-1,2,-2,$7f			;whole track: itself, then neighbours
WozOfsH	dc.b	0,1,-1,$7f			;half track: itself or a quarter off
	EVEN

* WozIdx - d0 = quarter track, a1 -> offsets ($7F ends): first TMAP entry
* with data -> d0 = TRKS index, or -1 (flags set from d0.w).
WozIdx:
	movem.l	d1-d2/a0,-(sp)
	move.w	d0,d2
.q	move.b	(a1)+,d0
	cmp.b	#$7f,d0
	beq.b	.none
	ext.w	d0
	add.w	d2,d0
	bmi.b	.q
	cmp.w	#160,d0
	bhs.b	.q
	move.l	WozTmap,a0
	move.b	(a0,d0.w),d1
	cmp.b	#$ff,d1
	beq.b	.q
	moveq.l	#0,d0
	move.b	d1,d0
	bra.b	.x
.none	moveq.l	#-1,d0
.x	movem.l	(sp)+,d1-d2/a0
	tst.w	d0
	rts

* WozDecode - d0 = TRKS index, a3 -> destination: bitstream -> nibbles
* through a shift register, two revolutions, the second kept.
* -> d6.w = nibbles (0 if none). Uses d0-d6/a0/a2/a4.
WozDecode:
	moveq.l	#0,d6
	cmp.b	#'1',WozVer
	bne.b	.v2
	mulu.w	#6656,d0			;WOZ1: 6656-byte track records
	move.l	WozTrks,a2
	add.l	d0,a2				;a2 -> bitstream
	moveq.l	#0,d5
	move.b	6649(a2),d5			;bit count (LE word at 6648)
	lsl.w	#8,d5
	move.b	6648(a2),d5
	bra.b	.chk
.v2	move.l	WozTrks,a0			;WOZ2: 8-byte TRK entries
	lea	(a0,d0.w*8),a0
	moveq.l	#0,d1
	move.b	1(a0),d1			;starting block (LE word)
	lsl.w	#8,d1
	move.b	(a0),d1
	lea	4(a0),a0
	bsr	GetLE32				;bit count
	move.l	d0,d5
	lsl.l	#8,d1
	add.l	d1,d1				;* 512
	move.l	WozBase,a2
	add.l	d1,a2				;a2 -> bitstream
.chk	tst.l	d5
	beq.b	.x
	move.l	d5,d0				;whole bitstream inside the file?
	addq.l	#7,d0
	lsr.l	#3,d0
	add.l	a2,d0
	move.l	WozBase,d1
	add.l	WozLen,d1
	cmp.l	d1,d0
	bhi.b	.x
	moveq.l	#0,d4				;shift register
	moveq.l	#2-1,d3				;two revolutions, keep the second
.pass	move.l	a2,a4
	move.l	d5,d2				;bits left in this revolution
.byte	move.b	(a4)+,d1
	moveq.l	#8-1,d0
.bit	add.b	d1,d1				;next bit (first = bit 7) -> X
	addx.b	d4,d4				;into the shift register
	bpl.b	.nb				;bit 7 not set yet
	tst.w	d3
	bne.b	.clr				;first revolution: only syncing up
	cmp.w	#disk_TrackLen,d6
	bhs.b	.clr
	move.b	d4,(a3,d6.w)
	addq.w	#1,d6
.clr	moveq.l	#0,d4
.nb	subq.l	#1,d2
	beq.b	.pend
	dbf	d0,.bit
	bra.b	.byte
.pend	dbf	d3,.pass
.x	rts

*-----------------------------------------------------------------------
* DestDrive - d1 = 0/1, the drive Dest_Disk_Buffer belongs to
DestDrive:
	move.l	a0,-(sp)
	moveq.l	#0,d1
	move.l	Dest_Disk_Buffer,a0
	cmp.l	disk_Buffer2,a0
	bne.b	.x
	moveq.l	#1,d1
.x	move.l	(sp)+,a0
	rts

* TkLenTbl / HalfLenTbl - a0 -> that drive's whole / half track lengths
TkLenTbl:
	move.l	d1,-(sp)
	lea	disk_TkLen,a0
	bra.b	LenTbl
HalfLenTbl:
	move.l	d1,-(sp)
	lea	disk_HalfLen,a0
LenTbl	bsr.b	DestDrive
	tst.w	d1
	beq.b	.x
	lea	35*2(a0),a0
.x	move.l	(sp)+,d1
	rts

* HalfBufPtr - a3 -> the Dest drive's half-track buffer (allocated now
* if needed), 0 if there is no memory for it (Z set then).
HalfBufPtr:
	movem.l	d0-d1/a0-a1/a6,-(sp)
	bsr.b	DestDrive
	lea	disk_HalfBuf,a3
	lea	(a3,d1.w*4),a3
	tst.l	(a3)
	bne.b	.got
	move.l	a3,-(sp)
	move.l	#35*disk_TrackLen,d0
	move.l	#MEMF_PUBLIC,d1
	CALLEXEC AllocMem
	move.l	(sp)+,a3
	move.l	d0,(a3)
.got	move.l	(a3),a3
	movem.l	(sp)+,d0-d1/a0-a1/a6
	cmp.w	#0,a3				;(cmpa: flags from a3)
	rts

* FreeHalfBufs - at exit
FreeHalfBufs:
	movem.l	d0-d2/a0-a2/a6,-(sp)
	lea	disk_HalfBuf,a2
	moveq.l	#2-1,d2
.l	move.l	(a2),d0
	beq.b	.n
	move.l	d0,a1
	move.l	#35*disk_TrackLen,d0
	CALLEXEC FreeMem
	clr.l	(a2)
.n	addq.l	#4,a2
	dbf	d2,.l
	movem.l	(sp)+,d0-d2/a0-a2/a6
	jmp	FreeWozBits			;and the WOZ bit copies

* ResetTkLen - Dest drive: every track $1A00 long, no half tracks
ResetTkLen:
	move.l	d1,-(sp)
	bsr	DestDrive
	jsr	WozBitsFree			;(a WOZ there before: bits gone)
	move.l	(sp)+,d1
	bsr	TkLenTbl
	moveq.l	#35-1,d0
.l	move.w	#disk_TrackLen,(a0)+
	dbf	d0,.l
	bsr	HalfLenTbl
	moveq.l	#35-1,d0
.h	clr.w	(a0)+
	dbf	d0,.h
;	(fall through)
* RefreshTkLen - track data and length for the current head position
* again (after a disk was loaded or ejected)
RefreshTkLen:
	clr.l	disk_TkStrt
	jmp	NewTkSet

	CNOP	0,4
WozBase		dc.l	0
WozLen		dc.l	0
WozInfo		dc.l	0
WozWP		dc.b	0,0		;the WOZ just read says write protected
WozTmap		dc.l	0
WozTrks		dc.l	0
disk_HalfBuf	dc.l	0,0			;half-track nibbles, drive 1 / 2
disk_TkLen	dcb.w	2*35,disk_TrackLen	;nibbles per track, drive 1 then 2
disk_HalfLen	dcb.w	2*35,0			;nibbles per half track (0 = none)
WozWIdx		dcb.w	35,-1			;(WozTracks: TRKS index per track)
disk_CurLen	dc.w	disk_TrackLen		;current drive + track
WozVer		dc.b	0
	EVEN

	SECTION	A2KBSS,BSS
SaveTrackTmp	ds.b	$1000

	SECTION	APPLEII,CODE

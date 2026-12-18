	include	"lvo/intuition_lib.i"
CALLINT	MACRO
	move.l	_IntuitionBase,a6
	jsr	_LVO\1(a6)
	ENDM
INTNAME	MACRO
	dc.b	"intuition.library",0
	ENDM

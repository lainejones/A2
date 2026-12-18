	include	"lvo/potgo_lib.i"
CALLPOTGO	MACRO
	move.l	_PotgoBase,a6
	jsr	_LVO\1(a6)
	ENDM

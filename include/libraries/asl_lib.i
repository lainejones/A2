	include	"lvo/asl_lib.i"
CALLASL	MACRO
	move.l	_AslBase,a6
	jsr	_LVO\1(a6)
	ENDM

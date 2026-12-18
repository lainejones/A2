	include	"lvo/exec_lib.i"
CALLEXEC	MACRO
	move.l	(4).w,a6
	jsr	_LVO\1(a6)
	ENDM
EXECNAME	MACRO
	dc.b	"exec.library",0
	ENDM

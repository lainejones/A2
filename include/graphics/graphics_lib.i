	include	"lvo/graphics_lib.i"
CALLGRAF	MACRO
	move.l	_GfxBase,a6
	jsr	_LVO\1(a6)
	ENDM
GRAFNAME	MACRO
	dc.b	"graphics.library",0
	ENDM

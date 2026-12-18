    STRUCT palette_t
text    byte
title   byte
cursor  byte
value   byte
success byte
error   byte
warning byte
meter   byte
empty   byte
border  byte
    ENDS
    MODULE theme
; Physical key colours stay recognizable on either background.
ivory equ #38
ebony equ #07
accidental_down equ #30
day:    palette_t #38,#39,#0f,#39,#20,#17,#30,#39,#3f,7
night:  palette_t #07,#05,#28,#06,#04,#42,#06,#45,#00,0
current: palette_t
index: db 0
apply:
    ld a,(index)
    or a
    ld hl,day
    jr z,.copy
    ld hl,night
.copy:
    ld de,current
    ld bc,palette_t
    ldir
    ld a,(current.border)
    out (#fe),a
    ret
    ENDMODULE

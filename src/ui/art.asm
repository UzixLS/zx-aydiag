    module art
; A 24x8 pulse and a matching divider in the title strip.
brand:
    ld hl,pulse
    ld de,#4008
    ld b,8
.line:
    push de
    ld a,(hl)
    ld (de),a
    inc hl : inc e
    ld a,(hl)
    ld (de),a
    inc hl : inc e
    ld a,(hl)
    ld (de),a
    inc hl
    pop de
    inc d
    djnz .line
    ret
pulse:
    db 0,0,0
    db #07,#c0,0
    db #04,#40,0
    db #04,#40,0
    db #fc,#47,#ff
    db #00,#44,0
    db #00,#7c,0
    db 0,0,0
intro:
    INK theme.current.title
    ; One height per column instead of a 1120-byte bitmap.
    ld l,#22
.grid:
    ld h,#54
    ld (hl),#80
    ld bc,32
    add hl,bc
    ld (hl),#80
    add hl,bc
    ld (hl),#88
    add hl,bc
    ld (hl),#80
    add hl,bc
    ld (hl),#80
    ld a,l
    sub 127
    ld l,a
    cp #3e
    jr c,.grid
    ld ix,trace
    ld b,224
    ld c,20
    ld e,#80
.column:
    ld a,(ix)
    inc ix
    or a
    jr z,.gap
    ld d,a
    cp c
    jr c,.up
    ld a,c
    ld c,d
    jr .range
.up:
    ld d,c
    ld c,a
.range:
    inc d
.line:
    push af
    and 7
    add a,#50
    ld h,a
    pop af
    push af
    and #38
    add a,a
    add a,a
    ld l,a
    ld a,224
    sub b
    rrca : rrca : rrca
    and 31
    add a,#22
    add a,l
    ld l,a
    ld a,(hl)
    or e
    ld (hl),a
    pop af
    cp d
    jr z,.next
    inc a
    jr .line
.gap:
    ld c,20
.next:
    rrc e
    djnz .column
    ld hl,#5800+17*32
    ld b,5*32
    call ui.fill
    INK theme.current.text
    TEXT 15,2,"Build"
    ATXY 15,9
    ld de,version
    ld b,21
.char:
    ld a,(de)
    or a
    ret z
    call ui.char
    inc de
    djnz .char
    ret
version: db VERSION_DEF,0
trace:
    lua allpass
        dofile("lua/scope.lua")
    endlua
    assert $-trace == 224

; A thin separator below the page title.
rule:
    ld hl,#4482                 ; cell (2,4)
    ld b,28
    ld a,#ff
.loop:
    ld (hl),a
    inc l
    djnz .loop
    INK theme.current.title
    ld hl,#5882
    ld b,28
    jp ui.fill
    endmodule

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
    ld hl,trace
    ld de,#5022                 ; cell (2,17)
    ld b,5
.row:
    push bc
    ld b,8
.line:
    push bc
    push de
    ld bc,28
    ldir
    pop de
    inc d
    pop bc
    djnz .line
    ld a,d
    sub 8
    ld d,a
    ld a,e
    add a,32
    ld e,a
    pop bc
    djnz .row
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
    assert $-trace == 28*40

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

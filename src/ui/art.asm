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
    call midi_io.enter
    call scope
    jp playlist.home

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

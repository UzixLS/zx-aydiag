    module mod_view
draw:
    TEXT 6,2,"MOD"
    ld de,mod_player.title
    ATXY 6,7
    ld b,20
    call playlist.text
    ld a,(dac_music.outputs_count)
    cp 4
    ld de,dac_music.quad
    jr z,.labels
    cp 2
    ld de,dac_music.stereo
    jr z,.labels
    ld de,mono
.labels:
    ATXY 13,2
    call ui.print
    TEXT 14,2,"Ch 1   Ch 4   Ch 2   Ch 3"
    ld a,(core.finished)
    or a
    ret nz
lamps:
    ld de,mod_player.notes
    ld ix,indicators
    ld c,4
.loop:
    ld a,(de)
    and 15
    ld b,a
    inc de
    ld a,(de)
    or b
    ld a,(theme.current.text)
    jr z,.paint
    ld a,(theme.current.success)
.paint:
    ld (ui.ink),a
    ld h,high (#5800+14*32)
    ld l,(ix)
    ld b,4
    call ui.fill
    inc de : inc de : inc de
    inc ix
    dec c
    jr nz,.loop
    ret
indicators: db #c2,#d0,#d7,#c9
mono: db " A      A      A      A",0
    endmodule

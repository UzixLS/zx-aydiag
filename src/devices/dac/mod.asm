; ProTracker stereo pairs are 1+4 and 2+3. Keep all three output
; layouts at 76 T before returning to the mixer. B is always #FF.
    module mod_output
route:
    ld hl,(dac.ports)
    ld a,(hl)
    ld (mono_port+1),a
    ld (left+1),a
    ld (port_a+1),a
    inc hl
    ld a,(hl)
    ld (right+1),a
    ld (port_b+1),a
    inc hl
    ld a,(hl)
    ld (port_c+1),a
    inc hl
    ld a,(hl)
    ld (port_d+1),a
    ld a,(dac_music.outputs_count)
    ld hl,mono
    dec a
    jr z,.set
    ld hl,stereo
    dec a
    jr z,.set
    ld hl,quad
.set:
    ld (mod_mixer.send+1),hl
    ret

mono:
    ld a,d : add a,l : rra
    ld d,a
    ld a,e : add a,h : rra
    add a,d : rra
mono_port:
    ld c,0 : out (c),a
    ld a,0 : ld a,0 : ld a,0
    jp mod_mixer.tail
stereo:
    ld a,d : add a,l : rra
left:
    ld c,0 : out (c),a
    ld a,e : add a,h : rra
right:
    ld c,0 : out (c),a
    ld a,0 : ld a,0
    jp mod_mixer.tail
quad:
port_a:
    ld c,0 : out (c),d
port_b:
    ld c,0 : out (c),l
port_c:
    ld c,0 : out (c),e
port_d:
    ld c,0 : out (c),h
    jp mod_mixer.tail
    endmodule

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

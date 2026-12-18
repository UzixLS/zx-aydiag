; Music test owns its playlist and plays the whole selected DAC profile.
; Generator channel selection is private to the generator and Sweep.
    module dac_music
track: db 0,0,0             ; One position per output layout
outputs_count: db 0
is_mod: db 0
mod_ext: db "mod"
wav_ext: db "wav"
filter:
    call playlist.matches
    ret z
    push de
    ld de,wav_ext
    call playlist.matches
    jr z,.wav
.done:
    pop de
    ret
.wav:
    ; Leave damaged files visible for pcm.init to report as Invalid file.
    call playlist.peek
    jr nz,.include
    ld a,(playlist.preview+22)
    cp 2
    jr z,.layout
    cp 4
    jr nz,.include
.layout:
    ld hl,outputs_count
    cp (hl)
    jr .done
.include:
    xor a
    jr .done
init:
    call outputs.init
    xor a
    ld (is_mod),a
    ld hl,track
    ld a,(dac.channel_field+field_t.max)
    inc a
    ld (dac.current),a
    cp 1
    jr z,.layout
    inc hl
    cp 3
    ld a,2
    jr z,.layout
    inc hl
    ld a,4
.layout:
    ld (outputs_count),a
    ld a,(disk_mode)
    or a
    jr nz,.disk
    ld (playlist.valid),a
    ld hl,embedded_size
    ld (playlist.size),hl
    jp mod_test.init
.disk:
    ld de,mod_ext
    ld bc,filter
    call playlist.filtered
    ld a,(playlist.valid)
    or a
    ret z
    xor a
    ld (playlist.valid),a
    ld a,(playlist.extension)
    and #df
    cp 'W'
    jp z,pcm.init
    jp mod_test.init
stop:
    call synth.stop
    call playlist.home
    jp outputs.close
step:
    call playlist.key
    jr z,.continue
    call stop
    jp init
.continue:
    ld a,(playlist.valid)
    or a
    ret z
    ld a,(is_mod)
    or a
    jp nz,mod_test.step
    ld hl,(pcm.remain)
    ld a,h
    or l
    ret nz
    jp core.finish
draw:
    call playlist.draw
    INK theme.current.title
    TEXT 6,2,"                          "
    TEXT 8,18,"    "
    TEXT 10,2,"                         "
    TEXT 13,2,"                       "
    TEXT 14,2,"                          "
    INK theme.current.value
    ATXY 8,2
    ld a,(outputs.profile)
    ld de,outputs.profiles
    call ui.choice
    ld a,(playlist.valid)
    or a
    ret z
    ld a,(dac.current)
    dec a
    ld de,dac.masks
    ATXY 8,18
    call ui.choice
    INK theme.current.title
    ld a,(is_mod)
    or a
    jr z,.wav
    call mod_test.draw
    jr .sides
.wav:
    TEXT 6,2,"PCM 1ch 8bit      Hz"
    ATXY 6,6
    ld a,(pcm.header+22)
    add a,'0'
    call ui.char
    ld de,(#c018)
    ATXY 6,15
    call ui.number
.sides:
    INK theme.current.title
    ATXY 10,2
    jp outputs.sides
stereo: db " A      A      B      B",0
quad:   db " A      B      C      D",0

    endmodule

; Keep track control resident. A stop may unmap the decoder at any point.
    module mod_test
init:
    ld de,(playlist.size)
    ld hl,1084+1024-1
    or a
    sbc hl,de
    ret nc
    call mod_io.working
    call mod_player.init
    jp c,playlist.home
    ld a,1
    ld (dac_music.is_mod),a
    ld (playlist.valid),a
    call dac.open
    ld hl,mod_mixer.pump
    ld (core.pump),hl
    ret

step:
    ld hl,(mod_mixer.remaining)
    ld a,h : or l
    ret nz
    call mod_player.step
    jr c,.bad
    jp nz,mod_view.lamps
    jp core.finish
.bad:
    xor a
    ld (playlist.valid),a
    jp core.unavailable

draw:
    ld a,(core.finished)
    or a
    jp z,mod_view.draw
    call mod_io.working
    call mod_view.draw
    jp playlist.home
    endmodule

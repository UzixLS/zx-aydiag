; Music test owns its playlist and plays the whole selected DAC profile.
; Generator channel selection is private to the generator and Sweep.
    module dac_music
track: db 0,0,0             ; One position per output layout
outputs_count: db 0
kind: db 0                   ; WAV, AD4, RTTTL, MOD
mod_ext: db "mod"
ad4_ext: db "ad4"
wav_ext: db "wav"
; Every output supports MOD. AD4 requires at least two channels.
filter:
    call playlist.matches
    ret z
    push de
    ld de,wav_ext
    call playlist.matches
    jr z,.wav
    ld a,(outputs_count)
    cp 2
    jr c,.done
    ld de,ad4_ext
    call playlist.matches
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
    ld (kind),a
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
    ld a,(outputs_count)
    dec a
    jr z,.mono
    ld hl,dac_song
    jr .score
.mono:
    ld a,2
    ld (kind),a
    call dac.sine_output
    ld hl,bp_song
    jp rtttl.init.start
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
    cp 'M'
    jp z,mod_test.init
    ld hl,(playlist.size)
    ld de,#c00
    or a
    sbc hl,de
    ret nz
    ld hl,(#c0c0)
    ld de,#4441
    or a
    sbc hl,de
    ret nz
    ld hl,(#c0c2)
    ld de,#0134
    or a
    sbc hl,de
    ret nz
    ld a,(outputs_count)
    dec a
    ret z
    ld hl,#c000
.score:
    ld a,1
    ld (playlist.valid),a
    ld (kind),a
    push hl
    call dac.open
    pop hl
    jp four.init
stop:
    call synth.stop
    call playlist.home
    jp outputs.close
step:
    ld a,(kind)
    cp 2
    jp z,rtttl.step
    call playlist.key
    jr z,.continue
    call stop
    jp init
.continue:
    ld a,(playlist.valid)
    or a
    ret z
    ld a,(kind)
    or a
    jr nz,.score
    ld hl,(pcm.remain)
    ld a,h
    or l
    ret nz
    jp core.finish
.score:
    cp 3
    jp z,mod_test.step
    call four.step
    jp lamps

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
    ld a,(kind)
    or a
    jr z,.wav
    dec a
    jr z,.score
    cp 2
    jr nz,.rtttl
    call mod_test.draw
    jp .sides
.rtttl:
    TEXT 6,2,"RTTTL / sine"
    ret
.score:
    TEXT 6,2,"4 voices"
    ld a,(four.base)
    ld d,a
    ld e,#c4
    ATXY 6,12
    ld b,16
    call playlist.text
    ld a,(outputs_count)
    cp 4
    ld de,stereo
    jr nz,.labels
    ld de,quad
.labels:
    ATXY 13,2
    call ui.print
    TEXT 14,2,"Lead   Bass   Keys   Drums"
    call lamps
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

; Only recolour the four labels at row boundaries, outside the audio loop.
lamps:
    ld a,(core.finished)
    or a
    ret nz
    ld hl,(four.cursor)
    ld de,-4
    add hl,de
    ex de,hl
    ld hl,#5800+14*32+2
    ld c,4
.loop:
    ld a,(de)
    inc de
    or a
    ld a,(theme.current.text)
    jr z,.paint
    ld a,(theme.current.success)
.paint:
    ld (ui.ink),a
    ld b,5
    call ui.fill
    inc hl : inc hl
    dec c
    jr nz,.loop
    ret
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
    ld a,3
    ld (dac_music.kind),a
    ld a,1
    ld (playlist.valid),a
    call mod_output.route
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

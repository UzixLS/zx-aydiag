; Canonical 44-byte WAV header. One unsigned byte per sample at 8 kHz.
    module pcm
track: db 0
pointer: dw 0
remain: dw 0
init:
    ld a,(disk_mode)
    or a
    jr nz,.disk
    call dac.sine_output
    ld hl,bp_song
    jp rtttl.init.start
.disk:
    call outputs.init
    ld hl,track
    ld de,"CV"
    call playlist.load
    ld a,(playlist.valid)
    or a
    ret z
    xor a
    ld (playlist.valid),a
    ld hl,(playlist.size)
    ld de,44
    or a
    sbc hl,de
    ret c
    ret z
    ld de,(#c028)
    or a
    sbc hl,de
    ret nz
    ld ix,#c000
    ld a,(ix+42)
    or (ix+43)
    ret nz
    ld hl,header
    ld b,40
.loop:
    ld a,(hl)
    cp #ff
    jr z,.skip
    cp (ix)
    ret nz
.skip:
    inc ix : inc hl
    djnz .loop
    ld hl,#c02c
.start:
    ld (pointer),hl
    ld (remain),de
    ld a,1
    ld (playlist.valid),a
    call dac.quiet
    xor a
    ld (dac.current),a
    call dac.route
    ld hl,synth.slots
    ld de,slots
    ld bc,16
    ldir
    ld hl,delays
    ld a,(cpu_index)
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ld (delay+1),a
    ld hl,pump
    ld (core.pump),hl
    ret
header: db "RIFF",#ff,#ff,#ff,#ff,"WAVEfmt "
    dd 16
    dw 1,1
    dd 8000,8000
    dw 1,8
    db "data"
delays: db 17,17,17,44,99,208
stop:
    call synth.stop
    ld a,(playlist.valid)
    or a
    ret z
    jp dac.quiet
step:
    ld a,(disk_mode)
    or a
    jp z,rtttl.step
    call playlist.key
    jr z,.continue
    call stop
    jp init
.continue:
    ld a,(playlist.valid)
    or a
    ret z
    ld hl,(remain)
    ld a,h
    or l
    ret nz
    jp core.finish

; 168 + 16 * delay, independent of number of enabled output slots.
pump:
    ld a,(var_input_key_last)
    or a
    jp nz,core.wait_frame
    di
    ld hl,(pointer)
    ld de,(remain)
.sample:
    ld a,(hl)
    inc hl
    ld b,#ff
slots:
    block 16,0
    dec de
    ld a,d
    or e
    jp z,leave
    xor a
    in a,(#fe)
    and 31
    cp 31
    jr nz,leave
delay:
    ld a,1
.wait:
    dec a
    jr nz,.wait
    jp pump.sample
leave:
    ld (pointer),hl
    ld (remain),de
    ei
    ret
draw:
    call playlist.draw
    INK theme.current.title
    ld a,(disk_mode)
    or a
    jr z,.sine
    TEXT 6,2,"PCM  8 bit / 8000 Hz"
    jr .profile
.sine:
    TEXT 6,2,"RTTTL / sine"
.profile:
    INK theme.current.value
    ATXY 8,2
    ld a,(outputs.profile)
    ld de,outputs.profiles
    call ui.choice
    ld a,(dac.current)
    or a
    ret z
    dec a
    ld de,dac.masks
    ATXY 8,18
    jp ui.choice
    endmodule

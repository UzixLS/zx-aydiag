    module dac_listen
position: db 0
total: db 0
init:
    call synth.init
    call sine
    call outputs.selected_ports
    call outputs.count_ports
    add a,a
    ld (total),a
    call outputs.start
    xor a
    ld (position),a
    call note
    jp synth.start

; Fixed half-scale sine, independent of generator settings.
sine:
    ld hl,waves.sine
    ld de,synth.wave
.loop:
    ld a,(hl)
    srl a
    add a,64
    ld (de),a
    inc hl
    inc e
    jr nz,.loop
    ret

step:
    ld a,(synth.elapsed)
    or a
    ret z
    ld hl,position
    inc (hl)
    ld a,(total)
    cp (hl)
    jp z,core.finish
    call core.refresh
note:
    ld hl,(outputs.active_ports)
    call outputs.neutral
    ld hl,(outputs.active_ports)
    ld a,(position)
    srl a
    ld e,a : ld d,0
    add hl,de
    ld c,(hl)
    xor a
    call synth.install
    ld a,(position)
    rra
    ld hl,440
    jr nc,.tune
    ld hl,1000
.tune:
    call synth.tune
    ld hl,(synth.rate)
    srl h : rr l
    ld (synth.duration),hl
    ret
stop equ dac.stop
draw:
    ld a,(core.finished)
    or a
    ret nz
    INK theme.current.text
    ATXY 5,2
    call outputs.sides
    TEXT 8,2,"Channel"
    TEXT 10,2,"Frequency Hz"
    INK theme.current.value
    ld a,(position)
    srl a
    add a,'A'
    ATXY 8,18
    call ui.char
    ld de,(synth.actual)
    ATXY 10,18
    jp ui.number
    endmodule

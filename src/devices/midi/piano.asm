    module midi_keys
init:
    call midi_tx.open
    jp c,core.unavailable
    ld hl,change
    ld bc,12*256+108
    ld a,13
    call piano.init
    ld hl,release
    ld (piano.reset),hl
    call midi_panel.set_program
    jp midi.check
release:
    or a
    jp z,midi_tx.release
    jp midi_tx.panic
change:
    ld a,h
    or l
    ld e,0
    ld a,#80
    jp z,midi_panel.send
    ld a,(midi_panel.velocity)
    ld e,a
    ld a,#90
    jp midi_panel.send
step:
    call piano.step
    ld a,(core.state)
    cp 2
    ret nz
    jp midi.check
draw:
    ld a,(midi_port.error)
    or a
    jp nz,midi_view.error
    INK theme.current.text
    TEXT 4,2,"Channel   Program   Velocity"
    TEXT 7,2,"First key"
    INK theme.current.value
    ATXY 5,2
    ld de,(midi_panel.channel)
    call ui.number
    ATXY 5,12
    ld de,(midi_panel.program)
    call ui.number
    ATXY 5,22
    ld de,(midi_panel.velocity)
    call ui.number
    jp piano.keyboard
    endmodule

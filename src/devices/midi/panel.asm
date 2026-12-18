    module midi_panel
channel: dw 1
program: dw 0
note: dw 60
velocity: dw 100
controller: dw 7
cc_value: dw 100
bend: dw 8192
stride: dw 0
playing: dw 0
blank: dw empty
empty: dw 0
rows:
    field_t tchannel,channel,16,0
    field_t tprogram,program,127,0,fields.increments
    field_t tnote,note,127,0,fields.increments
    field_t tvelocity,velocity,127,0,fields.increments
    field_t tcontroller,controller,127,0,fields.increments
    field_t tcc,cc_value,127,0,fields.increments
    field_t tbend,bend,16383,0
    field_t fields.step_name,stride,3,fields.steps
    field_t tnote,playing,1,core.boolean
    field_t tpanic,empty,0,blank
tchannel: db "Channel",0
tprogram: db "Program",0
tnote: db "Note",0
tvelocity: db "Velocity",0
tcontroller: db "Controller",0
tcc: db "CC value",0
tbend: db "Pitch bend",0
tpanic: db "Panic",0

init:
    call midi_tx.open
    jp c,core.unavailable
    ld hl,rows
    ld a,10
    jp fields.init

step:
    ld a,(var_input_key)
    or a
    ret z
    cp INPUT_KEY_ACT
    jr z,action
    cp INPUT_KEY_DOWN
    jp nc,fields.key
    ld a,(fields.index)
    cp 8
    ret nc
    cp 7
    jr z,.edit
    ; A note-off must still use the old channel and key.
    or a
    jr z,.silence
    cp 2
    jr nz,.edit
.silence:
    ld a,(playing)
    or a
    call nz,toggle
.edit:
    ld hl,(fields.step_size)
    push hl
    ld hl,(stride)
    ld (fields.step_size),hl
    call fields.key
    pop hl
    ld (fields.step_size),hl
    ld hl,channel
    call minimum
    ld hl,velocity
    call minimum
    jr changed
minimum:
    ld a,(hl)
    or a
    ret nz
    inc (hl)
    ret
action:
    call core.suppress
    ld a,(fields.index)
    ld de,actions
    call ui.lookup
    ex de,hl
    call core.invoke
changed:
    call core.refresh
    jp midi.check

actions: dw core.noop,set_program,toggle,toggle,core.noop,cc,pitch,advance,toggle,panic
advance:
    ld a,(stride)
    inc a
    and 3
    ld (stride),a
    ret
set_program:
    ld a,(program)
    ld d,a
    ld a,#c0
    jr send
cc:
    ld a,(controller)
    ld d,a
    ld a,(cc_value)
    ld e,a
    ld a,#b0
    jr send
pitch:
    ld de,(bend)
    sla e : rl d
    srl e
    ld a,e
    ld e,d : ld d,a
    ld a,#e0
    jr send
panic:
    xor a
    ld (playing),a
    jp midi_tx.panic
toggle:
    ld a,(note)
    ld d,a
    ld a,(playing)
    xor 1
    ld (playing),a
    ld e,0
    jr nz,.on
    ld a,#80
    jr send
.on:
    ld a,(velocity)
    ld e,a
    ld a,#90
send:
    ld hl,channel
    add a,(hl)
    dec a
    jp midi_tx.message

draw:
    ld a,(midi_port.error)
    or a
    jp nz,midi_view.error
    ld a,(fields.previous)
    inc a
    push af
    call fields.draw
    pop af
    jr nz,.data
    INK theme.current.cursor
    TEXT 22,1,"ENTER Send/Note   SPACE Back "
    INK theme.current.text
    TEXT 17,2,"Last TX"
.data:
    ld a,2
    call value_ink
    ATXY 7,18
    ld a,(note)
    call midi_view.note
    ld a,8
    call value_ink
    ATXY 13,18
    ld a,(playing)
    ld de,core.boolean
    call ui.choice
    ld a,' '
    call ui.char
    INK theme.current.value
    ATXY 17,18
    ld a,(midi_tx.last)
    or a
    jr nz,.packet
    TEXT 17,18,"--"
    ret
.packet:
    call ui.hex
    inc l
    ld a,(midi_tx.last+1)
    call ui.hex
    inc l
    ld a,(midi_tx.last)
    and #e0
    cp #c0
    jr z,.short
    ld a,(midi_tx.last+2)
    jp ui.hex
.short:
    call ui.literal
    db "  ",0
    ret
value_ink:
    ld hl,fields.index
    cp (hl)
    INK theme.current.value
    ret nz
    INK theme.current.cursor
    ret
    endmodule

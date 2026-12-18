    module ay_edit
layout: editor_t 0,16,heading,paint,write,ay.silence
init:
    call ay.probe
    ld hl,layout
    call editor.init
snapshot:
    ld d,0
    ld hl,editor.written
.loop:
    call ay.get
    ld (hl),a
    inc hl
    inc d
    ld a,d
    cp 16
    jr nz,.loop
    jp core.refresh

step:
    ld a,(hex_mode)
    or a
    jp nz,editor.step
    ld a,(var_input_key)
    or a
    jr nz,.key
    ; The port input pins can change while the editor is open.
    ld a,15
    call editor.row
    ld a,16
    jp editor.row
.key:
    and INPUT_KEY_LEFT | INPUT_KEY_RIGHT
    jp z,editor.step
    ld a,(editor.index)
    or a
    jp nz,editor.step
    ld a,(ay.active)
    cp 3
    ret nz
    ld a,(ay.chip)
    xor 1
    call ay.select
    jp snapshot

write:
    jr c,.raw
    ld c,a
    ld a,d
    cp 7
    jr z,.full
    cp 14
    jr nc,.full
    call ay.mask_for
    and c
    jr .raw
.full:
    ld a,c
.raw:
    ld (hl),a
    jp ay.raw

heading:
    INK theme.current.warning
    TEXT 23,1,"R7.6-7 / RE / RF: external I/O"
    INK theme.current.title
    TEXT 4,2,"Reg   Set  Read  Bits"
    INK theme.current.text
    TEXT 3,2,"PSG"
    ld a,(ay.chip)
    inc a
    call ui.nibble
    xor a
    jp editor.row

paint:
    ld a,'R'
    call ui.char
    ld a,c
    call ui.nibble
    ld l,8
    ld a,e
    call ui.hex
    ld d,c
    call ay.get
    cp e
    jr z,.equal
    INK theme.current.warning
.equal:
    ld l,13
    push af
    call ui.hex
    pop af
    ld l,19
    jp ui.binary
    endmodule

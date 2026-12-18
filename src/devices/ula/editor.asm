    module ula_edit
layout: editor_t 1,1,heading,paint,write,off
init:
    ld hl,layout
    call editor.init
    xor a
    ld (editor.stride),a          ; single-bit toggle
off:
    xor a
    jr put

; Explicit HEX input sets only the selected sound bit. O/P toggle it.
write:
    push af
    call ula.mask
    ld d,a
    pop af
    jr c,.raw
    xor d
.raw:
    and d
put:
    call ula.put
    ld (editor.written),a
    ret

heading:
    ld a,(ula.device)
    ld de,ula.devices
    call editor.output_heading
    INK theme.current.text
    TEXT 8,2,"Only the sound bit changes"
    ret
paint:
    ld a,#fe
    call editor.port
    call ui.literal
    db "Bit ",0
    ld a,(ula.device)
    ld c,a
    ld a,4
    sub c
    jp ui.nibble
    endmodule

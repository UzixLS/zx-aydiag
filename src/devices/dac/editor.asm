    module dac_edit
layout: editor_t 1,0,heading,paint,write,outputs.close
init:
    ld hl,layout
    call editor.init
    call outputs.selected_ports
    call outputs.count_ports
    ld (layout+editor_t.count),a
    ld de,#8080
    ld (editor.written),de
    ld (editor.written+2),de
    jp outputs.start

write:
    ld (hl),a
    ld b,0 : ld c,d
    ld hl,(outputs.active_ports)
    add hl,bc
    ld c,(hl)
    jp outputs.put

heading:
    ld a,(outputs.profile)
    ld de,outputs.profiles
    call editor.output_heading
    INK theme.current.text
    ATXY 11,2
    jp outputs.sides

paint:
    push hl
    ld hl,(outputs.active_ports)
    add hl,bc
    ld a,(hl)
    pop hl
    push bc
    call editor.port
    pop bc
    ld a,'A'
    add a,c
    jp ui.char
    endmodule

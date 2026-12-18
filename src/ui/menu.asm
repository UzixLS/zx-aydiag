; Menu view consumes the active list and cursor maintained by core.
    module menu_ui
show:
    call ui.clear
    xor a
    ld (core.count),a
    ld a,(core.state)
    or a
    jr nz,.device
    TEXT 2,2,"AUDIO DIAGNOSTICS"
    ld ix,registry
    ld bc,device_t
    call core.append
    ld ix,core.root_options
    jr .options
.device:
    ld ix,(core.device)
    ld e,(ix+device_t.name)
    ld d,(ix+device_t.name+1)
    ATXY 2,2
    call ui.print
    ld l,(ix+device_t.tests)
    ld h,(ix+device_t.tests+1)
    push hl : pop ix
    ld bc,test_t
    call core.append
    ld ix,(core.device)
    ld l,(ix+device_t.options)
    ld h,(ix+device_t.options+1)
    push hl : pop ix
.options:
    ld a,(core.count)
    ld (core.split),a
    ld bc,option_t
    call core.append
    ld a,(core.state)
    or a
    jr z,.root
    call ports
    jr .footer
.root:
    ld a,(core.count)
    cp 10
    call c,art.intro
.footer:
    INK theme.current.cursor
    TEXT 22,1,"Q/A Move   O/P Page   ENTER Go"
    INK theme.current.text
    TEXT 23,1,"SPACE Back"
    ld a,(cpu_index)
    ld de,core.clock_names
    ATXY 23,18
    call ui.choice
    call art.rule
highlight:
    xor a
    ld (core.one_row),a
    ld a,(core.selected)
    and #f0
    ld c,a
.row:
    ld a,c
    ld de,core.entries
    call ui.lookup
    push de : pop ix
    ld a,c
    and #0f
    ld b,a
    ld a,(core.split)
    cp c
    ld a,b
    jr z,.opt
    jr nc,.y
.opt:
    inc a
.y:
    add a,5
    ld h,a
    ld l,2
    push bc
    push hl
    INK theme.current.text
    ld a,h
    call ui.stripe
    pop hl
    pop bc
    ld e,(ix+0)
    ld d,(ix+1)
    call ui.print
    ld a,(core.split)
    cp c
    jr z,.value
    jr nc,.cursor
.value:
    ld a,(ix+option_t.count)
    or a
    jr z,.cursor
    INK theme.current.value
    ld e,(ix+option_t.addr)
    ld d,(ix+option_t.addr+1)
    ld a,(de)
    ld e,(ix+option_t.values)
    ld d,(ix+option_t.values+1)
    ld l,18
    call ui.choice
    call pad_value
.cursor:
    ld a,(core.selected)
    cp c
    jr nz,.next
    push bc
    INK theme.current.cursor
    ld a,h
    call ui.stripe
    pop bc
.next:
    ld a,(core.one_row)
    or a
    ret nz
    inc c
    ld a,c
    and #0f
    ret z
    ld a,(core.count)
    cp c
    jp nz,.row
    ret

; The device supplies only the value. The menu owns placement, colour
; and cleanup on entry, return from a test or a device option change.
ports:
    ld ix,(core.device)
    ld l,(ix+device_t.ports)
    ld h,(ix+device_t.ports+1)
    ld a,h
    or l
    ret z
    push hl
    INK theme.current.text
    TEXT 3,2,"Ports"
    INK theme.current.value
    ld l,18
    pop ix
    call .render
    jr pad_value
.render:
    jp (ix)

; Overwrite only the unused tail of the 12-column value field.
pad_value:
    ld a,l
    cp 30
    ret nc
    ld a,' '
    call ui.char
    jr pad_value
    endmodule

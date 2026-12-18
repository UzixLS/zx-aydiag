; Register editor presentation. Navigation normally redraws only the
; two cursor rows. The address and register details belong to the device.
    module editor
header:
    INK theme.current.cursor
    ld a,(stride)
    or a
    jr nz,.byte
    TEXT 22,1,"ENTER Hex    O/P Toggle  SPACE"
    ret
.byte:
    TEXT 22,1,"ENTER Hex/Step  O/P +/-  SPACE"
    INK theme.current.text
    TEXT 3,21,"Step #"
    ld a,(stride)
    jp ui.hex

draw:
    call header
    ld ix,(layout)
    ld l,(ix+editor_t.heading)
    ld h,(ix+editor_t.heading+1)
    call core.invoke
    ld ix,(layout)
    ld b,(ix+editor_t.count)
    ld a,b
    cp capacity+1
    jr c,.start
    ld b,page_size
.start:
    ld a,(top)
.loop:
    ld ix,(layout)
    inc a
    push af
    push bc
    cp (ix+editor_t.count)
    jr c,.valid
    jr z,.valid
    ; Tail of the shorter final page.
    call screen_y
    ld h,a : ld l,1
    INK theme.current.text
    ld b,30
.blank:
    ld a,' '
    call ui.char
    djnz .blank
    jr .next
.valid:
    call row
.next:
    pop bc
    pop af
    djnz .loop
    ret

screen_y:
    ld hl,top
    sub (hl)
    add a,4
    ret
current:
    ld a,(index)
row:
    ld c,a
    ld a,(index)
    cp c
    INK theme.current.text
    jr nz,.plain
    INK theme.current.cursor
.plain:
    ld a,c
    or a
    ld a,3
    jp z,ui.stripe
    ld a,c
    call screen_y
    push bc
    push af
    call ui.stripe
    pop af
    pop bc
    ld h,a : ld l,2
    dec c
    ld b,0
    ; C = zero-based row, E = value, HL = screen position.
    ld ix,(layout)
    ld e,(ix+editor_t.paint)
    ld d,(ix+editor_t.paint+1)
    push de
    push hl
    ld hl,written
    add hl,bc
    ld e,(hl)
    pop hl
    ret

; Shared by devices without hardware readback. A/DE select a device
; name. Paint the actual output latch in HEX and binary, never a read.
output_heading:
    INK theme.current.text
    ATXY 3,2
    call ui.choice
    INK theme.current.warning
    TEXT 23,1,"WRITE ONLY   Last byte sent"
    INK theme.current.title
    TEXT 4,2,"Addr  Set  Bits      Function"
    ret
port:
    push af
    ld a,'#'
    call ui.char
    pop af
value:
    call ui.hex
    ld l,8
    ld a,e
    call ui.hex
    ld l,13
    ld a,e
    call ui.binary
    ld l,23
    ret
    endmodule

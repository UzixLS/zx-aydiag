; Rows are numbered 1..count. An optional selector occupies row 0.
; The device owns the heading, row contents, writes and stop procedure.
    STRUCT editor_t
first   byte
count   byte
heading word
paint   word
write   word
stop    word
    ENDS

    module editor
name: db "Register editor",0
layout: dw 0
index: db 0
top: db 0
stride: db 1
high_digit: db 0
capacity equ 16
page_size equ 12
max_rows equ page_size*2
written: block max_rows,0

; HL = editor_t. Device init also fills written with known initial values.
init:
    ld (layout),hl
    xor a
    ld (top),a
    inc a
    ld (index),a
    ld (stride),a
    ret
stop:
    xor a
    ld (hex_mode),a
    ld ix,(layout)
    ld l,(ix+editor_t.stop)
    ld h,(ix+editor_t.stop+1)
    jp (hl)

step:
    ld a,(var_input_key)
    or a
    ret z
    ld c,a
    ld a,(hex_mode)
    or a
    ld a,c
    jp nz,typing
    cp INPUT_KEY_ACT
    jr nz,.move
    ld a,(index)
    or a
    ret z
    ld a,1
    ld (hex_mode),a
    call core.suppress
    INK theme.current.cursor
    TEXT 22,1,"Type two HEX digits  Q Cancel "
    call cell
    call ui.literal
    db "__",0
    ret
.move:
    cp INPUT_KEY_DOWN
    jr z,.vertical
    cp INPUT_KEY_UP
    jr nz,.edit
.vertical:
    ld ix,(layout)
    ld a,(index)
    ld b,(ix+editor_t.count)
    inc b
    call ui.navigate
    cp (ix+editor_t.first)
    ret c
    cp c
    ret z
    ld (index),a
    ; A long register list fills two pages. Only replace the entire
    ; list across a page boundary. Within a page repaint just two rows.
    ld b,a
    ld a,(ix+editor_t.count)
    cp capacity+1
    jr c,.same
    ld a,b
    cp page_size+1
    sbc a,a
    cpl
    and page_size
    ld hl,top
    cp (hl)
    jr z,.same
    ld (hl),a
    jp core.refresh
.same:
    ld a,c
    call row
    jp current
.edit:
    ld a,(index)
    or a
    ret z
    call slot
    ld a,(var_input_key)
    cp INPUT_KEY_LEFT
    ld a,(stride)
    jr nz,.plus
    neg
.plus:
    add a,(hl)
    or a
    call send
    jp current

cell:
    INK theme.current.warning
    ld a,(index)
    call screen_y
    ld h,a : ld l,8
    ret

; Commit only after the second digit. An empty Enter toggles the step.
typing:
    cp INPUT_KEY_UP
    jr z,.cancel
    cp INPUT_KEY_ACT
    jr nz,.digit
    ld a,(hex_mode)
    cp 1
    jr nz,.cancel
    ld a,(stride)
    or a
    jr z,.cancel
    xor 17
    ld (stride),a
    jr .cancel
.digit:
    bit 6,a
    ret z
    and 15
    ld c,a
    ld a,(hex_mode)
    cp 2
    jr z,.low
    ld a,c
    rlca : rlca : rlca : rlca
    ld (high_digit),a
    ld a,2
    ld (hex_mode),a
    call cell
    ld a,c
    jp ui.nibble
.low:
    call slot
    ld a,(high_digit)
    or c
    scf
    call send
.cancel:
    xor a
    ld (hex_mode),a
    call core.suppress
    call header
    jp current

slot:
    ld a,(index)
    dec a
    ld e,a
    ld d,0
    ld hl,written
    add hl,de
    ld d,e
    ret
; A = proposed byte, carry = explicit HEX entry, D = zero-based row,
; HL = address of its shadow. The backend records the byte it sends.
send:
    ld ix,(layout)
    ld c,(ix+editor_t.write)
    ld b,(ix+editor_t.write+1)
    push bc
    ret

    endmodule

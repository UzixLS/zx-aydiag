; Word fields with optional value tables. One shared editor for all generators.
    STRUCT field_t
name word
addr word
max word
choices word
strides word 0
    ENDS
    module fields
base: dw 0
count: db 0
index: db 0
resume_index: db 0
previous: db #ff
step_size: dw 0
step_name: db "Adjust step",0
steps: dw s1,s10,s100,s1000
s1: db "1",0
s10: db "10",0
s100: db "100",0
s1000: db "1000",0
increments: dw 1,10,100,1000
; HL = descriptor table, A = number of visible rows
init:
    ld (base),hl
    ld (count),a
    ld a,(resume_index)
    ld (index),a
    xor a
    ld (resume_index),a
    dec a
    ld (previous),a
    ret
locate:
    ld l,a : ld h,0
    add hl,hl
    ld e,l : ld d,h
    add hl,hl : add hl,hl : add hl,de
    ld de,(base)
    add hl,de
    push hl : pop ix
    ret

; Carry on a value change, Z is unspecified.
key:
    ld a,(var_input_key)
    or a
    ret z
    cp INPUT_KEY_RIGHT
    jr z,.edit
    cp INPUT_KEY_LEFT
    jr z,.edit
    ld a,(count)
    ld b,a
    ld a,(index)
    call ui.navigate
    ld (index),a
    call core.refresh
    or a
    ret
.edit:
    ld a,(index)
    call locate
    ld e,(ix+field_t.addr)
    ld d,(ix+field_t.addr+1)
    push de
    ex de,hl
    ld e,(hl) : inc hl : ld d,(hl)
    push de
    ld e,(ix+field_t.strides)
    ld d,(ix+field_t.strides+1)
    ld a,d
    or e
    jr nz,.stride
    ; A small numeric field can also opt in with an explicit stride table.
    ld e,1
    ld a,(ix+field_t.max+1)
    or a
    jr z,.small
    ld de,increments
.stride:
    ld a,(step_size)
    call ui.lookup
.small:
    pop hl
    ld c,(ix+field_t.max)
    ld b,(ix+field_t.max+1)
    ld a,(var_input_key)
    cp INPUT_KEY_LEFT
    jr z,.minus
    add hl,de
    jr c,.over
    push hl
    or a
    sbc hl,bc
    pop hl
    jr c,.save
    jr z,.save
.over:
    ld a,(ix+field_t.choices+1)
    or a
    jr z,.max
.zero:
    ld hl,0
    jr .save
.minus:
    or a
    sbc hl,de
    jr nc,.save
    ld a,(ix+field_t.choices+1)
    or a
    jr z,.zero
.max:
    ld h,b : ld l,c
.save:
    pop de
    ex de,hl
    ld (hl),e : inc hl : ld (hl),d
    scf
    ret

draw:
    ld a,(previous)
    cp #ff
    jr z,.full
    ld c,a
    ld a,(index)
    cp c
    jr z,.change
    ; Cursor motion changes only attributes, never the glyphs or samples.
    ld a,c
    add a,5
    INK theme.current.text
    push af
    call ui.stripe
    pop af
    ld h,a
    ld l,18
    call ui.attr
    ld b,12
    INK theme.current.value
    call ui.fill
    ld a,(index)
    ld (previous),a
    add a,5
    INK theme.current.cursor
    jp ui.stripe
.change:
    call locate
    ld a,c
    add a,5
    ld h,a
    push bc
    push hl
    jp row.value
.full:
    ld a,(index)
    ld (previous),a
    ld c,0
.loop:
    call row
    inc c
    ld a,(count)
    cp c
    jr nz,.loop
    INK theme.current.cursor
    TEXT 22,1,"ENTER Run/Stop    SPACE Back"
    INK theme.current.text
    TEXT 23,1,"Q/A Select    O/P Adjust"
    ret
row:
    ld a,c
    call locate
    ld a,c
    add a,5
    ld h,a
    ld l,2
    push bc
    push hl
    INK theme.current.text
    push af
    call ui.stripe
    pop af
    ld h,a : ld l,2
    ld e,(ix+field_t.name)
    ld d,(ix+field_t.name+1)
    call ui.print
.value:
    ld a,(ix+field_t.choices+1)
    or a
    jr z,.numeric
    ld l,18
    ld de,spaces
    call ui.print
.numeric:
    ld l,18
    INK theme.current.value
    ld c,(ix+field_t.addr)
    ld b,(ix+field_t.addr+1)
    ld a,(bc)
    ld e,a
    inc bc
    ld a,(bc)
    ld d,a
    ld a,(ix+field_t.choices+1)
    or a
    jr z,.number
    ld a,e
    ld e,(ix+field_t.choices)
    ld d,(ix+field_t.choices+1)
    call ui.choice
    jr .next
.number:
    call ui.number
.next:
    pop hl
    pop bc
    ld a,(index)
    cp c
    jr nz,.more
    push bc
    INK theme.current.cursor
    ld a,h
    call ui.stripe
    pop bc
.more:
    ret
spaces: db "            ",0
status:
    or a
    jr z,.idle
    INK theme.current.success
    TEXT 20,2," RUNNING "
    ret
.idle:
    INK theme.current.warning
    TEXT 20,2," STOPPED "
    ret
    endmodule

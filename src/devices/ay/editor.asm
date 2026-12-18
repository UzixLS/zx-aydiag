    module editor
index: db 0
stride: db 1
written: block 16,0
init:
    call ay.probe
    ld a,1
    ld (index),a
    ld (stride),a
snapshot:
    ld d,0
    ld hl,written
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
    ld a,(var_input_key)
    or a
    jr nz,.input
    ; The port input pins can change while the editor is open.
    ld a,15
    call row
    ld a,16
    jp row
.input:
    cp INPUT_KEY_ACT
    jr nz,.move
    ld a,(stride)
    xor 17
    ld (stride),a
    call core.suppress
    jp core.refresh
.move:
    cp INPUT_KEY_DOWN
    jr z,.vertical
    cp INPUT_KEY_UP
    jr nz,.edit
.vertical:
    ld a,(index)
    push af
    ld b,17
    call ui.navigate
    ld (index),a
    pop af
    or a
    jp z,core.refresh
    call row
    ld a,(index)
    or a
    jp z,core.refresh
    jp row
.edit:
    ld a,(index)
    or a
    jr nz,.reg
    ld a,(ay.active)
    cp 3
    ret nz
    ld a,(ay.chip)
    xor 1
    call ay.select
    jp snapshot
.reg:
    dec a
    ld d,a
    ld c,a : ld b,0
    ld hl,written
    add hl,bc
    ld a,(var_input_key)
    cp INPUT_KEY_LEFT
    ld a,(stride)
    jr nz,.plus
    neg
.plus:
    add a,(hl)
    ld c,a
    ld a,d
    cp 7
    jr z,.raw
    cp 14
    jr nc,.raw
    call ay.mask_for
    and c
    ld c,a
.raw:
    ld a,c
    ld (hl),a
    call ay.raw
    ld a,(index)
    jp row
draw:
    INK theme.current.text
    TEXT 3,2,"PSG"
    ld a,(ay.chip)
    inc a
    call ui.nibble
    TEXT 3,10,"Step #"
    ld a,(stride)
    call ui.hex
    INK theme.current.title
    TEXT 4,2,"Reg   Set  Read   Bits"
    ld a,(index)
    or a
    jr nz,.normal
    INK theme.current.cursor
.normal:
    ld a,3
    call ui.stripe
    ld a,1
.loop:
    push af
    call row
    pop af
    inc a
    cp 17
    jr nz,.loop
    INK theme.current.cursor
    TEXT 22,1,"ENTER Step   O/P Edit   SPACE"
    INK theme.current.warning
    TEXT 23,1,"R7.6-7 / RE / RF: external I/O"
    ret
row:
    ld c,a
    ld a,(index)
    cp c
    INK theme.current.text
    jr nz,.plain
    INK theme.current.cursor
.plain:
    ld a,c
    add a,4
    push bc
    push af
    call ui.stripe
    pop af
    pop bc
    ld h,a
    ld l,2
    ld a,'R'
    call ui.char
    dec c
    ld a,c
    call ui.nibble
    ld b,0
    ld de,written
    push hl
    ex de,hl
    add hl,bc
    ld e,(hl)
    pop hl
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

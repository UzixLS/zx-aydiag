    module editor
index: db 0
stride: db 1
high_digit: db 0
stop:
    xor a
    ld (hex_mode),a
    jp ay.silence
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
    ld a,(hex_mode)
    or a
    jp nz,typing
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
    ld a,(index)
    or a
    ret z
    ld a,1
    ld (hex_mode),a
    call core.suppress
    INK theme.current.cursor
    TEXT 22,1,"Type two HEX digits  Q Cancel "
    ld a,(index)
    add a,4
    ld h,a : ld l,8
    INK theme.current.warning
    call ui.literal
    db "__",0
    ret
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
; Commit the entire byte on the second digit, even for narrow registers.
; An empty Enter toggles the nudge step without writing anything.
typing:
    ld a,(var_input_key)
    or a
    ret z
    cp INPUT_KEY_UP
    jr z,.cancel
    cp INPUT_KEY_ACT
    jr nz,.digit
    ld a,(hex_mode)
    cp 1
    jr nz,.cancel
    ld a,(stride)
    xor 17
    ld (stride),a
    call core.suppress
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
    ld a,(index)
    add a,4
    ld h,a : ld l,8
    INK theme.current.warning
    ld a,c
    jp ui.nibble
.low:
    ld a,(high_digit)
    or c
    ld c,a
    ld a,(index)
    dec a
    ld d,a
    ld hl,written
    ld e,a
    push de
    ld d,0
    add hl,de
    pop de
    ld a,c
    ld (hl),a
    call ay.raw
.cancel:
    xor a
    ld (hex_mode),a
    call core.suppress
    call header
    ld a,(index)
    jp row
header:
    INK theme.current.cursor
    TEXT 22,1,"ENTER Hex/Step  O/P +/-  SPACE"
    INK theme.current.text
    TEXT 3,2,"PSG"
    ld a,(ay.chip)
    inc a
    call ui.nibble
    TEXT 3,10,"Step #"
    ld a,(stride)
    jp ui.hex
draw:
    call header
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

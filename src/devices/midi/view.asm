    module midi_view
error:
    INK theme.current.error
    ld a,(midi_port.error)
    cp 1
    jr nz,.busy
    TEXT 20,2,"ShamaZX: no ACK     "
    ret
.busy:
    TEXT 20,2,"ShamaZX: TX timeout "
    ret
; A = MIDI note, HL = screen position. Middle C is C4, key 60.
note:
    push af
    ld b,0
.oct:
    cp 12
    jr c,.name
    sub 12
    inc b
    jr .oct
.name:
    add a,a
    ld e,a : ld d,0
    push hl
    ld hl,notes
    add hl,de
    ex de,hl
    pop hl
    ld a,(de)
    call ui.char
    inc de
    ld a,(de)
    cp ' '
    call nz,ui.char
    ld a,b
    or a
    jr nz,.positive
    ld a,'-'
    call ui.char
    ld b,2
.positive:
    ld a,b
    add a,'0'-1
    call ui.char
    ld a,' '
    call ui.char
    pop af
number:
    ld e,a : ld d,0
    jp ui.number
notes: db "C C#D D#E F F#G G#A A#B "

; A resting channel shows ten dots. Redraw only bars whose level changed.
previous: block 16
meters:
    INK theme.current.title
    TEXT 10,2,"CHANNELS             VELOCITY"
    ld c,0
.loop:
    call position
    ld a,c
    inc a
    push bc
    call number
    pop bc
    ld b,0
    ld hl,previous
    add hl,bc
    ld (hl),#ff
    call position
    ld a,l
    add a,3
    ld l,a
    call ui.attr
    ld b,10
    INK theme.current.meter
    call ui.fill
    INK theme.current.title
    inc c
    bit 4,c
    jr z,.loop
    jp update
position:
    ld a,c
    and 7
    add a,12
    ld h,a
    ld l,2
    bit 3,c
    ret z
    ld l,17
    ret
silent:
    ld hl,midi_tx.levels
    ld b,16
.loop:
    ld (hl),0
    inc hl
    djnz .loop
update:
    ld c,0
.channel:
    ld b,0
    ld hl,midi_tx.levels
    add hl,bc
    ld a,(hl)
    ld d,a
    sub 8
    jr nc,.store
    xor a
.store:
    ld (hl),a
    ld hl,previous
    add hl,bc
    ld a,d
    cp (hl)
    jr z,.next
    ld (hl),a
    call position
    ld a,l
    add a,3
    ld l,a
    call ui.attr
    ld a,h
    rlca : rlca : rlca
    and #18
    or #41
    ld h,a
    ld b,10
    ld e,0
.cell:
    push hl
    ld a,e
    cp d
    sbc a,a
    and #7e
    ld (hl),a
    inc h
    ld (hl),a
    inc h
    push af
    or #18
    ld (hl),a
    pop af
    inc h
    ld (hl),a
    inc h
    ld (hl),a
    pop hl
    inc l
    ld a,e
    add a,13
    ld e,a
    djnz .cell
.next:
    inc c
    bit 4,c
    jr z,.channel
    ret
    endmodule

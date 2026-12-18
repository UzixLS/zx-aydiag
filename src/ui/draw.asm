    MACRO ATXY row,col
    ld hl,((row)<<8)+(col)
    ENDM
    MACRO TEXT row,col,msg
    ATXY row,col
    call ui.literal
    db msg,0
    ENDM
    MACRO INK role
    assert role >= theme.current && role < theme.current+palette_t
    call ui.inks + (role-theme.current)*ui.ink_size
    ENDM

; HL = row:column. Printing advances L and preserves BC.
    module ui
ink: db 0
; Share one AF-preserving setter per palette role across all screens.
ink_size equ 9
inks:
    dup palette_t, role_id
    push af
    ld a,(theme.current + role_id)
    ld (ink),a
    pop af
    ret
    edup
    assert $-inks == palette_t*ink_size
clear:
    ld hl,#4000
    ld de,#4001
    ld bc,6144
    ld (hl),0
    ldir
    ld a,(theme.current.text)
    ld (ink),a
    ld (hl),a
    ld bc,767
    ldir
    INK theme.current.cursor
    ld hl,#5800
    ld b,32
    call fill
    TEXT 0,1,"AYDiag"
    call art.brand
    TEXT 0,15,"ZX SPECTRUM 128K"
    ld hl,#5800+22*32
    ld b,32
    call fill
    INK theme.current.title
    ret

; Colour B characters from HL (attribute address).
fill:
    ld a,(ink)
.loop:
    ld (hl),a
    inc hl
    djnz .loop
    ret

; Shade the inside 30 columns of row A.
stripe:
    ld h,a
    ld l,1
    call attr
    ld b,30
    jp fill

attr:
    ld a,h
    rrca : rrca : rrca
    ld h,a
    and #e0
    or l
    ld l,a
    ld a,h
    and 3
    or #58
    ld h,a
    ret

char:
    push bc
    push de
    push hl
    cp 32
    jr c,.space
    cp 128
    jr c,.ok
.space:
    ld a,32
.ok:
    ld l,a
    ld h,0
    add hl,hl : add hl,hl : add hl,hl
    ld de,#3c00
    add hl,de
    ex de,hl
    pop hl
    push hl
    call attr
    ld a,(ink)
    ld (hl),a
    ld a,h
    rlca : rlca : rlca
    and #18
    or #40
    ld h,a
    dup 8
    ld a,(de)
    ld (hl),a
    inc de
    inc h
    edup
    pop hl
    inc l
    pop de
    pop bc
    ret

literal:
    pop de
    call print
    push de
    ret
print:
    ld a,(de)
    inc de
    or a
    ret z
    call char
    jr print

; DE = pointer table, A = index. Returns DE = item.
lookup:
    push hl
    ld l,a : ld h,0
    add hl,hl : add hl,de
    ld e,(hl) : inc hl : ld d,(hl)
    pop hl
    ret
choice:
    call lookup
    jp print

hex:
    push af
    rrca : rrca : rrca : rrca
    call nibble
    pop af
nibble:
    and 15
    add a,#90
    daa
    adc a,#40
    daa
    jp char

binary:
    ld b,8
.bit:
    rlca
    push af
    ld a,'0'
    adc a,0
    call char
    pop af
    djnz .bit
    ret

; DE = unsigned 16-bit value. Fixed 5-column field.
; Left-justify editable values, overwriting any old trailing digits.
number:
    ld a,l
    add a,5
    ld (limit+1),a
    call decimal.digits
.pad:
limit:
    ld a,0
    cp l
    ret z
    ld a,' '
    call char
    jr limit
decimal:
    xor a
    ld (limit+1),a
.digits:
    xor a
    ld bc,10000
    call .digit
    ld bc,1000
    call .digit
    ld bc,100
    call .digit
    ld bc,10
    call .digit
    ld a,e
    add a,'0'
    jp char
.digit:
    push af
    ex de,hl
    ld a,'0'-1
.sub:
    inc a
    or a
    sbc hl,bc
    jr nc,.sub
    add hl,bc
    ex de,hl
    ld c,a
    pop af
    or a
    jr nz,.show
    ld a,c
    cp '0'
    jr nz,.show
    ld a,(limit+1)
    or a
    jr nz,.skip
    ld a,' '
    call char
.skip:
    xor a
    ret
.show:
    ld a,c
    call char
    ld a,1
    ret

; A = selection, B = row count. Move within list, left/right jump
; to its edges. A on entry is the selection, zero based.
navigate:
    ld c,a
    ld a,(var_input_key)
    cp INPUT_KEY_RIGHT
    jr z,.bottom
    cp INPUT_KEY_LEFT
    jr z,.top
    cp INPUT_KEY_DOWN
    jr z,.next
    cp INPUT_KEY_UP
    ld a,c
    ret nz
    or a
    ret z
    dec a
    ret
.next:
    ld a,c
    inc a
    cp b
    ret c
.bottom:
    ld a,b
    dec a
    ret
.top:
    xor a
    ret

done:
    INK theme.current.cursor
    TEXT 22,1,"ENTER Repeat       SPACE Back "
    ret
back:
    INK theme.current.cursor
    TEXT 22,1,"                  SPACE Back "
    ret
    endmodule

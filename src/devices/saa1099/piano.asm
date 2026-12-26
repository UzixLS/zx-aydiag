    module saa_keys
octaves: db 0,0,0
init:
    call saa.prepare
    ld d,#14
    ld a,#3f
    call saa.put
    inc d
    xor a
    call saa.put
    ld d,#1c
    inc a
    call saa.put
    ld hl,change
    ld a,6
    ld bc,24*256+84
    jp piano.init
stop equ saa.stop

change:
    ld d,a
    ld a,h
    or l
    jp z,saa.put
    push de
    ex de,hl
    call saa.tune
    pop de
    set 3,d
    ld a,l
    call saa.put
    res 3,d
    ld a,#88
    call saa.put
    ; Each octave register contains two voices. Keep the neighbour.
    ld a,h
    ld h,0
    ld l,d
    srl l
    ld d,l
    set 4,d
    ld bc,octaves
    jr nc,.even
    rlca : rlca : rlca : rlca
    ld e,#0f
    jr .merge
.even:
    ld e,#f0
.merge:
    add hl,bc
    ld c,a
    ld a,(hl)
    and e
    or c
    ld (hl),a
    jp saa.put
    endmodule

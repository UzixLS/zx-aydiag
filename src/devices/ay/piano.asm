    module psg_keys
init:
    call ay.probe
    ld a,(ay.active)
    or a
    jp z,core.unavailable
    cp 3
    ld a,3
    jr nz,.single
    ld a,6
.single:
    ld hl,change
    ld bc,24*256+84
    jp piano.init
stop equ ay.silence
draw:
    ld a,(ay.active)
    or a
    jp nz,piano.draw
    jp listen.draw

change:
    ld c,a
    ld a,(ay.active)
    cp 2
    ld a,1
    jr z,.select
    ld a,c
    sub 3
    jr nc,.second
    xor a
    jr .select
.second:
    ld c,a
    ld a,1
.select:
    call ay.select
    ld a,h
    or l
    jr z,.level
    push bc
    ex de,hl
    call tone.ay_div
    pop bc
    ld a,c
    add a,a
    ld d,a
    ld a,l
    call ay.put
    inc d
    ld a,h
    call ay.put
    ld d,7
    ld a,#38
    call ay.put
    ld a,10
.level:
    ld d,c
    set 3,d
    jp ay.put
    endmodule

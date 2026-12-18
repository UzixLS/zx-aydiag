; Count 23T iterations per interrupt in uncontended RAM (see midiplayer).
detect_cpu:
    ei : halt
    ld hl,frames
    ld a,(hl)
    inc a
    ld bc,0
    halt
.loop:
    inc bc
    cp (hl)
    jp z,.loop
    ld hl,.limits
    xor a
.check:
    ld e,(hl) : inc hl
    ld d,(hl) : inc hl
    push hl
    ex de,hl
    or a
    sbc hl,bc
    pop hl
    jr nc,.found
    inc a
    jr .check
.found:
    ld (cpu_index),a
    ret
.limits:
    dw 3060,3100,4500,9000,18000,#ffff


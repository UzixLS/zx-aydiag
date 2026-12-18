; A frame uses the same four sample reads and phase advances on all
; boards. Only these templates know which voices share an output.
    module mod_output
    MACRO MOD_FETCH
    ld c,(hl)
    ld b,0
    ld a,(bc)
    ENDM
    MACRO MOD_ADVANCE frac
    ld a,frac
    add a,0
    ld frac,a
    ld bc,0
    adc hl,bc
    ex de,hl
    ENDM
    MACRO MOD_PAIR
    ld b,a
    ex af,af'
    add a,b
    rra
    ENDM

; Each table maps file channels 1..4 to their gain and step operands.
mono_map:
    db 2,mono.a2-mono+3
    db mono.c-mono+2,mono.c2-mono+3
    db mono.d-mono+2,mono.d2-mono+3
    db mono.b-mono+2,mono.b2-mono+3
mono:
    MOD_FETCH
    ex af,af'
.a2: MOD_ADVANCE ixl
.b: MOD_FETCH
    MOD_PAIR
    push af
.b2: MOD_ADVANCE ixh
    exx
.c: MOD_FETCH
    ex af,af'
.c2: MOD_ADVANCE iyl
.d: MOD_FETCH
    MOD_PAIR
    pop bc
    add a,b
    rra
.port:
    ld bc,#ff00
    out (c),a
    nop
.d2: MOD_ADVANCE iyh
    exx
    assert $-mono == mod_mixer.frame_size

stereo_map:
    db 2,stereo.a2-stereo+3
    db stereo.c-stereo+2,stereo.c2-stereo+3
    db stereo.d-stereo+2,stereo.d2-stereo+3
    db stereo.b-stereo+2,stereo.b2-stereo+3
stereo:
    MOD_FETCH
    ex af,af'
.a2: MOD_ADVANCE ixl
.b: MOD_FETCH
    MOD_PAIR
.left:
    ld bc,#ff00
    out (c),a
.b2: MOD_ADVANCE ixh
    exx
.c: MOD_FETCH
    ex af,af'
.c2: MOD_ADVANCE iyl
.d: MOD_FETCH
    MOD_PAIR
.right:
    ld bc,#ff00
    out (c),a
.d2: MOD_ADVANCE iyh
    exx
    assert $-stereo == mod_mixer.frame_size

quad_map:
    db 2,quad.a2-quad+3
    db quad.c-quad+2,quad.c2-quad+3
    db quad.d-quad+2,quad.d2-quad+3
    db quad.b-quad+2,quad.b2-quad+3
quad:
    MOD_FETCH
.port_a:
    ld bc,#ff00
    out (c),a
.a2: MOD_ADVANCE ixl
.b: MOD_FETCH
.port_b:
    ld bc,#ff00
    out (c),a
.b2: MOD_ADVANCE ixh
    exx
.c: MOD_FETCH
.port_c:
    ld bc,#ff00
    out (c),a
.c2: MOD_ADVANCE iyl
.d: MOD_FETCH
.port_d:
    ld bc,#ff00
    out (c),a
.d2: MOD_ADVANCE iyh
    exx
    assert $-quad == mod_mixer.frame_size

route:
    ld hl,(dac.ports)
    ld a,(hl)
    ld (mono.port+1),a
    ld (stereo.left+1),a
    ld (quad.port_a+1),a
    inc hl
    ld a,(hl)
    ld (stereo.right+1),a
    ld (quad.port_b+1),a
    inc hl
    ld a,(hl)
    ld (quad.port_c+1),a
    inc hl
    ld a,(hl)
    ld (quad.port_d+1),a
    ld a,(dac_music.outputs_count)
    ld hl,mono_map
    ld de,mono_time
    dec a
    jr z,.set
    ld hl,stereo_map
    ld de,stereo_time
    dec a
    jr z,.set
    ld hl,quad_map
    ld de,quad_time
.set:
    push hl
    ld a,(cpu_index)
    ld c,a : ld b,0
    ex de,hl
    add hl,bc
    ld a,(hl)
    ld (mod_mixer.balance+1),a
    ld hl,turbo
    add hl,bc
    ld a,(hl)
    ld (mod_mixer.slow+1),a
    pop hl
    jp mod_mixer.install

; Eight frames cost 3520/3432/3464 T plus 13*n T for balance,
; plus the turbo delay per frame. Table order follows cpu_index.
mono_time:   db 1,2,5,2,4,1
stereo_time: db 5,9,12,9,11,8
quad_time:   db 3,6,9,6,9,5
turbo:       db 0,0,0,31,98,233
    endmodule

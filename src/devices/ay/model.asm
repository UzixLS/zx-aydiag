; Identify the readback behaviour, not the package or manufacturer.
; AY returns the low four bits in the coarse tone registers, Yamaha
; retains the ignored bits. Require complementary values on all three.
    module model
types: db 0,0
identify:
    ld a,(core.again)
    or a
    ret nz
    ld a,(ay.detected)
    ld b,a
    xor a
    call probe
    ld (types),a
    ld a,1
    call probe
    ld (types+1),a
    jp ay.first
probe:
    srl b
    jr c,.present
    xor a
    ret
.present:
    call ay.select
    push bc
    ld c,3
    ld d,1
.loop:
    call ay.get
    push af
    ld e,#5a
    call pattern
    ld e,#a5
    call pattern
    pop af
    call ay.raw
    inc d : inc d
    ld a,d
    cp 7
    jr c,.loop
    ld a,c
    or a
    jr nz,.done
    ld a,3
.done:
    pop bc
    ret
pattern:
    ld a,e
    call ay.raw
    call ay.get
    cp e
    jr nz,.masked
    res 0,c
    ret
.masked:
    ld b,a
    ld a,e
    and 15
    cp b
    jr nz,.bad
    res 1,c
    ret
.bad:
    ld c,0
    ret
    endmodule

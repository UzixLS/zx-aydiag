    module waves
shape: dw 0
amplitude: dw 50
offset: dw 128
; Build a clipping/scaling LUT about code 128 with symmetric rounding.
scale:
    ld hl,synth.levels+128
    ld de,synth.levels+128
    ld b,128
    ld c,50
    ld a,(offset)
    ld (hl),a
    ld (de),a
.next:
    ld a,(amplitude)
    add a,c
    cp 100
    jr c,.same
    sub 100
    ld c,a
    ld a,(de)
    or a
    jr z,.low
    dec a
.low:
    dec de
    ld (de),a
    ld a,(hl)
    cp 255
    jr z,.high
    inc a
    jr .high
.same:
    ld c,a
    ld a,(de)
    dec de
    ld (de),a
    ld a,(hl)
.high:
    dec b
    ret z
    inc hl
    ld (hl),a
    jr .next

make:
    ld hl,synth.normal_code
    call synth.oscillator
    call scale
    ld a,(shape)
    cp 4
    jr z,.noise
    cp 5
    jr z,.dc
    cp 6
    jr z,.walk
    cp 1
    jr z,.square
    ld hl,sources
    or a
    jr z,.copy
    dec a
    add a,h
    ld h,a
.copy:
    ld de,synth.wave
    ld b,high synth.levels
.loop:
    ld c,(hl)
    ld a,(bc)
    ld (de),a
    inc l
    inc e
    jr nz,.loop
    ret
.noise:
    ld hl,synth.noise_code
    call synth.oscillator
    ld hl,1
    ld (synth.phase),hl
    ld hl,synth.levels
    ld de,synth.wave
    ld bc,256
    ldir
    ret
.dc:
    ld a,(offset)
    ld hl,synth.wave
    ld de,synth.wave+1
    ld bc,255
    ld (hl),a
    ldir
    ret
.walk:
    ld hl,synth.wave
    ld a,1
.block:
    ld b,32
.byte:
    ld (hl),a
    inc l
    djnz .byte
    rlca
    jr nc,.block
    ret
.square:
    ld a,(synth.duty)
    call synth.width
    ld a,(synth.levels+255)
    ld d,a
    ld a,(synth.levels)
    ld e,a
; B = high width, D/E = high/low output codes
square:
    ld hl,synth.wave
.loop:
    ld a,l
    cp b
    ld a,e
    jr nc,.low
    ld a,d
.low:
    ld (hl),a
    inc l
    jr nz,.loop
    ret
    align 256
sources:
    lua allpass
        dofile("lua/waves.lua")
    endlua
    endmodule

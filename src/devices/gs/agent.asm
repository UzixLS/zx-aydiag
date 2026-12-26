; This code executes on the card's Z80, not the Spectrum. It lives in
; unpaged RAM, away from the ROM stack and DAC-mapped reads at #6000.
agent_image:
    disp #5000
agent:
    di
    ld sp,#5fff
    xor a
    out (6),a
    out (7),a
    out (8),a
    out (9),a
    call .command
    in a,(1)
    cp #5a
    jr nz,.reset
    ld a,#a5
    out (3),a
    out (5),a
.loop:
    ; Data must precede Command. Command alone requests a ROM restart.
    call .command
    bit 7,a
    jr z,.reset
    in a,(1)
    ld d,a
    in a,(2)
    ld e,a
    ; Publish the first byte BEFORE clearing Command. This disambiguates
    ; the shared Data flag during the change of transfer direction.
    ld a,d
    out (3),a
    out (5),a
    ld hl,0
    ld b,12
.consumed:
    in a,(4)
    bit 7,a
    jr z,.second
    dec hl
    ld a,h
    or l
    jr nz,.consumed
    djnz .consumed
    jr .reset
.second:
    ld a,e
    out (3),a
    jr .loop
.command:
    ld hl,0
    ld b,12
.poll:
    in a,(4)
    bit 0,a
    ret nz
    dec hl
    ld a,h
    or l
    jr nz,.poll
    djnz .poll
.reset:
    in a,(2)
    out (5),a
    jp 0
    ent
agent_size equ $-agent_image
    assert agent_size < 256
    assert agent+#100 < #5f00

; Native GS program, executed on the card's 12 MHz Z80. Each channel
; reads a separate copy of the wave via its memory-mapped DAC page.
image:
    disp #5000
agent:
    di
    ld sp,#5fff
    xor a
    out (6),a : out (7),a : out (8),a : out (9),a
    ld hl,#ffff
.start:
    in a,(4)
    rra
    jr c,.ready
    dec hl
    ld a,h
    or l
    jr nz,.start
    jp 0
.ready:
    in a,(1)
    cp #5a
    jp nz,.reset
    ld a,#a5
    out (3),a
.ack:
    out (5),a
    jr .next

; 7 + 4*62 + 22 + 33 + 10 = 320 T (37500 samples/s).
.sample:
    ld b,#60
    dup 4,n
    ld hl,0
    ld de,0
    add hl,de
    ld (.sample+2+n*.voice_size+1),hl
    ld c,h
    ld a,(bc)
    inc b
    edup
.voice_size equ ($-.sample-2)/4
.poll:
    in a,(4)
    rra
    jr c,.command
    ; Carry is clear on this path. Pad by 7+21+5 T.
    ld b,2
    djnz $
    ret c
.next:
    jp .sample

.noise:
    ld hl,1
    srl h
    rr l
    sbc a,a
    and #b4
    xor h
    ld h,a
    ld (.noise+1),hl
    ld c,l
    ld b,#60
    dup 4
    ld a,(bc)
    inc b
    edup
    ; Keep the LFSR at the same sample rate (7+112+8 T).
    ld b,9
    djnz $
    nop : nop
    jr .poll

; Data is latched before command, acknowledge only after applying it.
; 0 = stage pitch LSB, 4..7 = commit pitch MSB, 8 = next wave byte,
; 9 = noise switch. Any other command returns to the card ROM.
.command:
    in a,(1)
    ld d,a
    in a,(2)
    ld e,a
    ld a,d
    or a
    jr nz,.control
    ld ixl,e
    jr .ack
.control:
    cp 8
    jr z,.write
    cp 9
    jr z,.mode
    sub 4
    cp 4
    jr nc,.reset
    ld c,a
    ld hl,.sample+2+4
    ld b,a
    or a
    jr z,.pitch
    ld a,l
.find:
    add a,.voice_size
    djnz .find
    ld l,a
.pitch:
    ld a,ixl
    ld (hl),a
    inc hl
    ld (hl),e
    or e
    jr z,.level
    ld a,48
.level:
    ld b,a
    ld a,c
    add a,6
    ld c,a
    out (c),b
    jp .ack
.write:
.wave:
    ld hl,#6000
    dup 4
    ld (hl),e
    inc h
    edup
    inc l
    ld a,l
    ld (.wave+1),a
    jp .ack
.mode:
    assert high .sample == high .noise
    bit 0,e
    ld a,low .sample
    jr z,.patch
    ld a,low .noise
.patch:
    ld (.next+1),a
    jp .ack
.reset:
    xor a
    out (6),a : out (7),a : out (8),a : out (9),a
    out (5),a
    jp 0
    ent
length equ $-image
    assert length < 256
    assert agent == link.agent

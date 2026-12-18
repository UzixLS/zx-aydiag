; Identify readback behaviour, not the package. Compare immediate reads
; with reads after selecting another register (Fagear / CSM-tester).
    module model
    STRUCT sample_t
level   byte                ; RA after writing FF
coarse  word                ; R1 after 1F, immediate and reselected
ones    word                ; R1 after FF, immediate and reselected
outside byte                ; read only, address #15
hint    byte
family  byte
    ENDS
types: db 0,0
first: sample_t
second: sample_t
arm: db 0                   ; opt-in for the next Configuration only
extended: db 0

identify:
    xor a
    ld (extended),a
    ld a,(core.kind)
    cp 1
    jr nz,.normal
    ld a,(arm)
    ld (extended),a
    xor a
    ld (arm),a
.normal:
    ld a,(ay.detected)
    ld b,a
    ld ix,first
    xor a
    call probe
    ld (types),a
    ld ix,second
    ld a,1
    call probe
    ld (types+1),a
    jp ay.first

probe:
    ld (ix+sample_t.hint),0
    srl b
    jr c,.present
    xor a
    jr .save
.present:
    call ay.select
    push bc
    call classify
    pop bc
.save:
    ld (ix+sample_t.family),a
    ret

classify:
    ; The discovery pass has already muted R8-RA. End the volume
    ; pulse immediately, before the longer coarse-period tests.
    ld d,10
    ld a,#ff
    call ay.immediate
    ld (ix+sample_t.level),a
    xor a
    call ay.raw
    call ay.get
    or a
    jp nz,unknown
    ld d,1
    ld b,0
.loop:
    call ay.get
    push af
    ld hl,scratch
    ld a,d
    cp 1
    jr nz,.sample
    push ix : pop hl
    inc hl
.sample:
    ; Bits 3..0 are full-byte reads of 1F then FF, direct then reselected.
    ld c,0
    ld e,#5a
    call verify
    ld e,#a5
    call verify
    ld e,#1f
    call capture
    ld e,#ff
    call capture
    pop af
    call ay.raw
    ld a,d
    cp 1
    jr z,.first
    ld a,(signature)
    cp c
    jp nz,unknown
.first:
    ld a,c
    ld (signature),a
    inc d : inc d
    ld a,d
    cp 7
    jr c,.loop
    ld a,b
    or a
    jr nz,unknown
    ; A board which ignores the invalid address may leave the preceding
    ; register selected. Start from known zero volume, not arbitrary R5.
    ld d,8
    call ay.get
    ld d,#15
    call ay.get
    ld (ix+sample_t.outside),a
    ld d,0
    call ay.get               ; leave a valid address latched
    ld a,(ix+sample_t.level)
    cp #ff
    jr z,.yamaha
    cp #1f
    jr nz,unknown
    ld a,c
    or a
    jr z,.masked
    ; Some Yamaha parts preserve #1F but mask all-ones writes.
    and %1011
    cp %1000
    jr z,.ym
    jr unknown
.masked:
    ld a,(extended)
    or a
    jr z,.previous
    ld hl,(check.errors)
    ld a,h
    or l
    jr nz,.compatible
    call banks
    jr z,.enhanced
    jr .compatible
.previous:
    ; Repeat must never repeat an explicit mode reset.
    ld a,(core.again)
    or a
    jr z,.compatible
    ld a,(ix+sample_t.family)
    cp 4
    jr z,.enhanced
.compatible:
    ld a,(ix+sample_t.outside)
    cp #ff
    jr nz,.ay
    ld (ix+sample_t.hint),1   ; KC89C72 or undriven bus
.ay:
    ld a,1
    ret
.enhanced:
    ld a,4
    ret
.yamaha:
    ; The low bit records FF after re-addressing. A full byte there
    ; fits AVR-AY as well as some other emulators.
    bit 0,c
    jr z,.ym
    ld a,c
    cp 15
    jr nz,unknown
    ld (ix+sample_t.hint),2
.ym:
    ld a,2
    ret
unknown:
    ld a,3
    ret

signature: db 0
scratch: block 4,0
verify:
    ld a,e
    call ay.raw
    call ay.get
    xor e
    and 15
    ret z
    inc b
    ret
capture:
    ld a,e
    call ay.immediate
    call record
    push de
    ld d,0
    call ay.get
    pop de
    call ay.get
record:
    ld (hl),a
    inc hl
    sla c
    cp e
    jr nz,.masked
    inc c
    ret
.masked:
    cp 15
    ret z
    inc b
    ret

; Changing AY8930 modes resets the entire chip. Only run when explicitly
; armed. Echoing RD alone is insufficient: verify two independent R0s.
banks:
    ld d,0
    call ay.get
    push af
    ld d,7
    call ay.get
    push af
    ld d,13
    call ay.get
    push af
    call bank_a
    ld a,#35
    call ay.raw
    call bank_b
    ld a,#ca
    call ay.raw
    call bank_a
    call ay.get
    ld b,a
    call bank_b
    call ay.get
    ld c,a
    pop af
    and 15
    ld d,13
    call ay.raw
    pop af
    ld d,7
    call ay.put
    pop af
    ld d,0
    call ay.raw
    ld a,b
    cp #35
    ret nz
    ld a,c
    cp #ca
    ret
bank_a:
    ld a,#a0
    jr bank
bank_b:
    ld a,#b0
bank:
    ld d,13
    call ay.raw
    ld d,0
    ret
    endmodule

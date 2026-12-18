; SMF 0 streaming decoder. The host supplies a page-aligned cache and
; refill(A = page), two callbacks and a 50 Hz time delta. No device I/O.
    module smf
    assert low cache == 0
header: db "MThd",0,0,0,6,0,0,0,1
track: db "MTrk",0,0
limit: dw 0
position: dw 0
page_id: db 0
running: db 0
pending: dw 0
exclusive: db 0
done: db 0
quota: db 0
tempo: db 0,0,0
tempo_changed: db 0
title: block 29
title_changed: db 0
budget: block 4
due: block 7
scale: block 7

; HL = file size, DE = channel callback (A status, D/E data),
; BC = raw byte callback (A). Return carry on invalid input. The parser
; unwinds only its own stack, including partial VLQs and truncated events.
init:
    ld (bad+1),sp
    ld (emit+1),de
    ld (raw+1),bc
    ld (limit),hl
    ld de,32769
    or a
    sbc hl,de
    jp nc,bad
    xor a
    ld (running),a
    ld (exclusive),a
    ld (done),a
    ld (title),a
    ld (title_changed),a
    ld hl,0
    ld (position),hl
    ld (pending),hl
    dec a
    ld (page_id),a
    ld hl,header
    ld b,12
    call match
    call word_be
    bit 7,h
    jp nz,bad
    ld a,h
    or l
    jp z,bad
    push hl
    ld hl,track
    ld b,6
    call match
    call word_be
    ld de,22
    add hl,de
    jp c,bad
    ld de,(limit)
    or a
    sbc hl,de
    jp nz,bad
    ; One video frame is 20,000 * PPQN in the numerator of our clock.
    xor a
    call fill_due
    ld hl,20000
    ld (tempo),hl
    xor a
    ld (tempo+2),a
    pop hl
    ld de,0
    call accumulate
    ld hl,due
    ld de,budget
    ld bc,4
    ldir
    ld a,#ff
    call fill_due              ; negative means due, including time zero
    ld hl,500000 & #ffff
    ld (tempo),hl
    ld a,500000 >> 16
    ld (tempo+2),a
    ld (tempo_changed),a
    call delta
    or a
    ret
match:
    call get
    cp (hl)
    jp nz,bad
    inc hl
    djnz match
    ret
word_be:
    call get
    ld h,a
    call get
    ld l,a
    ret
bad:
    ld sp,0
    scf
    ret
get:
    push hl
    push de
    ld hl,(position)
    ld de,(limit)
    or a
    sbc hl,de
    jr nc,bad
    add hl,de
    ld a,(page_id)
    cp h
    jr z,.ready
    ld a,h
    ld (page_id),a
    push bc
    call refill
    pop bc
    ld hl,(position)
.ready:
    ld e,l
    inc hl
    ld (position),hl
    ld d,high cache
    ld a,(de)
    pop de
    pop hl
    ret

; A VLQ has at most four 7-bit groups. Return the full 28 bits in DE:HL.
vlq:
    ld de,0
    ld hl,0
    ld b,4
.byte:
    call get
    ld c,a
    and #7f
    or l
    ld l,a
    bit 7,c
    ret z
    dec b
    jr z,bad
    ld a,7
.shift:
    add hl,hl
    rl e : rl d
    dec a
    jr nz,.shift
    jr .byte

; Return HL = length, DE = exclusive end, rejecting wrapped ranges.
length:
    call vlq
    ld a,d
    or e
    jp nz,bad
    push hl
    ld de,(position)
    add hl,de
    jp c,bad
    ex de,hl
    ld hl,(limit)
    or a
    sbc hl,de
    jp c,bad
    pop hl
    ret

; Keep a signed 56-bit countdown in microseconds * PPQN. This retains
; the remainder across tempo changes, and fits a 28 x 24-bit product.
fill_due:
    ld hl,due
    ld b,7
.loop:
    ld (hl),a
    inc hl
    djnz .loop
    ret
delta:
    call vlq
accumulate:
    ld a,d
    or e : or h : or l
    ret z
    push hl
    ld hl,(tempo)
    ld (scale),hl
    ld a,(tempo+2)
    ld (scale+2),a
    ld hl,0
    ld (scale+3),hl
    ld (scale+5),hl
    pop hl
.bit:
    srl d : rr e : rr h : rr l
    push hl
    push de
    jr nc,.shift
    ld hl,due
    ld de,scale
    ld b,7
    or a
.add:
    ld a,(de)
    adc a,(hl)
    ld (hl),a
    inc hl : inc de
    djnz .add
.shift:
    ld hl,scale
    sla (hl)
    dup 6
    inc hl
    rl (hl)
    edup
    pop de
    pop hl
    ld a,d
    or e : or h : or l
    jr nz,.bit
    ret

; A = elapsed frames. Bound work even for a long zero-time burst or
; large SysEx. The clock continues to run while the queue drains.
step:
    ld (bad+1),sp
    or a
    jr z,.events
    ld b,a
.frame:
    ld hl,due
    ld de,budget
    or a
    dup 4
    ld a,(de)
    ld c,a
    ld a,(hl)
    sbc a,c
    ld (hl),a
    inc hl : inc de
    edup
    dup 3
    ld a,(hl)
    sbc a,0
    ld (hl),a
    inc hl
    edup
    djnz .frame
.events:
    ld a,10
    ld (quota),a
.next:
    ld a,(due+6)
    or a
    ret p
    ld hl,(pending)
    ld a,h
    or l
    jr nz,stream
    call get
    cp #f0
    jr nc,system
    ld c,a
    ld a,(exclusive)
    or a
    jp nz,bad
    ld a,c
    bit 7,a
    jr z,.continue
    ld (running),a
    call data_byte
.continue:
    ld d,a
    ld e,0
    ld a,(running)
    or a
    jp z,bad
    and #e0
    cp #c0
    jr z,.send
    call data_byte
    ld e,a
.send:
    ld a,(running)
    call emit
advance:
    call delta
    ld hl,quota
    dec (hl)
    jr nz,step.next
    or a
    ret
data_byte:
    call get
    bit 7,a
    jp nz,bad
    ret
emit:
    jp 0
raw:
    jp 0

system:
    ld c,a
    xor a
    ld (running),a
    ld a,c
    cp #ff
    jr z,meta
    cp #f7
    jr z,.payload
    cp #f0
    jp nz,bad
    ld a,(exclusive)
    or a
    jp nz,bad
    call length
    ld a,#f0
    ld (exclusive),a
    push hl
    call raw
    pop hl
    jr .begin
.payload:
    call length
.begin:
    ld a,h
    or l
    jr z,advance
stream:
    ld b,24
.loop:
    call get
    cp #f7
    jr nz,.send
    xor a
    ld (exclusive),a
    ld a,#f7
.send:
    push bc
    push hl
    call raw
    pop hl
    pop bc
    dec hl
    ld (pending),hl
    ld a,h
    or l
    jr z,advance
    djnz .loop
    or a
    ret

meta:
    call data_byte
    push af
    call length
    pop af
    cp #2f
    jr z,.end
    cp #51
    jr z,.tempo
    cp 3
    jr nz,.skip
    ld a,(title)
    or a
    jr nz,.skip
    ; Retain the first track name, clipping only its display copy.
    ld a,h
    or l
    jr z,.skip
    push de
    ld de,title
    ld b,28
.name:
    call get
    ld (de),a
    inc de
    dec hl
    ld a,h
    or l
    jr z,.ready
    djnz .name
.ready:
    xor a
    ld (de),a
    inc a
    ld (title_changed),a
    pop de
.skip:
    ld (position),de
    jp advance
.tempo:
    ld de,3
    or a
    sbc hl,de
    jp nz,bad
    call get
    ld (tempo+2),a
    ld b,a
    call word_be
    ld (tempo),hl
    ld a,h
    or l : or b
    jp z,bad
    ld (tempo_changed),a
    jp advance
.end:
    ld a,(exclusive)
    or h : or l
    jp nz,bad
    ld hl,(limit)
    or a
    sbc hl,de
    jp nz,bad
    ld a,1
    ld (done),a
    ret
    endmodule

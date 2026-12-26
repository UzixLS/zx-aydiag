; Cycle-counted software oscillator. The hot path and all its data
; live in bank 2. A profile installs up to four OUT slots before playback.
    module synth
; Exclusive test ownership. PT3 INIT recreates these buffers on every start.
wave equ pt3.second
levels equ wave+256
    assert low wave == 0 && wave >= #8000
    assert levels+256 <= pt3.saved
frequency: dw 1000
duty: dw 50
phase: dw 1
delta: dw 0
actual: dw 0
rate: dw 14000
duration: dw 0                ; samples until next event, 0 = free running
elapsed: db 0
running: db 0
noise_code:
    srl h
    rr l
    sbc a,a
    and #b4
    xor h
    ld h,a
    assert $-noise_code == 9
normal_code:
    add hl,de
    jr $+2
    jr $+6
    block 4,0

; Init starts with silent slots and the ordinary phase accumulator.
init:
    xor a
    ld (running),a
    ld (elapsed),a
    ld hl,0
    ld (duration),hl
    inc hl
    ld (phase),hl
    ld hl,normal_code
    call oscillator
    ld a,(cpu_index)
    ld de,timings
    ld l,a : ld h,0
    add hl,hl
    ld c,a : ld b,0
    add hl,bc
    add hl,de
    ld a,(hl)
    ld (delay+1),a
    inc hl
    ld e,(hl) : inc hl : ld d,(hl)
    ld (rate),de
    jp reset_slots
; One sample costs 234 + 16 * delayCount T, excluding bus contention.
timings:
    db 1  : dw 14000          ; 3500000 / 250
    db 1  : dw 14188          ; 3546900 / 250
    db 1  : dw 14336          ; 71680 T at 50 Hz
    db 17 : dw 13834
    db 48 : dw 13972
    db 110 : dw 14042
oscillator:
    ld de,sample
    ld bc,9
    ldir
    ret

reset_slots:
    ld hl,slots
    ld b,4
.loop:
    ld (hl),#0e              ; LD C,0
    inc hl
    ld (hl),0
    inc hl
    ld (hl),#18              ; JR +0 has same cost as OUT (C),A
    inc hl
    ld (hl),0
    inc hl
    djnz .loop
    ret

; A = slot index, C = low port. The high address byte is fixed at FF.
install:
    add a,a
    add a,a
    ld e,a : ld d,0
    ld hl,slots+1
    add hl,de
    ld (hl),c
    inc hl
    ld (hl),#ed
    inc hl
    ld (hl),#79
    ret

ensure_duty:
    ld a,(duty)
    or a
    ret nz
    inc a
    ld (duty),a
    ret
tune_current:
    call ensure_duty
    ld hl,(frequency)
    ld a,h
    or l
    jr nz,tune
    inc hl
    ld (frequency),hl

; HL = requested Hz. Round Hz*65536/sampleRate to nearest step.
; Compute the display frequency to nearest Hz from that step.
tune:
    ld de,(rate)
    ld bc,0
    ld a,16
.div:
    add hl,hl
    jr nc,.small
    ; A 37.5 kHz card clock can overflow the doubled remainder.
    or a
    sbc hl,de
    jr .one
.small:
    sbc hl,de
    jr nc,.one
    add hl,de
    or a
    jr .bit
.one:
    scf
.bit:
    rl c
    rl b
    dec a
    jr nz,.div
    add hl,hl
    jr c,.round
    sbc hl,de
    jr c,.rounded
.round:
    inc bc
.rounded:
    ld (delta),bc
    ld hl,0
    ld a,16
.mul:
    add hl,hl
    rl c
    rl b
    jr nc,.skip
    add hl,de
    jr nc,.skip
    inc bc
.skip:
    dec a
    jr nz,.mul
    bit 7,h
    jr z,.save
    inc bc
.save:
    ld (actual),bc
    ret

start:
    ld hl,stream
    ld (core.pump),hl
    ld a,1
    ld (running),a
    ret
stop:
    ld hl,core.wait_frame
    ld (core.pump),hl
    xor a
    ld (running),a
    ret

; Free-running until a key transition, scan step, or a held-key poll.
; Keep raw keyboard scanning out of the untimed screen redraw paths.
stream:
    di
    xor a
    ld (elapsed),a
    ld hl,(duration)
    ld a,h
    or l
    ld a,0
    jr nz,.timed
    inc a
.timed:
    ld (forever+1),a
    ld a,(var_matrix)
    or a
    jr z,.load
    ; A held (even unmapped) key must not keep restarting a timed note.
    xor a
    ld (forever+1),a
    in a,(#fe)
    cpl
    and 31
    push af
    ld de,280
    ld a,h
    or l
    jr z,.limit
    or a
    sbc hl,de
    add hl,de
    jr c,.short
.limit:
    ex de,hl
.short:
    pop af
.load:
    ld (key_mask+1),a
    ld d,h : ld e,l
    exx
    ld hl,(phase)
    ld de,(delta)
    ld b,high wave
sample:
    block 9,0                 ; ADD HL,DE + two JR, or a Galois LFSR (35)
    ld c,h                    ; 4
    ld a,(bc)                 ; 7
    ld b,#ff                  ; 7
slots:
    block 16,0                ; 4 * (7+12)
    ld b,high wave            ; 7
    exx                       ; 4
    dec hl                    ; 6
    ld a,h                    ; 4
    or l                      ; 4
forever:
    or 1                      ; 7
    jr z,tick                 ; 7
    xor a                     ; 4
    in a,(#fe)                ; 11
    cpl                       ; 4
    and 31                    ; 7
key_mask:
    cp 0                      ; 7
    jr nz,leave               ; 7
    exx                       ; 4
delay:
    ld a,1                    ; 7
.wait:
    dec a
    jr nz,.wait               ; 16*n-5
    ld bc,(high wave)<<8      ; 10, reset table base
    jp sample                 ; 10
tick:
leave:
    ; DE = initial batch length, HL = unplayed part. The other HL
    ; still contains the oscillator phase. Preserve both across key polls.
    ex de,hl
    or a
    sbc hl,de
    ex de,hl
    ld hl,(duration)
    ld a,h
    or l
    jr z,.phase
    or a
    sbc hl,de
    ld (duration),hl
    jr nz,.phase
    ld a,1
    ld (elapsed),a
.phase:
    exx
    ld (phase),hl
    ei
    ret

; A = percent, 0..100. Compute the high width in a 256-entry table.
width:
    ld hl,50
    ld h,a
    ld de,100
    ld b,0
.loop:
    or a
    sbc hl,de
    ret c
    inc b
    jr .loop
    endmodule

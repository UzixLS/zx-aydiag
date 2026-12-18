    module ay
mode:       db 0                ; auto, single, forced pair
stereo:     db 0                ; ABC, ACB
chip:       db 0                ; current zero-based chip
active:     db 0                ; mask to exercise
detected:   db 0                ; mask with readback
shared:     db 0                ; both selectors alias one chip
direction:  db 0,0
masks:      db #ff,#0f,#ff,#0f,#ff,#0f,#1f,#3f,#1f,#1f,#1f,#ff,#ff,#0f
; All routines preserve BC, DE, HL. Selectors match ZX MIDI Player.
select:
    ld (chip),a
    cpl
    push bc
    ld bc,#fffd
    out (c),a
    pop bc
    ret
mask_for:
    push hl
    push bc
    ld b,0 : ld c,d
    ld hl,masks
    add hl,bc
    ld a,(hl)
    pop bc
    pop hl
    ret
get:
    push bc
    ld bc,#fffd
    out (c),d
    in a,(c)
    pop bc
    ret
; Some PSGs mask unused bits only after the address latch changes.
immediate:
    call raw
    push bc
    ld bc,#fffd
    in a,(c)
    pop bc
    ret
; D=register, A=value. Port directions are private to each PSG.
put:
    push af
    ld a,d
    cp 7
    jr z,.mix
    pop af
    jr raw
.mix:
    pop af
    push hl
    and #3f
    ld hl,direction
    push af
    ld a,(chip)
    or a
    jr z,.first
    inc hl
.first:
    pop af
    or (hl)
    bit 0,(hl)
    pop hl
    ret nz
raw:
    push bc
    ld bc,#fffd
    out (c),d
    ld b,#bf
    out (c),a
    pop bc
    ret
mute:
    push de
    ld d,8
    xor a
    call raw
    inc d
    call raw
    inc d
    call raw
    pop de
    ret
silence:
    ; Zero volume also silences envelope channels. Never guess R7 to mute.
    ld a,(scope)
    cp 1
    jr z,.first
    ld a,1
    call select
    call mute
.first:
    xor a
    call select
    jp mute

; The explicit TurboSound test requests both chips regardless of Device.
; Each selector keeps the first bad transaction and all successful echoes.
scope: db 0
    STRUCT probe_t
echo    byte             ; bit 0 = R0, bit 1 = R2
reg     byte             ; #ff = no fault
expect  byte
actual  byte
    ENDS
primary: probe_t
secondary: probe_t

probe:
    ld a,(mode)
probe_as:
    ld (scope),a
    xor a
    ld (shared),a
    ld (secondary+probe_t.echo),a
    ld a,#ff
    ld (secondary+probe_t.reg),a
    call silence
    ld ix,primary
    call scan
    ld (direction),a
    ld a,(scope)
    cp 1
    jr z,.single
    ld a,1
    call select
    ld ix,secondary
    call scan
    ld (direction+1),a
    ld a,(primary+probe_t.echo)
    and (ix+probe_t.echo)
    call nz,aliases
.single:
    ld a,(primary+probe_t.echo)
    or a
    ld a,0
    jr z,.other
    inc a
.other:
    ld b,a
    ld a,(shared)
    or a
    jr nz,.set
    ld a,(secondary+probe_t.echo)
    or a
    jr z,.set
    set 1,b
.set:
    ld a,b
    ld (detected),a
    ld a,(scope)
    or a
    ld a,b
    jr z,.store
    ld a,(scope)
    cp 1
    ld a,1
    jr z,.store
    ld a,3
.store:
    ld (active),a
    jp first

; A valid direction has zero low bits. Return 1 to inhibit mixer writes
; when no register echoes or R7 changes during the probe.
scan:
    ld (ix+probe_t.echo),0
    ld (ix+probe_t.reg),#ff
    ld d,7
    call get
    push af
    ld d,0
    ld c,1
    call echo
    ld d,2
    ld c,2
    call echo
    pop af
    ld e,a
    ld d,7
    call get
    cp e
    jr nz,.unstable
    ld a,(ix+probe_t.echo)
    or a
    jr z,.unsafe
    ld a,e
    and #c0
    ret
.unstable:
    call remember
.unsafe:
    ld a,1
    ret
echo:
    call get
    push af
    ld e,#55
    call pattern
    jr nz,.failed
    ld e,#aa
    call pattern
    jr nz,.failed
    ld a,(ix+probe_t.echo)
    or c
    ld (ix+probe_t.echo),a
    jr .restore
.failed:
    call remember
.restore:
    pop af
    jp raw
pattern:
    ld a,e
    call raw
    call get
    cp e
    ret
remember:
    bit 7,(ix+probe_t.reg)
    ret z
    ld (ix+probe_t.reg),d
    ld (ix+probe_t.expect),e
    ld (ix+probe_t.actual),a
    ret

; A shared register must reflect both cross-writes. Use only a register
; that passed on both selectors, and restore both original values.
aliases:
    ld d,0
    bit 0,a
    jr nz,.save
    ld d,2
.save:
    ld hl,cross_writes
; Run HL with PSG 1 selected. Preserve register D on both chips even
; when the callback changes the selected chip. The callback preserves D.
preserve_pair:
    ld a,1
    call select
    call get
    push af
    xor a
    call select
    call get
    push af
    call core.invoke
    xor a
    call select
    pop af
    call raw
    ld a,1
    call select
    pop af
    jp raw

cross_writes:
    ld a,#55
    call raw
    ld a,1
    call select
    ld a,#aa
    call raw
    xor a
    call select
    call get
    ld b,a
    ld a,#33
    call raw
    ld a,1
    call select
    call get
    cp #33
    ret nz
    ld a,b
    cp #aa
    ret nz
    ld a,1
    ld (shared),a
    ret

first:
    ld a,(active)
    cp 2
    ld a,0
    jr nz,select_first
    inc a
select_first:
    jp select

; DE = register image, R13=#ff means keep the envelope running.
flush:
    ex de,hl
    ld d,0
.loop:
    ld a,(hl)
    call put
    inc hl
    inc d
    ld a,d
    cp 13
    jr nz,.loop
    ld a,(hl)
    bit 7,a
    ret nz
    jp put
    endmodule

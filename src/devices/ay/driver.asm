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
    pop hl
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
    ld d,7
    ld a,#3f
    call put
    pop de
    ret
silence:
    ld a,1
    call select
    call mute
    xor a
    call select
    jp mute

; Read the direction bits before changing the mixer. Never probe R14/R15.
probe:
    ld d,7
    xor a
    ld (shared),a
    call select
    call get
    and #c0
    ld (direction),a
    ld a,1
    call select
    call get
    and #c0
    ld (direction+1),a
    call silence
    ld d,0
    call .save_probe
    ld a,(detected)
    cp 3
    jr z,.set
    ld a,(shared)
    or a
    jr nz,.set
    ; A bad register must not hide a working chip.
    ld d,2
    call .save_probe
.set:
    ld a,(mode)
    or a
    ld a,(detected)
    jr z,.store
    ld a,(mode)
    cp 1
    ld a,1
    jr z,.store
    ld a,3
.store:
    ld (active),a
    jp first

.save_probe:
    xor a
    call select
    call get
    push af
    ld a,1
    call select
    call get
    push af
    call .banks
    ld a,1
    call select
    pop af
    call raw
    xor a
    call select
    pop af
    jp raw
.banks:
    ld c,0
    xor a
    call select
    call .echo
    jr nz,.second
    inc c
.second:
    ld a,1
    call select
    call .echo
    jr nz,.check
    set 1,c
.check:
    ld a,c
    ld (detected),a
    cp 3
    ret nz
    ; Last write to PSG2 must not alter PSG1 and vice versa.
    xor a
    call select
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
    ld (detected),a
    ret
.echo:
    ld a,#55
    call raw
    call get
    cp #55
    ret nz
    ld a,#aa
    call raw
    call get
    cp #aa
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

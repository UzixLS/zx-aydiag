; 31-instrument, four-channel ProTracker subset. File offsets stay
; relative to the original MOD throughout. No pointers come from disk.
    struct mod_inst
first   word
limit   word                    ; negative exclusive end for the hot loop
repeat  word                    ; absolute restart, including silent tails
gain    byte
pad     byte
    ends
    assert mod_inst == 8

    module mod_player
gains equ #f700
header equ gains                ; temporary, discarded before playback
capacity equ 9728
guard equ 32                    ; at most 4 input bytes x 8 frames
samples equ gains-capacity-31*2*guard
; The inactive second PSG context is shared with mod_io.scratch.
instruments equ mod_io.scratch+256
orders equ instruments+32*mod_inst
title equ orders+128
    assert title+20 <= main
silent_slot: mod_inst silence,-(silence+guard),silence,high gains,0
silence: block 2*guard,0
length: db 0
source: dw 0
target: dw 0
state:
position: db 0
row: db 0
next_order: db 0
speed: db 0
notes: block 16
state_end:

init:
    ld hl,silent_slot
    ld de,instruments
    ld bc,mod_inst
    ldir
    ld hl,0
    ld de,header
    ld bc,1084
    call mod_io.copy
    ld hl,(header+1080)
    ld de,(header+1082)
    ld a,h
    cp 'C'
    jr z,.four
    cp '.'
    jr z,.mk
    cp '!'
    jp nz,error
.mk:
    cp d
    jp nz,error
    ld a,l
    cp 'M'
    jp nz,error
    ld a,e
    cp 'K'
    jp nz,error
    jr .signature
.four:
    ld a,l
    cp '4'
    jp nz,error
    ld hl,-#4e48                ; HN
    add hl,de
    ld a,h : or l
    jp nz,error
.signature:
    ld hl,header
    ld de,title
    ld bc,20
    ldir
    ld a,(header+950)
    ld (length),a
    dec a
    cp 128
    jp nc,error
    ld hl,header+952
    ld de,orders
    ld bc,128
    ldir
    ld hl,orders
    ld b,128
    xor a
.max:
    cp (hl)
    jr nc,.less
    ld a,(hl)
.less:
    inc hl
    djnz .max
    cp 30
    jp nc,error
    inc a
    add a,a : add a,a
    ld h,a : ld l,0
    ld de,1084
    add hl,de
    ld (source),hl
    ex de,hl
    ld hl,(playlist.size)
    or a
    sbc hl,de
    jp c,error
    ld a,h : or l
    jp z,error
    ld de,capacity+1
    or a
    sbc hl,de
    jp nc,error

    ld hl,samples
    ld (target),hl
    ld ix,header+42
    ld iy,instruments+mod_inst
    ld b,31
.inst:
    push bc
    call instrument
    pop bc
    ret c
    ld de,30
    add ix,de
    ld de,mod_inst
    add iy,de
    djnz .inst
    ld hl,(source)
    ld de,(playlist.size)
    or a
    sbc hl,de
    jp nz,error
    ld hl,state
    ld de,state+1
    ld bc,state_end-state-1
    ld (hl),0
    ldir
    ld a,6
    ld (speed),a
    call mod_mixer.init
    jp load_row
error:
    scf
    ret

; Convert big-endian word lengths to checked byte ranges. Append a
; 32-byte silent loop to one-shots. Extend short loops by whole cycles
; until a single wrap always suffices for eight frames. Duplicate the
; first 32 loop bytes past the limit for staggered wrap checks.
instrument:
    ld h,(ix) : ld l,(ix+1)
    add hl,hl
    ret c
    ld b,h : ld c,l
    ld a,b : or c
    jr nz,.sample
    ld hl,instruments
    push iy : pop de
    ld bc,mod_inst
    ldir
    ret
.sample:
    ld a,(ix+2)
    or a
    jr nz,error
    ld a,(ix+3)
    cp 65
    jr nc,error
    call gain
    ld (iy+mod_inst.gain),a
    ld hl,(source)
    add hl,bc
    ret c
    ld de,(playlist.size)
    or a
    sbc hl,de
    jr c,.fits
    jr nz,error
.fits:
    ld hl,(target)
    ld (iy+mod_inst.first),l
    ld (iy+mod_inst.first+1),h
    ld d,(ix+6) : ld e,(ix+7)
    ld a,d : or a
    jr nz,.loop
    ld a,e
    cp 2
    jr nc,.loop
    add hl,bc
    ld (iy+mod_inst.repeat),l
    ld (iy+mod_inst.repeat+1),h
    ld de,guard
    add hl,de
    jr .limit
.loop:
    ex de,hl
    add hl,hl
    ret c
    ld a,h
    or a
    jr nz,.long
    ld a,l
    cp 8
    jp c,error
.long:
    ld d,(ix+4) : ld e,(ix+5)
    ex de,hl
    add hl,hl
    ret c
    push hl
    add hl,de
    pop de
    ret c
    push hl
    or a
    sbc hl,bc
    pop hl
    jr c,.inside
    jp nz,error
.inside:
    push hl
    ld hl,(target)
    add hl,de
    ld (iy+mod_inst.repeat),l
    ld (iy+mod_inst.repeat+1),h
    pop de
    ld hl,(target)
    add hl,de
.limit:
    ld (iy+mod_inst.limit),l    ; absolute end until padding is complete
    ld (iy+mod_inst.limit+1),h
    ld hl,(source)
    ld de,(target)
    call mod_io.copy
    ld (source),hl
    ld b,2*guard
    xor a
.clear:
    ld (de),a
    inc de
    djnz .clear
    ld (target),de
    ld l,(iy+mod_inst.repeat)
    ld h,(iy+mod_inst.repeat+1)
    ld e,(iy+mod_inst.limit)
    ld d,(iy+mod_inst.limit+1)
    push hl
    push de
    ex de,hl
    or a
    sbc hl,de                   ; loop length
    ld bc,guard
    ld a,h
    or a
    jr nz,.tail
    ld a,l
    cp guard
    jr nc,.tail
.extend:
    add a,l
    cp guard
    jr c,.extend
    sub l
    add a,guard                 ; extra cycles plus one guard
    ld c,a
.tail:
    pop de
    pop hl
    ldir                        ; overlap intentionally repeats the loop
    ld hl,guard
    or a
    sbc hl,de                   ; negative exclusive end for MOD_WRAP
    ld (iy+mod_inst.limit),l
    ld (iy+mod_inst.limit+1),h
    or a
    ret

; Signed PCM at 9 gain levels, nearest multiple of 8 out of 64.
gain:
    add a,4
    rrca : rrca : rrca
    and 15
    add a,high gains
    ret

; Carry = invalid row, Z = end, NZ = more audio.
step:
    ld hl,row
    inc (hl)
    ld a,(hl)
    cp 64
    jr c,.same
    ld (hl),0
    ld a,(next_order)
    ld hl,length
    cp (hl)
    jr c,.next
    xor a
    ret
.next:
    ld (position),a
.same:
    call load_row
    ret c
    ld a,1
    or a
    ret

load_row:
    ld a,(position)
    ld e,a : ld d,0
    inc a
    ld (next_order),a
    ld hl,orders
    add hl,de
    ld a,(hl)
    add a,a : add a,a
    ld d,a
    ld a,(row)
    ld l,a : ld h,0
    dup 4
    add hl,hl
    edup
    ld e,0
    add hl,de
    ld de,1084
    add hl,de
    ld de,notes
    ld bc,16
    call mod_io.copy
    ld ix,notes
    ld iy,mod_mixer.voice
    ld b,4
.event:
    push bc
    call event
    pop bc
    ret c
    ld de,4
    add ix,de
    ld de,mod_mixer.stride
    add iy,de
    djnz .event
    ld a,(speed)
    ld b,a
    ld hl,0
    ld de,20                    ; 160 samples/tick in groups of eight
.duration:
    add hl,de
    djnz .duration
    ld (mod_mixer.remaining),hl
    jp mod_mixer.prepare

event:
    ld a,(ix)
    and #e0
    jp nz,error
    ld a,(ix+2)
    rrca : rrca : rrca : rrca
    and 15
    ld e,a
    ld a,(ix)
    and 16
    or e
    jr z,.period
    add a,a : add a,a : add a,a
    ld (iy+mod_mixer.selected),a
    ld e,a : ld d,0
    ld hl,instruments+mod_inst.gain
    add hl,de
    ld a,(hl)
    ld (iy+mod_mixer.volume),a
.period:
    ld a,(ix)
    and 15
    ld d,a : ld e,(ix+1)
    or e
    jr z,.command
    ld hl,856
    or a
    sbc hl,de
    ret c
    ld hl,112
    or a
    sbc hl,de
    jp nc,error
    call mod_mixer.trigger
.command:
    ld a,(ix+2)
    and 15
    ld b,(ix+3)
    jr nz,.effect
    ld a,b
    or a
    ret z
    jp error                    ; no arpeggios
.effect:
    cp #0c
    jr z,.volume
    cp #0f
    jr z,.speed
    cp #0d
    jr z,.break
    cp #0b
    jp nz,error
    ld a,(position)
    cp b
    ld a,b
    jr c,.jump
    ld a,(length)               ; backward jump ends a single pass
.jump:
    ld (next_order),a
    jr .end
.break:
    ld a,b
    or a
    jp nz,error
.end:
    ld a,63
    ld (row),a
    or a
    ret
.speed:
    ld a,b
    dec a
    cp 31
    jp nc,error
    inc a
    ld (speed),a
    or a
    ret
.volume:
    ld a,b
    cp 65
    jp nc,error
    call gain
    ld (iy+mod_mixer.volume),a
    or a
    ret
    endmodule

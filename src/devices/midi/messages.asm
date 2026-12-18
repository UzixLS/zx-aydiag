; A = channel status, D/E = data. Retain the last complete manual
; packet and the keys we own, including chords and Note On velocity 0.
    module midi_tx
last: block 3
used: block 16
levels: block 16
held: block 16*128
end_state:
open:
    call clear
    jp midi_port.open
clear:
    ld hl,last
    ld de,last+1
    ld bc,end_state-last-1
    ld (hl),0
    ldir
    ret

message:
    push bc
    push hl
    ld (last),a
    ld a,d
    ld (last+1),a
    ld a,e
    ld (last+2),a
    ld a,(last)
    and 15
    ld c,a : ld b,0
    ld hl,used
    add hl,bc
    ld (hl),1
    ld a,(last)
    and #f0
    cp #80
    jr z,.release
    cp #90
    jr nz,.emit
    ld a,e
    or a
    jr z,.release
    ld hl,levels
    add hl,bc
    ld (hl),a
    jr .save
.release:
    xor a
.save:
    push af
    call keys
    ld c,d
    add hl,bc
    pop af
    ld (hl),a
.emit:
    ld a,(last)
    call midi_port.put
    ld a,d
    call midi_port.put
    ld a,(last)
    and #e0
    cp #c0
    jr z,.done
    ld a,e
    call midi_port.put
.done:
    pop hl
    pop bc
    ret
; C = zero-based channel, return HL = 128-byte velocity array.
keys:
    ld h,c : ld l,0
    srl h : rr l
    push de
    ld de,held
    add hl,de
    pop de
    ret

; The same reset preamble as ZX MIDI Player, only for Music test.
reset:
    ld a,#ff
    call midi_port.put
    ei : halt : halt
    ld c,0
.loop:
    ld d,120
    call clear_cc
    ld d,121
    call clear_cc
    ld d,123
    call clear_cc
    inc c
    bit 4,c
    jr z,.loop
    ret
clear_cc:
    ld e,0
    ld a,c
    or #b0
    jp message

stop:
    ld a,(midi_port.active)
    or a
    ret z
    ld a,(midi_port.error)
    or a
    call z,release
    ld a,(midi_port.error)
    or a
    call nz,clear
    jp midi_port.close

panic:
    ld hl,used
    ld b,16
.mark:
    ld (hl),1
    inc hl
    djnz .mark
release:
    ld c,0
.channel:
    ld b,0
    ld hl,used
    add hl,bc
    ld a,(hl)
    or a
    jr z,.next
    push hl
    ld d,64
    call clear_cc
    call keys
    ld d,0
.key:
    ld a,(hl)
    or a
    jr z,.silent
    ld a,c
    or #80
    call message
.silent:
    inc hl
    inc d
    bit 7,d
    jr z,.key
    ld d,123
    call clear_cc
    ld d,120
    call clear_cc
    ld de,64
    ld a,c
    or #e0
    call message
    pop hl
    ld (hl),0
.next:
    inc c
    bit 4,c
    jr z,.channel
    ret
    endmodule

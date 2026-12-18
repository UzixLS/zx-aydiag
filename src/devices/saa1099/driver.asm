    module saa
device: db 0                    ; 0 = SAM Coupe, 1 = TurboSound FM Pro
active: db 0                    ; selected for an active test

; D = register, A = data. Preserve A, DE and HL for the channel loops.
put:
    ld c,a
    ld a,(device)
    or a
    ld a,c
    jr nz,.tsfm
    ld bc,#01ff
    out (c),d
    dec b
    out (c),a
    ret
.tsfm:
    ld bc,#fffd
    out (c),d
    ld b,#bf
    out (c),a
    ret

; The TSFM Pro uses bit 3 of its #Fx configuration latch. Claim the AY
; ports only while accessing SAA. Keep SAA selected across notes and frames.
prepare:
    ld a,(active)
    or a
    jr nz,mute
    inc a
    ld (active),a
    ld a,(device)
    or a
    jr z,mute
    ld bc,#fffd
    ld a,#f7
    out (c),a
mute:
    ld a,2
    ld d,#1c
    call put
    xor a
    ld d,#18
    call put
    inc d
    call put
    ld d,5
.clear:
    call put
    dec d
    jp p,.clear
    ret

stop:
    ld a,(active)
    or a
    ret z
    call mute
    xor a
    ld (active),a
    ld a,(device)
    or a
    ret z
    ld bc,#fffd
    out (c),b                   ; #FF restores PSG 1, FM disabled
    ret

; HL points to R19h in a register image. Skip the unused address ranges.
flush:
    ld d,#1c
    ld a,1
    call put
    ld d,#19
.loop:
    ld a,d
    and #16
    cp 6                        ; #06, #07, #0E, #0F
    jr z,.next
    ld a,d
    and #1b
    cp #13                      ; #13, #17
    jr z,.next
    ld a,(hl)
    call put
.next:
    dec hl
    dec d
    jp p,.loop
    ret
    endmodule

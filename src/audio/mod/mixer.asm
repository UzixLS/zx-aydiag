; Four 16.8 sample positions. Only this module knows the timed voice
; layout. The selected output routine receives voices 1..4 in D,E,H,L.
    module mod_mixer
remaining: dw 0
init:
    ; Generate signed 8-bit PCM -> unsigned DAC tables. The low byte
    ; indexes a sample. Each page increases gain by one eighth.
    ld c,0
.table:
    ld e,c
    ld a,c
    add a,a
    sbc a,a
    ld d,a
    ex de,hl
    dup 5
    add hl,hl
    edup
    ex de,hl
    ld hl,#8000
    ld b,high mod_player.gains
.level:
    ld a,h
    ld (bc),a
    add hl,de
    inc b
    jr nz,.level
    inc c
    jr nz,.table

    ld iy,voice
    ld b,4
.reset:
    push bc
    xor a
    ld (iy+selected),a
    ld (iy+volume),high mod_player.gains
    ld hl,0
    call start_note
    ld de,stride
    add iy,de
    pop bc
    djnz .reset

    ld a,(cpu_index)
    add a,a
    ld e,a : ld d,0
    ld hl,delays
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld (delay+1),de
    ret

; DE = PAL period, validated by the decoder. Round the 8.8 step.
pitch equ (3546895*256+2000)/4000
trigger:
    ld hl,pitch>>16
    ld bc,pitch & #ffff
    call math.divide
start_note:
    ld (iy+fraction),0
    ld (iy+fine),l
    ld (iy+whole),h
    ld e,(iy+selected)
    ld d,0
    ld hl,mod_player.instruments
    add hl,de
    ld a,(hl) : inc hl
    ld (iy+address),a
    ld a,(hl) : inc hl
    ld (iy+address+1),a
    ld a,(hl) : inc hl
    ld (iy+limit),a
    ld a,(hl) : inc hl
    ld (iy+limit+1),a
    ld a,(hl) : inc hl
    ld (iy+repeat),a
    ld a,(hl)
    ld (iy+repeat+1),a
    ret

delays: dw base,pal,pentagon,x2,x4,x8
pump:
    ld a,(var_matrix)
    or a
    jp nz,core.wait_frame
    di
    ld ix,(remaining)
    exx
    ld b,#ff
    exx
voice:
    dup 4, lane
        IF lane == 0
address equ $-voice+1
        ENDIF
    ld hl,0
    ld e,(hl)
        IF lane == 0
fraction equ $-voice+1
fine equ $-voice+3
whole equ $-voice+8
        ENDIF
    ld a,0
    add a,0
    ld (voice+lane*stride+fraction),a
    ld bc,0
    adc hl,bc
        IF lane == 0
limit equ $-voice+1
repeat equ $-voice+7
        ENDIF
    ld bc,0
    add hl,bc
    jr nc,1F
    ld bc,0
    add hl,bc
    jp 2F
1:
    sbc hl,bc
        IF lane == 0
selected equ $-voice+1
        ENDIF
    ld a,0                      ; selected instrument offset, 7 T padding
    nop                         ; wrap and no-wrap both cost 38 T
2:
    ld (voice+lane*stride+address),hl
        IF lane == 0
volume equ $-voice+1
        ENDIF
    ld d,0
    ld a,(de)
    exx
        IF lane == 0
    ld d,a
        ELSEIF lane == 1
    ld e,a
        ELSEIF lane == 2
    ld h,a
        ELSE
    ld l,a
        ENDIF
        IF lane != 3
    exx
        ENDIF
        IF lane == 0
stride equ $-voice
        ENDIF
    edup
    assert $-voice == stride*4-1
send:
    jp mod_output.mono
tail:
    dec ix
    ld a,ixh
    or ixl
    jr z,leave
    xor a
    in a,(#fe)
    and 31
    cp 31
    jr nz,leave
delay:
    jp pal
; 872 T plus padding per sample, including keyboard polling and OUT.
    MACRO MOD_DELAY loops,pads
        IF loops > 255
    ld b,255
    djnz $
    ld b,loops-255
    djnz $
        ELSEIF loops > 0
    ld b,loops
    djnz $
        ENDIF
        dup pads
    nop
        edup
    ld b,#ff
    exx
    jp voice
    ENDM
base:     MOD_DELAY 0,1
pal:      MOD_DELAY 1,0
pentagon: MOD_DELAY 0,6
x2:       MOD_DELAY 67,1
x4:       MOD_DELAY 202,0
x8:       MOD_DELAY 471,0
leave:
    ld (remaining),ix
    ei
    ret
    endmodule

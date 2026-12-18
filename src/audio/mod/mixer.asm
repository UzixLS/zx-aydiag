; Keep the four 16.8 playheads in HL/DE, HL'/DE' and IX/IY.
; The mixer unrolls eight samples. Each playhead wraps once per group.
; Lookahead in the sample buffer covers the other seven advances.
    module mod_mixer
    struct lane_t
address word
fraction byte
fine byte
whole byte
volume byte
selected byte
limit word
repeat word
    ends
selected equ lane_t.selected
volume equ lane_t.volume
stride equ lane_t
voice: block 4*stride
remaining: dw 0
init:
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
    jp mod_output.route

pitch equ (3546895*256+4000)/8000
trigger:
    ld hl,pitch>>16
    ld bc,pitch & #ffff
    call math.divide
start_note:
    ld (iy+lane_t.fraction),0
    ld (iy+lane_t.fine),l
    ld (iy+lane_t.whole),h
    ld e,(iy+selected)
    ld d,0
    ld hl,mod_player.instruments
    add hl,de
    ld a,(hl) : inc hl
    ld (iy+lane_t.address),a
    ld a,(hl) : inc hl
    ld (iy+lane_t.address+1),a
    ld a,(hl) : inc hl
    ld (iy+lane_t.limit),a
    ld a,(hl) : inc hl
    ld (iy+lane_t.limit+1),a
    ld a,(hl) : inc hl
    ld (iy+lane_t.repeat),a
    ld a,(hl)
    ld (iy+lane_t.repeat+1),a
    ret

; Each template has a table of offsets in file channel order.
; Refresh only the gain and the step operands between rows.
layout: dw 0
frame_size equ 86
frames: dw f0,f1,f2,f3,f4,f5,f6,f7
; At 7, 14 and 28 MHz CALL slow replaces the last LD BC,step.
; Additional cost per frame is 29+13*n T. The step is still variable.
install:
    ld (layout),hl
    ld de,8
    add hl,de
    ld ix,frames
    ld b,8
.copy:
    push bc
    push hl
    ld e,(ix) : ld d,(ix+1)
    inc ix : inc ix
    ld bc,frame_size
    ldir
    ld a,(cpu_index)
    cp 3
    jr c,.normal
    ld hl,-7
    add hl,de
    ld (hl),#cd
    inc hl
    ld (hl),low slow
    inc hl
    ld (hl),high slow
.normal:
    pop hl
    pop bc
    djnz .copy
    ret

; The eight code blocks are identical except for the work between
; frames. Update changed operands in place, never recopy a whole row.
prepare:
    ld ix,(layout)
    ld iy,voice
    ld b,4
.channel:
    push bc
    ld c,(ix)
    ld a,(iy+volume)
    call patch_byte
    ld c,(ix+1)
    ld a,(iy+lane_t.fine)
    call patch_byte
    ld a,(ix+1)
    add a,4
    ld c,a
    cp frame_size-6
    jr nz,.inline
    ld a,(cpu_index)
    cp 3
    jr c,.inline
    ld a,(iy+lane_t.whole)
    ld (slow_step+1),a
    jr .next
.inline:
    ld a,(iy+lane_t.whole)
    call patch_byte
.next:
    inc ix : inc ix
    ld de,stride
    add iy,de
    pop bc
    djnz .channel
    or a
    ret
patch_byte:
    ld b,0
    ld hl,f0
    add hl,bc
    cp (hl)
    ret z
    ld (hl),a
    MACRO MOD_PATCH prev,nxt
    ld bc,nxt-prev
    add hl,bc
    ld (hl),a
    ENDM
    MOD_PATCH f0,f1
    MOD_PATCH f1,f2
    MOD_PATCH f2,f3
    MOD_PATCH f3,f4
    MOD_PATCH f4,f5
    MOD_PATCH f5,f6
    MOD_PATCH f6,f7
    ret

slow:
    ld b,31
    djnz $
slow_step:
    ld bc,0
    ret

; Four compares after staggered samples keep the cost of wrapping
; independent of the actual pitch. Both paths cost 59 T.
    MACRO MOD_WRAP
    ld bc,0
    add hl,bc
    jr nc,1F
    ld bc,0
    add hl,bc
    jp 2F
1:
    sbc hl,bc
    ld a,0
    nop
2:
    ENDM

    MACRO MOD_LOAD index,frac,check
    ld hl,(voice+index*stride+lane_t.address)
    ld a,(voice+index*stride+lane_t.fraction)
    ld frac,a
    ld bc,(voice+index*stride+lane_t.limit)
    ld (check+1),bc
    ld bc,(voice+index*stride+lane_t.repeat)
    ld (check+7),bc
    ENDM
    MACRO MOD_SAVE index,frac
    ld (voice+index*stride+lane_t.address),hl
    ld a,frac
    ld (voice+index*stride+lane_t.fraction),a
    ENDM

pump:
    ld a,(var_matrix)
    or a
    jp nz,core.wait_frame
    di
    ld bc,f0
    ld (again+1),bc
    ld bc,(remaining)
    ld (counter+1),bc
    MOD_LOAD 2,iyh,wrap2
    ex de,hl
    MOD_LOAD 1,iyl,wrap1
    exx
    MOD_LOAD 3,ixh,wrap3
    ex de,hl
    MOD_LOAD 0,ixl,wrap0

f0: block frame_size
wrap0:
    MOD_WRAP
f1: block frame_size
balance:
    ld b,1
    djnz $
f2: block frame_size
    ex de,hl
wrap3:
    MOD_WRAP
    ex de,hl
f3: block frame_size
    xor a
    in a,(#fe)
    cpl
    and 31
    jp nz,pressed
f4: block frame_size
    exx
wrap1:
    MOD_WRAP
    exx
f5: block frame_size
f6: block frame_size
    exx
    ex de,hl
wrap2:
    MOD_WRAP
    ex de,hl
    exx
f7: block frame_size
counter:
    ld bc,0
    dec bc
    ld (counter+1),bc
    ld a,b
    or c
again:
    jp nz,f0
leave:
    ld (remaining),bc
    MOD_SAVE 0,ixl
    ex de,hl
    MOD_SAVE 3,ixh
    exx
    MOD_SAVE 1,iyl
    ex de,hl
    MOD_SAVE 2,iyh
    ei
    ret
; Finish the group before handing control to the keyboard dispatcher.
; Do not lose fractional position or advance past the end of the row.
pressed:
    ld bc,leave
    ld (again+1),bc
    jp f4
    endmodule

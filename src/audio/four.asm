; AD4. Page 0 contains 96 pitch words, a signature and the title.
; Pages 1..3 are melodic wavetables. Pages 4..7 are drum one-shots.
; Pages 8..11 hold 256 rows of four notes. No pointers come from disk.
    module four
base: db 0
cursor: dw 0
remaining: dw 0
row: db 0

; H = high byte of a page-aligned 3072-byte score.
init:
    ld a,h
    ld (base),a
    add a,8
    ld h,a
    ld l,0
    ld (cursor),hl
    xor a
    ld (row),a
    call route
    ld a,(cpu_index)
    ld l,a : ld h,0
    add hl,hl
    ld de,delays
    add hl,de
    ld a,(hl)
    ld (delay+1),a
    inc hl
    ld a,(hl)
    ld (padding),a
    ld hl,pump
    ld (core.pump),hl
    jp load_row

; Offsets in each unrolled oscillator, relative to voice.
phase equ 1
pitch equ 4
wave_page equ 12
read_op equ 13
port equ 15
output equ 16
stride equ 18

; Two stereo pairs. In stereo mode the first OUT becomes JR +0.
; The second reads (a+b)/2 as a nine-bit sum. No wrap or clipping.
route:
    ld hl,(dac.ports)
    ld ix,voice
    ld b,2
.pair:
    ld a,(hl)
    inc hl
    ld (ix+port),a
    ld a,(dac_music.outputs_count)
    cp 4
    jr nz,.stereo
    ld (ix+output),#ed
    ld (ix+output+1),#79
    ld (ix+stride+read_op),#7e       ; LD A,(HL)
    ld (ix+stride+read_op+1),#0e     ; LD C,port
    ld a,(hl)
    inc hl
    jr .pair_done
.stereo:
    ld (ix+output),#18
    ld (ix+output+1),0
    ld (ix+stride+read_op),#86       ; ADD A,(HL)
    ld (ix+stride+read_op+1),#1f     ; RRA
    xor a                             ; NOP, retain first port in C
.pair_done:
    ld (ix+stride+port),a
    ld de,2*stride
    add ix,de
    djnz .pair
    ret

step:
    ld hl,(remaining)
    ld a,h
    or l
    ret nz
    ld hl,row
    inc (hl)
    jp z,core.finish
load_row:
    ld hl,(cursor)
    ld ix,voice
    ld b,4
    ld a,(base)
    ld d,a
    ld e,1
.next:
    ld a,(hl)
    inc hl
    push hl
    ld c,a
    ld a,b
    dec a
    ld a,c
    jr nz,.pitch
    cp 5
    jr nc,.mute
    add a,3
    ld e,a
    ld a,c
.pitch:
    cp 96
    jr c,.valid
.mute:
    xor a
    ld c,a
.valid:
    add a,a
    ld l,a
    ld h,d
    ld a,e
    add a,d
    ld (ix+wave_page),a
    inc e
    ld a,(hl)
    ld (ix+pitch),a
    inc hl
    ld a,(hl)
    ld (ix+pitch+1),a
    ld a,c
    or a
    jr z,.reset
    ld a,(row)
    or a
    jr nz,.carry
.reset:
    ld (ix+phase),0
    ld (ix+phase+1),0
.carry:
    push de
    ld de,stride
    add ix,de
    pop de
    pop hl
    djnz .next
    ld (cursor),hl
    ld hl,1024
    ld (remaining),hl
    ret

; Each oscillator keeps a 16-bit phase. Keep the keyboard in the
; timed loop and resume the same row after any unbound key.
; Time per output frame is 413 T (stereo 415) + 13*n + padding.
; Padding executes only on scratch HL: ADD HL,BC (11), NOP (4), INC HL (6).
delays: db 1,#09, 2,#00, 2,#23, 35,#23, 102,#09, 237,#23
pump:
    ld a,(var_matrix)
    or a
    jp nz,core.wait_frame
    di
    ld b,#ff
    exx
    ld de,(remaining)
sample:
    exx
voice:
    dup 4
    ld hl,0
    ld de,0
    add hl,de
    ld ($-7+phase),hl
    ld l,h
    ld h,0
    ld a,(hl)
    ld c,0
    out (c),a
    edup
    assert $-voice == stride*4
    exx
    dec de
    ld a,d
    or e
    jr z,leave
    xor a
    in a,(#fe)
    and 31
    cp 31
    jr nz,leave
delay:
    ld b,2
.wait:
    djnz .wait
padding:
    nop
    jp sample
leave:
    ld (remaining),de
    ei
    ret
    endmodule

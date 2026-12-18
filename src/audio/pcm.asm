; Canonical 44-byte WAV header. One unsigned byte per sample at 4 or 8 kHz.
    module pcm
pointer: dw 0
remain: dw 0
init:
    ld hl,(playlist.size)
    ld de,44
    or a
    sbc hl,de
    ret c
    ret z
    ld de,(#c028)
    or a
    sbc hl,de
    ret nz
    ld ix,#c000
    ld a,(ix+42)
    or (ix+43)
    ret nz
    ld a,(ix+22)
    cp 1
    jr z,.channels
    ld hl,dac_music.outputs_count
    cp (hl)
    ret nz
.channels:
    ld (header+22),a
    ld (header+32),a
    ld bc,(#c018)
    ld hl,-8000
    add hl,bc
    ld a,h : or l
    jr z,.rate
    ld hl,-4000
    add hl,bc
    ld a,h : or l
    ret nz
.rate:
    ; DE is the byte count. Require whole frames and verify byte rate
    ; and block alignment before any output or bank switch.
    ld a,(header+22)
.scale:
    srl a
    jr c,.verify
    srl d : rr e
    ret c
    sla c : rl b
    jr .scale
.verify:
    ld hl,(#c01c)
    or a
    sbc hl,bc
    ret nz
    ld hl,header
    ld b,40
.loop:
    ld a,(hl)
    cp #ff
    jr z,.skip
    cp (ix)
    ret nz
.skip:
    inc ix : inc hl
    djnz .loop
    ld hl,#c02c
.start:
    ld (pointer),hl
    ld (remain),de
    ld a,1
    ld (playlist.valid),a
    ld a,(header+22)
    cp 1
    jr nz,.multi
    call dac.all_outputs
    ld hl,synth.slots
    ld de,slots
    ld bc,16
    ldir
    ld hl,delays
    ld de,mono
    jr .configure
.multi:
    call dac.quiet
    ld hl,(dac.ports)
    ld a,(header+22)
    cp 4
    jr nz,.pair
    ld a,(hl) : inc hl
    ld (port_a+1),a
    ld a,(hl) : inc hl
    ld (port_b+1),a
.pair:
    ld a,(hl) : inc hl
    ld (port_l+1),a
    ld a,(hl)
    ld (port_r+1),a
    ld hl,two_delay
    ld de,two
    ld a,(header+22)
    cp 2
    jr z,.configure
    ld hl,four_delay
    ld de,quad
.configure:
    ld (begin_frame+1),de
    ld (slow_jump+1),de
    ld (jump+1),de
    ld a,(#c018)
    cp low 8000
    jr z,.normal
    ld de,6
    add hl,de
.normal:
    ld a,(cpu_index)
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ld (delay+1),a
    or a
    jr nz,.single
    ld a,170
    ld (delay+1),a
    ld hl,slow
    ld (jump+1),hl
.single:
    ld hl,pump
    ld (core.pump),hl
    ret
; T per frame = 186 (mono), 171 (two) or 242 (four) + 16 * delay.
; The 44-byte header and each bank end are frame-aligned. Switch banks
; before polling so a pause after reading #FFFF never resumes in ROM.
pump:
    ld a,(var_matrix)
    or a
    jp nz,core.wait_frame
    di
    ld hl,(pointer)
    ld de,(remain)
begin_frame:
    jp mono
mono:
    ld a,(hl)
    inc hl
    ld b,#ff
slots:
    block 16,0
count:
    dec de
    ld a,d
    or e
    jp z,leave
    bit 7,h
    jp z,advance
poll:
    xor a
    in a,(#fe)
    and 31
    cp 31
    jr nz,leave
delay:
    ld a,1
.wait:
    dec a
    jr nz,.wait
jump:
    jp mono
slow:
    ld a,255
.loop:
    dec a
    jr nz,.loop
slow_jump:
    jp mono

; Interleaved PCM. The four-lane loop shares its tail with stereo.
quad:
    ld b,#ff
    ld a,(hl) : inc hl
port_a:
    ld c,0 : out (c),a
    ld a,(hl) : inc hl
port_b:
    ld c,0 : out (c),a
two:
    ld b,#ff
    ld a,(hl) : inc hl
port_l:
    ld c,0 : out (c),a
    ld a,(hl) : inc hl
port_r:
    ld c,0 : out (c),a
    jp count
advance:
    call playlist.next_bank
    ld hl,#c000
    jp poll
leave:
    ld (pointer),hl
    ld (remain),de
    ei
    ret
    endmodule

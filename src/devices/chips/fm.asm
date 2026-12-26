    module fm
chip_name: db "YM2203",0
alg_name: db "Algorithm",0
name: db "Preset",0
patches: dw clean,bell,reed
clean: db "Pure",0
bell: db "Bell",0
reed: db "Reed",0
params:
    field_t chip_name,chip.bank,1,chip.channels
    field_t chip.ch_name,chip.channel,2,chip.channels
    field_t chip.freq_name,chip.hz,3000,0
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t chip.vol_name,chip.level,15,0
    field_t name,chip.patch,2,patches
    field_t alg_name,chip.algorithm,7,0
    field_t chip.feedback_name,chip.feedback,7,0
    field_t chip.depth_name,chip.depth,63,0
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
panel:
    ld hl,params
    ld a,10
    jp fields.init

; #FB/#FA keep the FM DAC enabled. #FF on release restores PSG 1.
put:
    push bc
    ld bc,#fffd
    push af
    ld a,#fb
    sub e
    out (c),a
    out (c),d
    ld b,#bf
    pop af
    out (c),a
pause:
    ld b,16                ; >= 192 YM clocks before the next write
.loop:
    djnz .loop
    pop bc
    ret
stop:
    call clear
    ld bc,#fffd
    out (c),b
    ret
clear:
    ld e,1
    call mute
    dec e
mute:
    ld d,#27
    ld a,#30
    call put
    ld d,#28
    xor a
    call put
    ld a,1
    call put
    ld a,2
    call put
    ld d,#40
.loop:
    ld a,#7f
    call put
    inc d
    ld a,d
    and 3
    cp 3
    jr nz,.loop
    inc d
    bit 4,d
    jr z,.loop
    ret

; Register slot order is 1,3,2,4. A one in the mask denotes a carrier.
carriers: db 8,8,8,8,12,14,14,15
multiples: db 1,1,1,1, 5,3,2,1, 2,1,3,1
solo: db 0
tone:
    ld de,22088
    ld a,4
    call chip.fm_pitch
    ld a,e
    rlca : rlca : rlca
    or h
    ld h,a
    ld a,(chip.bank)
    ld e,a
    ld a,(chip.channel)
    ld c,a
    add a,#a4
    ld d,a
    ld a,h
    call put
    res 2,d
    ld a,l
    call put
    ld a,c
    add a,#b0
    ld d,a
    ld a,(chip.feedback)
    rlca : rlca : rlca
    ld hl,chip.algorithm
    or (hl)
    call put
    ld a,(chip.algorithm)
    ld hl,carriers
    add a,l : ld l,a
    jr nc,.mask
    inc h
.mask:
    ld b,(hl)
    ld a,(solo)
    or a
    jr z,.patch
    ld b,a
.patch:
    ld a,(chip.patch)
    add a,a
    add a,a
    ld hl,multiples
    add a,l : ld l,a
    jr nc,.slots
    inc h
.slots:
    ld a,c
    add a,#30
    ld c,a
.loop:
    ld d,c
    ld a,(hl)
    inc hl
    call put
    ld a,c
    add a,#10
    ld d,a
    srl b
    jr c,.carrier
    ld a,(solo)
    or a
    ld a,127
    jr nz,.level
    ld a,(chip.depth)
    xor 63
    jr .level
.carrier:
    ld a,(chip.level)
    or a
    ld a,127
    jr z,.level
    ld a,(chip.level)
    xor 15
    add a,a
    add a,12
.level:
    call put
    ld a,c
    add a,#20
    ld d,a
    ld a,31
    call put
    ld a,c
    add a,#30
    ld d,a
    xor a
    call put
    ld a,c
    add a,#40
    ld d,a
    xor a
    call put
    ld a,c
    add a,#50
    ld d,a
    ld a,15
    call put
    ld a,c
    add a,#60
    ld d,a
    xor a
    call put
    ld a,c
    add a,4
    ld c,a
    bit 6,a
    jr z,.loop
    ld d,#28
    ld a,(chip.channel)
    or #f0
    call put
    xor a
    ld (solo),a
    ret

masks: db 1,4,2,8
operators: db "Isolated operator",0
test: db "FM channel",0
scenario:
    ld a,32
    ld (chip.depth),a
    ld a,7
    ld (chip.algorithm),a
    ld a,(chip.pos)
    cp 6
    jr nc,.operator
    ld hl,test
    cp 3
    jr c,.chan
    sub 3
    ld b,a
    ld a,1
    ld (chip.bank),a
    ld a,b
.chan:
    ld (chip.channel),a
    jr .save
.operator:
    sub 6
    cp 4
    jr nc,.algorithm
    ld e,a : ld d,0
    ld hl,masks
    add hl,de
    ld a,(hl)
    ld (solo),a
    ld hl,operators
    jr .save
.algorithm:
    sub 4
    ld (chip.algorithm),a
    ld a,1
    ld (chip.patch),a
    ld (chip.bank),a
    ld hl,alg_name
.save:
    ld (chip.detail),hl
    ret
info:
    INK theme.current.text
    TEXT 14,2,"YM2203"
    ld a,(chip.bank)
    inc a
    ld l,18
    call ui.nibble
    TEXT 16,2,"Algorithm       "
    ld a,(chip.pos)
    cp 6
    jr c,.alg
    cp 10
    jr nc,.alg
    TEXT 16,2,"Operator        "
    ld a,(chip.pos)
    sub 5
    jp ui.nibble
.alg:
    ld a,(chip.algorithm)
    jp ui.nibble
    endmodule

    module opl
ports:
    ld de,ports_text
    jp ui.print
ports_text: db "#C4-#C7",0
mode_name: db "Mode",0
modes: dw two,four
two: db "2-op",0
four: db "4-op",0
pan_name: db "Output",0
pans: dw left,right,both
left: db "Left ",0
right: db "Right",0
both: db "L + R",0
pan_bits: db #10,#20,#30
channels:
    dw chip.one,chip.two,chip.three
    dup 15,i
    dw numbers+3*i
    edup
numbers: db "4 ",0,"5 ",0,"6 ",0,"7 ",0,"8 ",0,"9 ",0
    db "10",0,"11",0,"12",0,"13",0,"14",0,"15",0,"16",0,"17",0,"18",0
params:
    field_t chip.ch_name,chip.channel,17,channels
    field_t mode_name,chip.mode,1,modes
    field_t chip.freq_name,chip.hz,3000,0
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t chip.vol_name,chip.level,15,0
    field_t chip.wave_name,chip.wave,7,0
    field_t chip.feedback_name,chip.feedback,7,0
    field_t chip.depth_name,chip.depth,63,0
    field_t pan_name,chip.pan,2,pans
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
panel:
    ld hl,params
    ld a,10
    jp fields.init
; Show 1..6 (pair index) or 1..18 (channel index).
adjust:
    ld a,(chip.mode)
    or a
    ld a,17
    ld hl,chip.ch_name
    jr z,.save
    ld a,5
    ld hl,pair_name
.save:
    ld (params+field_t.name),hl
    ld (params+field_t.max),a
    ld hl,chip.channel
    cp (hl)
    jr nc,.refresh
    ld (hl),0
.refresh:
    ld a,#ff
    ld (fields.previous),a
    ret
pair_name: db "Pair   ",0

put:
    push bc
    push af
    ld a,e
    add a,a
    add a,#c4
    ld c,a : ld b,#ff
    out (c),d
    inc c
    pop af
    out (c),a
pause:
    ld b,1
.loop:
    djnz .loop
    pop bc
    ret
stop:
    call clear
    ; A hand-edited release rate of zero can leave a tone indefinitely.
    ; Silence both operators before returning to OPL2 compatibility mode.
    ld e,1
    call release
    dec e
    call release
    ld de,#0501
    xor a
    call put
border:
    ld a,(theme.current.border)
    out (#fe),a
    ret
release:
    ld d,#40
.loop:
    ld a,#3f
    call put
    res 6,d
    set 7,d
    ld a,#0f
    call put
    res 7,d
    set 6,d
    inc d
    ld a,d
    and 7
    cp 6
    jr nz,.loop
    inc d : inc d
    ld a,d
    cp #58
    jr c,.loop
    ret
clear:
    ld de,#0501
    ld a,1
    call put
    dec d
    xor a
    call put
    dec e
    ld a,#60
    call put
    ld a,#80
    call put
    ld d,#bd
    xor a
    call put
    ld e,1
    call mute
    dec e
    call mute
    jp border
mute:
    ld d,#b8
.loop:
    xor a
    call put
    ld a,d
    add a,#10
    ld d,a
    xor a
    call put
    ld a,d
    sub #11
    ld d,a
    cp #b0
    jr nc,.loop
    ret

slots: db 0,1,2,8,9,10,16,17,18
pairs: db 1,2,4,8,16,32
drums: db #10,8,4,2,1
drum: db 0
tone:
    ld a,(drum)
    or a
    jp nz,rhythm
    ld a,(chip.mode)
    or a
    ld a,(chip.channel)
    jr z,.single
    ld e,a : ld d,0
    ld hl,pairs
    add hl,de
    ld de,#0401
    ld a,(hl)
    call put
    ld a,(chip.channel)
    cp 3
    jr c,.single
    add a,6
.single:
    ld e,0
    cp 9
    jr c,.bank
    inc e
    sub 9
.bank:
    ld c,a
    ld a,(chip.mode)
    or a
    jr z,.two
    push bc
    call configure
    pop bc
    push bc
    ld a,c
    add a,3
    ld c,a
    call last
    pop bc
    jr pitch
.two:
    call last
pitch:
    push bc
    push de
    ld de,10799
    ld a,2
    call chip.fm_pitch
    ld a,e
    rlca : rlca
    or h
    ld h,a
    ld a,(drum)
    or a
    jr nz,.off
    set 5,h
.off:
    pop de
    pop bc
    ld a,c
    add a,#a0
    ld d,a
    ld a,l
    call put
    set 4,d
    ld a,h
    call put
    jp border

; C = local channel, E = bank. Serial connection for each operator pair.
configure:
    ld b,0
    jr setup
last:
    ld b,1
setup:
    push bc
    push de
    ld a,(chip.pan)
    ld e,a : ld d,0
    ld hl,pan_bits
    add hl,de
    ld a,(chip.feedback)
    add a,a
    or (hl)
    pop de
    push af
    ld a,c
    add a,#c0
    ld d,a
    pop af
    call put
    push de
    ld hl,slots
    ld b,0
    add hl,bc
    ld c,(hl)
    ld a,(chip.depth)
    xor 63
    call operator
    ld a,c
    add a,3
    ld c,a
    pop de
    pop hl                      ; saved B,C
    push hl
    ld a,h
    or a
    ld a,(chip.depth)
    jr z,.mod
    ld a,(chip.level)
    or a
    ld a,63
    jr z,.finish
    ld a,(chip.level)
    xor 15
    add a,a
    add a,8
    jr .finish
.mod:
    xor 63
.finish:
    call operator
    pop bc
    ret
operator:
    ld d,c
    set 6,d
    call put
    res 6,d
    set 5,d
    ld a,#21
    call put
    set 6,d
    ld a,#f2
    call put
    ld d,c
    set 7,d
    ld a,#0f
    call put
    set 6,d : set 5,d
    ld a,(chip.wave)
    jp put

rhythm:
    ld e,0
    ld c,6
.loop:
    call last
    call pitch
    inc c
    ld a,c
    cp 9
    jr c,.loop
    ld d,#bd
    ld a,(drum)
    or #20
    call put
    xor a
    ld (drum),a
    jp border

regular: db "2-op channel",0
paired: db "4-op pair",0
stereo: db "Stereo",0
wave: db "Waveform",0
drum_channels: db 6,7,8,8,7
percussion: dw kick,snare,tom,cymbal,hat
kick: db "Bass drum",0
snare: db "Snare",0
tom: db "Tom",0
cymbal: db "Cymbal",0
hat: db "Hi-hat",0
scenario:
    ld a,2
    ld (chip.pan),a
    ld a,34
    ld (chip.depth),a
    ld a,(chip.pos)
    ld hl,regular
    cp 18
    jr c,.channel
    cp 24
    jr nc,.stereo
    ld hl,paired
    ld a,1
    ld (chip.mode),a
    ld a,(chip.pos)
    sub 18
.channel:
    ld (chip.channel),a
    jr .save
.stereo:
    cp 26
    jr nc,.wave
    sub 24
    ld (chip.pan),a
    ld hl,stereo
    jr .save
.wave:
    cp 34
    jr nc,.drum
    sub 26
    ld (chip.wave),a
    ld hl,wave
    jr .save
.drum:
    sub 34
    ld c,a : ld b,0
    ld hl,drums
    add hl,bc
    ld a,(hl)
    ld (drum),a
    ld hl,drum_channels
    add hl,bc
    ld a,(hl)
    ld (chip.channel),a
    ld a,c
    ld de,percussion
    call ui.lookup
    ex de,hl
.save:
    ld (chip.detail),hl
    ret
info:
    INK theme.current.text
    TEXT 10,2,"Channel "
    ld a,(chip.mode)
    or a
    jr z,.output
    TEXT 10,2,"Pair    "
.output:
    TEXT 14,2,"Output"
    ld a,(chip.pan)
    ld de,pans
    ld l,18
    call ui.choice
    TEXT 16,2,"Waveform"
    ld a,(chip.wave)
    ld l,18
    jp ui.nibble
    endmodule

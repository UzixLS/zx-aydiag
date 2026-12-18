    module saa
name: db "SAA1099",0
tests:
    test_t generator.name,init,step,draw,stop
    test_t generator.sound,channels,next,show,stop
    test_t generator.song,song,play,music_screen,stop
    test_t response.name,response.start_saa,response.step,response.draw,stop
    dw 0
channel: dw 0
pitch: dw 227
octave: dw 3
left: dw 9
right: dw 9
mixer: dw 0
noise: dw 0
running: db 0
pos: db 0
timer: db 0
track: db 0
params:
    field_t tone.chan_name,channel,5,names
    field_t frequency,pitch,255,0
    field_t oct,octave,7,0
    field_t lvol,left,15,0
    field_t rvol,right,15,0
    field_t tone.mix_name,mixer,3,tone.mixes
    field_t noise_label,noise,2,0
frequency: db "Frequency code",0
oct: db "Octave",0
lvol: db "Left level",0
rvol: db "Right level",0
noise_label: db "Noise rate",0
names: dw tone.a_name,tone.b_name,tone.c_name,d_name,e_name,f_name
d_name: db "D",0
e_name: db "E",0
f_name: db "F",0

; SAM Coupe interface. D = address, A = data. No readback available.
put:
    ld bc,#01ff
    out (c),d
    dec b
    out (c),a
    ret
stop:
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

; E = channel, H = packed R/L, L = octave, A = pitch.
tone_on:
    push af
    call stop
    ld d,e
    ld a,h
    call put
    set 3,d
    pop af
    call put
    ld a,e
    rrca
    and 3
    or #10
    ld d,a
    ld a,l
    call both
    ld hl,mask
    ld d,0
    add hl,de
    ld e,(hl)
    ld d,#14
    ld a,(mixer)
    and 1
    ld a,0
    jr nz,.tone
    ld a,e
.tone:
    call put
    inc d
    ld a,(mixer)
    inc a
    and 2
    jr z,.noise
    ld a,e
.noise:
    call put
    inc d
    ld a,(noise)
    call both
    ld d,#1c
    ld a,1
    jp put
both:
    ld c,a
    rlca : rlca : rlca : rlca
    or c
    jp put
mask: db 1,2,4,8,16,32
init:
    xor a
    ld (running),a
    ld hl,params
    ld a,7
    jp fields.init
step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.change
    call core.suppress
    ld a,(running)
    xor 1
    ld (running),a
    jr .apply
.change:
    call fields.key
    ret nc
.apply:
    call core.refresh
    ld a,(running)
    or a
    jp z,stop
    ld a,(right)
    rlca : rlca : rlca : rlca
    ld hl,left
    or (hl)
    ld h,a
    ld a,(octave)
    ld l,a
    ld a,(channel)
    ld e,a
    ld a,(pitch)
    jp tone_on
draw:
    call fields.draw
    INK theme.current.text
    TEXT 15,2,"SAM  #01FF / #00FF"
    ld a,(running)
    jp fields.status

channels:
    xor a
    ld (pos),a
start:
    ld a,40
    ld (timer),a
    ld a,(pos)
    srl a
    ld e,a
    ld hl,#0903
    jr nc,.level
    ld h,#90
.level:
    ld a,(mixer)
    push af
    xor a
    ld (mixer),a
    ld a,227
    call tone_on
    pop af
    ld (mixer),a
    jp core.refresh
next:
    ld hl,timer
    dec (hl)
    ret nz
    ld hl,pos
    inc (hl)
    ld a,(hl)
    cp 12
    jp z,core.finish
    jr start
show:
    ld a,(core.finished)
    or a
    ret nz
    INK theme.current.title
    TEXT 7,2,"Channel"
    ld a,(pos)
    srl a
    add a,'A'
    ld l,18
    call ui.char
    ld a,(pos)
    and 1
    ld de,listen.places
    ATXY 9,18
    jp ui.choice

song:
    call stop
    ld hl,saa_song
    ld a,(disk_mode)
    or a
    jr z,.load
    ld hl,track
    ld de,"SA"
    call playlist.load
    ld a,(playlist.valid)
    or a
    ret z
    xor a
    ld (playlist.valid),a
    ld de,(playlist.size)
    ld hl,30
    or a
    sbc hl,de
    ret nc
    ld ix,#c000
    ld b,5
.validate:
    ld l,(ix) : ld h,(ix+1)
    or a
    sbc hl,de
    ret nc
    inc ix : inc ix
    djnz .validate
    ld hl,(#c00a)
    or a
    ld de,#5445
    sbc hl,de
    ret nz
    ld hl,(#c00c)
    ld de,#6172
    or a
    sbc hl,de
    ret nz
    ld hl,#c000
.load:
    ld a,1
    ld (playlist.valid),a
    jp etracker.init
play:
    call playlist.key
    jr nz,song
    ld a,(playlist.valid)
    or a
    ret z
    call etracker.etracker_play
    ld a,(etracker.looped)
    or a
    jp nz,core.finish
    ATXY 10,2
    ld de,etracker.image
    ld b,6
.loop:
    ld a,(de)
    call ui.hex
    inc de
    inc l
    djnz .loop
    ret
music_screen:
    call playlist.draw
    INK theme.current.title
    TEXT 5,2,"E-Tracker / SAA1099"
    INK theme.current.value
    TEXT 8,2,"A  B  C  D  E  F   R/L"
    ret
    endmodule

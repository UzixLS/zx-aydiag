; Text RTTTL reader. HL is the cursor. Only note boundaries leave the DDS.
    module rtttl
track: db 0
speed: dw 0
length: db 0
octave: db 0
cursor: dw 0
title: dw 0
init:
    call ula.stop
    call ula.setup
    ld a,50
    call ula.square
    ld hl,bp_song
    ld a,(disk_mode)
    or a
    jr z,.start
    ld hl,track
    ld de,playlist.rtt_ext
    call playlist.load
    ld a,(playlist.valid)
    or a
    ret z
    ld hl,(playlist.size)
    ld de,#c000
    add hl,de
    jp c,invalid
    ld (hl),0
    ex de,hl
.start:
    ld (title),hl
    ld a,4
    ld (length),a
    ld a,6
    ld (octave),a
    ld de,63
    ld (speed),de
.find:
    ld a,(hl)
    or a
    jp z,invalid
    inc hl
    cp ':'
    jr nz,.find
.settings:
    call peek
    inc hl
    cp ':'
    jr z,.ready
    or a
    jp z,invalid
    cp ','
    jr z,.settings
    push af
    call peek
    cp '='
    jr nz,.bad
    inc hl
    call number
    ld a,d
    or e
    jr z,.bad
    pop af
    cp 'b'
    jr nz,.duration
    ld a,d
    cp 4
    jp nc,invalid
    or a
    jr nz,.bpm
    ld a,e
    cp 25
    jp c,invalid
.bpm:
    ld (speed),de
    jr .settings
.duration:
    cp 'd'
    ld a,e
    jr nz,.octave
    ld (length),a
    jr .settings
.octave:
    ld (octave),a
    jr .settings
.bad:
    pop af
    jp invalid
.ready:
    ld a,1
    ld (playlist.valid),a
    ld (cursor),hl
    ; One whole note in units of 64 samples = sample rate * 15 / (4*bpm).
    ld de,(synth.rate)
    ld hl,0
    ld b,4
.add:
    add hl,de
    djnz .add
    srl d : rr e : srl d : rr e
    or a
    sbc hl,de
    ld de,(speed)
    ld bc,0
.div:
    or a
    sbc hl,de
    jr c,.save
    inc bc
    jr .div
.save:
    ld (speed),bc
    call synth.start
    jr next
step:
    call playlist.key
    jp nz,init
    ld a,(synth.elapsed)
    or a
    ret z
next:
    ld hl,(cursor)
    call peek
    or a
    jp z,core.finish
    call number
    ld a,e
    or a
    jr nz,.len
    ld a,(length)
.len:
    ld b,7
.shift:
    dec b
    jp z,invalid
    srl a
    jr nc,.shift
    jp nz,invalid
    ; B = log2(64 / duration)
    push bc
    call peek
    inc hl
    cp 'p'
    ld c,#ff
    jr z,.oct
    sub 'a'
    cp 7
    jp nc,.bad
    ld de,indices
    add a,e
    ld e,a
    jr nc,.idx
    inc d
.idx:
    ld a,(de)
    ld c,a
    call peek
    cp '#'
    jr nz,.oct
    inc c
    inc hl
.oct:
    ld b,0
    call dot
    call peek
    sub '4'
    cp 4
    jr c,.explicit
    ld a,(octave)
    sub 4
    cp 4
    jr nc,.bad
    jr .note
.explicit:
    inc hl
.note:
    ld d,a
    call dot
    call peek
    or a
    jr z,.store
    cp ','
    jr nz,.bad
    inc hl
.store:
    ld (cursor),hl
    ld hl,(speed)
    ld a,b
    or a
    jr z,.plain
    push de
    ld d,h : ld e,l
    srl d : rr e
    add hl,de
    pop de
.plain:
    ld a,c
    pop bc
    ld e,a
    ld a,b
    or a
    jr z,.duration
.mul:
    add hl,hl
    jr c,.max
    djnz .mul
    jr .duration
.max:
    ld hl,#ffff
.duration:
    ld (synth.duration),hl
    ld a,e
    cp #ff
    jr z,.rest
    ld a,3
    sub d
    ld b,a
    ld a,e
    ld de,pitches
    call ui.lookup
    ex de,hl
    or a
    inc b
    jr .test
.lower:
    srl h : rr l
.test:
    djnz .lower
    jr nc,.tune
    inc hl
.tune:
    jp synth.tune
.rest:
    ld hl,#ff00
    ld (synth.phase),hl
    ld h,0
    ld (synth.delta),hl
    ret
.bad:
    pop bc
invalid:
    xor a
    ld (playlist.valid),a
    call ula.stop
    jp core.refresh
dot:
    call peek
    cp '.'
    ret nz
    inc hl
    inc b
    ret
peek:
    ld a,(hl)
    or a
    ret z
    cp 33
    jr nc,.case
    inc hl
    jr peek
.case:
    or #20
    ret
number:
    ld de,0
.loop:
    call peek
    sub '0'
    cp 10
    ret nc
    inc hl
    ex de,hl
    add hl,hl
    ld b,h : ld c,l
    add hl,hl : add hl,hl : add hl,bc
    ld b,0 : ld c,a
    add hl,bc
    ex de,hl
    jr .loop
indices: db 9,11,0,2,4,5,7
pitches: dw 2093,2217,2349,2489,2637,2794,2960,3136,3322,3520,3729,3951,4186
draw:
    call playlist.draw
    INK theme.current.title
    TEXT 6,2,"RTTTL"
    ld a,(playlist.valid)
    or a
    jr nz,.valid
    INK theme.current.text
    TEXT 8,2,"                            "
    ret
.valid:
    INK theme.current.value
    ld de,(title)
    ATXY 8,2
    ld b,28
.loop:
    ld a,(de)
    cp ':'
    jr z,.pad
    inc de
    call ui.char
    djnz .loop
    ret
.pad:
    ld a,' '
    call ui.char
    djnz .pad
    ret
    endmodule

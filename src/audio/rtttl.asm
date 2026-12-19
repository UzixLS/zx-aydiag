; Text RTTTL reader. HL is the cursor. Long notes use several DDS batches.
    module rtttl
track: db 0
speed: dw 0                   ; BPM during header parsing, then samples per quarter
length: db 0
octave: db 0
cursor: dw 0
title: dw 0
chunks: db 0
chunk_size: dw 0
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
    jr nz,.value
    inc hl
.value:
    call number
    pop af
    cp 'b'
    jr nz,.default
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
    jr .end_field
.default:
    cp 'd'
    jr nz,.octave
    ld a,e
    ld (length),a
    jr .end_field
.octave:
    cp 'o'
    jr nz,.end_field
    ld a,e
    ld (octave),a
.end_field:
    ; Skip the rest of this field, including unsupported controls like s and v.
    ld a,(hl)
    or a
    jp z,invalid
    inc hl
    cp ','
    jr z,.settings
    cp ':'
    jr nz,.end_field
.ready:
    ld a,1
    ld (playlist.valid),a
    ld (cursor),hl
    ; HL:BC = rate * 60. Even at 25 BPM a double-dotted quarter fits in HL.
    ld de,(synth.rate)
    ld hl,0
    xor a
    ld b,60
.add:
    add hl,de
    adc a,0
    djnz .add
    ld b,h : ld c,l
    ld h,0 : ld l,a
    ld de,(speed)
    call math.divide
    ld (speed),hl
    call synth.start
    jr next
step:
    call playlist.key
    jp nz,init
    ld a,(synth.elapsed)
    or a
    ret z
    ld hl,chunks
    dec (hl)
    jr z,next
    ld hl,(chunk_size)
    ld (synth.duration),hl
    ret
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
    ; B = log2(64 / duration). Keep it until the note has been parsed.
    push bc
    ld bc,0
    call modifier
    call sharp
    cp ','                    ; empty step between two delimiters
    jr z,.pause
    inc hl
    cp 'p'
    jr nz,.pitch
.pause:
    ld c,#ff
    jr .oct
.pitch:
    sub 'a'
    cp 8
    jp nc,.bad
    ld de,indices
    add a,e
    ld e,a
    jr nc,.idx
    inc d
.idx:
    call sharp
    ld a,(de)
    add a,c
    ld c,a
.oct:
    call modifier
    sub '0'
    cp 8
    jr c,.explicit
    ld a,(octave)
    cp 8
    jp nc,.bad
    jr .note
.explicit:
    inc hl
.note:
    ld d,a : ld e,c
    call modifier
    or a
    jr z,.store
    cp ','
    jp nz,.bad
    inc hl
.store:
    ld (cursor),hl
    ld hl,(speed)
    ld a,b
    or a
    jr z,.plain
    push de
    cp '&'
    jr nz,.dots
    add hl,hl
    ld b,h : ld c,l
    ld hl,0
    adc hl,hl
    ld de,3
    call math.divide          ; triplet, 2/3 of the normal duration
    jr .modified
.dots:
    ld d,h : ld e,l
    srl d : rr e
    add hl,de
    cp ';'
    jr nz,.modified
    srl d : rr e
    add hl,de
.modified:
    pop de
.plain:
    pop bc
    ld a,b
    sub 4                     ; log2(4 / duration)
    ld b,a
    ld a,1
    jr z,.duration
    jr c,.short
    ; Split long notes into equal batches without restarting the oscillator.
.mul:
    bit 7,h
    jr nz,.split
    add hl,hl
    djnz .mul
    jr .duration
.split:
    add a,a
    djnz .split
    jr .duration
.short:
    srl h : rr l
    inc b
    jr nz,.short
    jr nc,.duration
    inc hl
.duration:
    ld (chunks),a
    ld (chunk_size),hl
    ld (synth.duration),hl
    ld a,e
    cp #ff
    jr z,.rest
    ld a,7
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
    ld (synth.elapsed),a
    call ula.stop
    jp core.refresh
sharp:
    call peek
    cp '#'
    ret nz
    ld c,1
    inc hl
    jr peek
; Accept the common placements before or after the octave.
; Return the next non-space character in A.
modifier:
    call peek
    cp '.'
    jr z,.found
    cp ';'
    jr z,.found
    cp '&'
    ret nz
.found:
    inc hl
    ld b,a
peek:
    ld a,(hl)
    or a
    ret z
    cp 33
    jr nc,.case
    inc hl
    jr peek
.case:
    cp '_'                    ; alternate sharp in text collections
    jr nz,.fold
    ld a,'#'
.fold:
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
indices: db 9,11,0,2,4,5,7,11    ; A..H, H aliases B
pitches: dw 2093,2217,2349,2489,2637,2794,2960,3136,3322,3520,3729,3951,4186
    endmodule

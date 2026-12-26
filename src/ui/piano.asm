    module piano
; Matrix row, mask and centre column. Negative columns denote black keys.
keys: block 8
matrix:
    db 1,1,5,  2,2,-6,  1,2,8,  2,4,-9,  1,4,11
    db 1,8,14, 2,16,-15,1,16,17,5,16,-18,6,16,20
    db 5,8,-21,6,8,23,  6,4,26
labels: db "AWSEDFTGYHUJK"
base: db 60
oct_key: db 0
title: db "Piano",0
; Ranks 1..13 are newest first, 0 is up, #ff ignores a held key
; after Panic or an octave change. Preserve voices across chord edits.
state: block 13
owner: block 13               ; key index -> voice or #ff
used: block 13
voices: db 0
limits: dw 0
reset: dw 0
; A = voice count, B/C = lowest/highest starting C. HL = driver
; callback receiving A = voice, D = MIDI key, HL = Hz (0 for off).
init:
    ld (send+1),hl
    ld (voices),a
    ld (limits),bc
    ld a,60
    ld (base),a
    xor a
    ld (oct_key),a
    ld hl,0
    ld (reset),hl
clear:
    ld hl,state
    ld b,13
.loop:
    ld (hl),a
    inc hl
    djnz .loop
    ld b,13
.free:
    ld (hl),#ff
    inc hl
    djnz .free
    ld b,13
.empty:
    ld (hl),0
    inc hl
    djnz .empty
    ret

step:
    ; Resolve the whole chord from the same snapshot used to detect
    ; transitions during sustained Beeper and Covox playback.
    ld hl,keys
    ld bc,#fefe
.read:
    in a,(c)
    and 31
    ld (hl),a
    inc hl
    rlc b
    jr c,.read
    ; A is both a note and a navigation key. Read the other controls
    ; independently so that a chord cannot mask Space or an octave change.
    ld a,(keys+7)
    and 5
    cp 5
    jp nz,core.back
    ld a,(keys)
    bit 0,a
    jr nz,.controls
    ld a,(keys+4)
    bit 0,a
    jp z,core.back
.controls:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,.panic
    ; Enter can change between the menu poll and the snapshot.
    ld a,(core.lock)
    or a
    jr nz,.octave
    ld a,(keys+6)
    bit 0,a
    jr z,.panic
.octave:
    ld a,(keys+5)
    cpl
    and 3
    ld hl,oct_key
    cp (hl)
    jr nz,.change
    ld a,(var_input_key)
    cp INPUT_KEY_RIGHT
    jr z,.up
    cp INPUT_KEY_LEFT
    jr z,.down
    jr scan
.change:
    ld (hl),a
    or a
    jr z,scan
    dec a
    jr nz,.down
.up:
    ld a,(base)
    ld hl,limits
    cp (hl)
    jr nc,scan
    add a,12
    jr .shift
.down:
    ld a,(base)
    ld hl,limits+1
    cp (hl)
    jr z,scan
    sub 12
.shift:
    ld (base),a
    call show_base
    xor a
    jr .mute
.panic:
    call core.suppress
    ld a,1
.mute:
    ld hl,(reset)
    ld b,a
    ld a,h
    or l
    ld a,b
    jr z,.normal
    call core.invoke
    ld a,#ff
    call clear
    jr .paint
.normal:
    ld hl,state
    ld b,13
.loop:
    ld (hl),#ff
    inc hl
    djnz .loop
    call reconcile
.paint:
    call paint

scan:
    ld ix,matrix
    ld hl,state
    ld c,0
    ld b,13
.loop:
    push hl
    ld hl,keys
    ld e,(ix)
    ld d,0
    add hl,de
    ld a,(hl)
    pop hl
    and (ix+1)
    jr nz,.up
    ld a,(hl)
    or a
    jr nz,.next
    ld d,1
    ld e,0
    jr .rank
.up:
    ld e,(hl)
    ld (hl),0
    ld a,e
    inc a
    jr z,.next
    dec a
    jr z,.next
    ld d,#ff
.rank:
    ; Shift only keys older than the one just removed.
    push hl
    push bc
    ld hl,state
    ld b,13
.shift:
    ld a,(hl)
    cp 255
    jr z,.skip
    cp e
    jr c,.skip
    jr z,.skip
    add a,d
    ld (hl),a
.skip:
    inc hl
    djnz .shift
    pop bc
    pop hl
    bit 7,d
    jr nz,.changed
    inc (hl)
.changed:
    inc c
    call colour
.next:
    inc hl
    ld de,3
    add ix,de
    djnz .loop
    ld a,c
    or a
    ret z

; Release old voices first. A note that was displaced can reclaim
; any free voice without retriggering notes that are still sounding.
reconcile:
    ld d,0
    call pass
    ld d,1
pass:
    ld ix,state
    ld c,0
.loop:
    ld a,(ix)
    dec a
    ld hl,voices
    cp (hl)
    ld a,(ix+13)
    jr c,.held
    cp 255
    jr z,.next
    ld (ix+13),255
    ld b,0
    jr .change
.held:
    cp 255
    jr nz,.next
    ld a,d
    or a
    jr z,.next
    ld hl,used
    xor a
.find:
    bit 0,(hl)
    jr z,.found
    inc hl
    inc a
    jr .find
.found:
    ld (ix+13),a
    ld b,1
.change:
    push bc
    push de
    push ix
    push af
    ld hl,used
    ld e,a
    ld d,0
    add hl,de
    ld (hl),b
    ld a,(base)
    add a,c
    push af
    ld hl,0
    dec b
    jr nz,.off
    ld de,hz
    call ui.lookup
    ex de,hl
.off:
    pop af
    ld d,a
    pop af
    call send
    pop ix
    pop de
    pop bc
.next:
    inc ix
    inc c
    ld a,c
    cp 13
    jr nz,.loop
    ret
send:
    jp 0
hz:
    lua allpass
        for n=0,120 do
            _pc("dw "..math.floor(440*2^((n-69)/12)+0.5))
        end
    endlua

draw:
    INK theme.current.text
    TEXT 4,2,"Voices"
    INK theme.current.value
    ld a,(voices)
    ld e,a : ld d,0
    ld l,12
    call ui.number
    INK theme.current.text
    TEXT 7,2,"First key"
keyboard:
    call show_base
    INK theme.current.title
    TEXT 18,5,"C  D  E  F  G  A  B  C"
    INK theme.current.cursor
    TEXT 22,1,"ENTER Panic       SPACE Back "
    INK theme.current.text
    TEXT 23,1,"O/P Octave   Hold for chords"
    ld ix,matrix
    ld de,labels
    ld b,13
.labels:
    ld a,(ix+2)
    ld h,15
    bit 7,a
    jr z,.white
    neg
    ld h,12
.white:
    ld l,a
    ld a,(de)
    call ui.char
    inc de
    inc ix : inc ix : inc ix
    djnz .labels
    ; A thin rim also separates the ivory keys from the day background.
    ld hl,#4f24
    call rim
    ld hl,#5004
    call rim
    ld hl,#484d
    ld c,3
.seams:
    push hl
    ld b,8
.split:
    set 7,(hl)
    ld a,l
    add a,12
    ld l,a
    set 7,(hl)
    sub 12
    ld l,a
    inc h
    djnz .split
    pop hl
    ld de,32
    add hl,de
    dec c
    jr nz,.seams
    ld hl,#4844
    ld c,6
.sides:
    push hl
    ld b,8
.edges:
    set 7,(hl)
    ld a,l
    add a,23
    ld l,a
    set 0,(hl)
    sub 23
    ld l,a
    inc h
    djnz .edges
    pop hl
    ld de,32
    add hl,de
    dec c
    jr nz,.sides
    ; Vertical key divisions on the lower three character rows.
    ld hl,#48a4
    ld c,3
.row:
    push hl
    ld b,8
.key:
    push hl
    dup 8
    set 7,(hl)
    inc h
    edup
    pop hl
    inc l : inc l : inc l
    djnz .key
    pop hl
    ld de,32
    add hl,de
    dec c
    jr nz,.row
paint:
    ld ix,matrix
    ld hl,state
    ld b,13
.loop:
    call colour
    inc hl
    inc ix : inc ix : inc ix
    djnz .loop
    ret

; The white keys have a narrow upper section between the accidentals.
; Colour only cells owned by this key, even when its neighbours are down.
colour:
    push bc
    push hl
    ld a,(hl)
    dec a
    cp 13
    ld d,theme.ivory
    jr nc,.natural
    ld a,(theme.current.cursor)
    ld d,a
.natural:
    ld a,(ix+2)
    bit 7,a
    jr nz,.black
    ld l,a : ld h,10
    call ui.attr
    ld b,3
.top:
    ld (hl),d
    ld a,(ix+2)
    cp 5
    jr z,.left
    cp 14
    jr z,.left
    cp 26
    jr nz,.right
.left:
    dec l
    ld (hl),d
    inc l
.right:
    cp 11
    jr z,.edge
    cp 23
    jr z,.edge
    cp 26
    jr nz,.advance
.edge:
    inc l
    ld (hl),d
    dec l
.advance:
    ld a,l
    add a,32
    ld l,a
    djnz .top
    dec l
    ld c,3
    jr .rect
.black:
    neg
    ld l,a
    ld a,d
    cp theme.ivory
    jr nz,.active
    ld d,theme.ebony
    jr .black_key
.active:
    ld d,theme.accidental_down
.black_key:
    ld h,10
    call ui.attr
    ld c,2
.rect:
    ld b,3
.line:
    push hl
    ld (hl),d
    inc hl
    ld (hl),d
    ld a,c
    cp 2
    jr z,.skip
    inc hl
    ld (hl),d
.skip:
    pop hl
    push de
    ld de,32
    add hl,de
    pop de
    djnz .line
    pop hl
    pop bc
    ret
rim:
    ld b,24
.loop:
    ld (hl),#ff
    inc l
    djnz .loop
    ret
show_base:
    INK theme.current.value
    ATXY 7,12
    ld a,(base)
    jp midi_view.note
    endmodule

    module midi_view
; A = MIDI note, HL = screen position. Middle C is C4, key 60.
note:
    push af
    ld b,0
.oct:
    cp 12
    jr c,.name
    sub 12
    inc b
    jr .oct
.name:
    add a,a
    ld e,a : ld d,0
    push hl
    ld hl,notes
    add hl,de
    ex de,hl
    pop hl
    ld a,(de)
    call ui.char
    inc de
    ld a,(de)
    cp ' '
    call nz,ui.char
    ld a,b
    or a
    jr nz,.positive
    ld a,'-'
    call ui.char
    ld b,2
.positive:
    ld a,b
    add a,'0'-1
    call ui.char
    ld a,' '
    call ui.char
    pop af
number:
    ld e,a : ld d,0
    jp ui.number
notes: db "C C#D D#E F F#G G#A A#B "

    endmodule

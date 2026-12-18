    module piano
; Matrix row, mask and centre column. Negative columns denote black keys.
matrix:
    db #fd,1,5,  #fb,2,-6,  #fd,2,8,  #fb,4,-9,  #fd,4,11
    db #fd,8,14, #fb,16,-15,#fd,16,17,#df,16,-18,#bf,16,20
    db #df,8,-21,#bf,8,23,  #bf,4,26
labels: db "AWSEDFTGYHUJK"
base: db 60
oct_key: db 0
state: block 13                 ; up, down, muted until release
init:
    call midi_tx.open
    jp c,core.unavailable
    xor a
    ld (oct_key),a
    ld hl,state
    ld b,13
.clear:
    ld (hl),a
    inc hl
    djnz .clear
    call midi_panel.set_program
    jp midi.check

step:
    ; A is both a note and a navigation key. Read the other controls
    ; independently so that a chord cannot mask Space or an octave change.
    ld a,#7f
    in a,(#fe)
    and 5
    cp 5
    jp nz,core.back
    ld a,#fe
    in a,(#fe)
    bit 0,a
    jr nz,.controls
    ld a,#ef
    in a,(#fe)
    bit 0,a
    jp z,core.back
.controls:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,.panic
    ld a,#df
    in a,(#fe)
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
    cp 108
    jr nc,scan
    add a,12
    jr .shift
.down:
    ld a,(base)
    cp 12
    jr z,scan
    sub 12
.shift:
    ld (base),a
    call midi_tx.release
    call show_base
    jr .mute
.panic:
    call core.suppress
    call midi_tx.panic
.mute:
    ld hl,state
    ld b,13
.loop:
    ld (hl),2
    inc hl
    djnz .loop
    call paint

scan:
    ld ix,matrix
    ld hl,state
    ld c,0
.loop:
    ld a,(ix)
    in a,(#fe)
    and (ix+1)
    jr nz,.up
    ld a,(hl)
    or a
    jr nz,.next
    inc (hl)
    ld a,(midi_panel.velocity)
    ld e,a
    ld a,#90
    jr .emit
.up:
    ld a,(hl)
    ld (hl),0
    dec a
    jr nz,.next
    ld e,0
    ld a,#80
.emit:
    push hl
    push af
    ld a,(base)
    add a,c
    ld d,a
    pop af
    call midi_panel.send
    pop hl
    call colour
.next:
    inc hl
    ld de,3
    add ix,de
    inc c
    ld a,c
    cp 13
    jr c,.loop
    jp midi.check

draw:
    ld a,(midi_port.error)
    or a
    jp nz,midi_view.error
    INK theme.current.text
    TEXT 4,2,"Channel   Program   Velocity"
    TEXT 7,2,"First key"
    INK theme.current.value
    ATXY 5,2
    ld de,(midi_panel.channel)
    call ui.number
    ATXY 5,12
    ld de,(midi_panel.program)
    call ui.number
    ATXY 5,22
    ld de,(midi_panel.velocity)
    call ui.number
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
    cp 1
    ld d,theme.ivory
    jr nz,.natural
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

; A..F in hardware order. The meter shows the two independent amplitude
; nibbles sent to each channel. Only repaint a pair when its byte changes.
    module saa_view
previous: block 6
off: block #16,0
draw:
    call playlist.draw
    INK theme.current.title
    TEXT 5,2,"E-Tracker"
    ATXY 5,20
    ld a,(saa.device)
    ld de,saa.devices
    call ui.choice
    TEXT 7,5,"LEFT      CH     RIGHT"
    INK theme.current.text
    TEXT 21,2,"T Tone   N Noise   Level 0-F"
    ld c,'A'
    ld h,9
.labels:
    INK theme.current.empty
    ld l,13
    ld a,'T'
    call ui.char
    ld l,17
    ld a,'N'
    call ui.char
    INK theme.current.cursor
    ld l,15
    ld a,c
    call ui.char
    inc h : inc h
    inc c
    ld a,c
    cp 'G'
    jr nz,.labels
    ld hl,previous
    ld b,6
.reset:
    ld (hl),#ff
    inc hl
    djnz .reset
    ld ix,off
    jr render

update:
    ld ix,etracker.image
render:
    ld c,(ix+#14)
    ld b,(ix+#15)
    ld iy,previous
    ld h,9
.channel:
    ld l,13
    push hl
    call ui.attr
    rr c
    call lamp
    inc l : inc l : inc l : inc l
    rr b
    call lamp
    pop hl
    ld a,(ix)
    cp (iy)
    jr z,.next
    ld (iy),a
    push bc
    push hl
    INK theme.current.meter
    ld l,1
    call ui.nibble
    ld l,10
    ld de,#06ff
    ld a,(ix)
    call bar
    pop hl
    push hl
    INK theme.current.value
    ld l,29
    ld a,(ix)
    rrca : rrca : rrca : rrca
    push af
    call ui.nibble
    pop af
    ld l,20
    ld de,#6001
    call bar
    pop hl
    pop bc
.next:
    inc ix : inc iy
    inc h : inc h
    ld a,h
    cp 21
    jr nz,.channel
    ret

lamp:
    ld a,(theme.current.empty)
    jr nc,.set
    ld a,(theme.current.success)
.set:
    ld (hl),a
    ret

; Two segments per character. D selects the inner half, E the direction.
; A row of ticks under the segments marks the scale even during rests.
bar:
    and 15
    ld c,a
    call ui.attr
    ld b,8
.cell:
    ld a,(ui.ink)
    ld (hl),a
    push hl
    ld a,h
    rlca : rlca : rlca
    and #18
    or #41
    ld h,a
    ld a,c
    or a
    jr z,.paint
    dec c
    ld a,d
    jr z,.paint
    dec c
    ld a,#66
.paint:
    dup 4
    ld (hl),a
    inc h
    edup
    inc h
    ld a,b
    dec a
    ld a,d
    jr z,.tick
    ld a,#66
.tick:
    ld (hl),a
    pop hl
    ld a,l
    add a,e
    ld l,a
    djnz .cell
    ret
    endmodule

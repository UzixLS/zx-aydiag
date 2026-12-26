    module probe
results: block 7,0
init:
    call chip.open
    ld hl,results
    ld de,results+1
    ld bc,6
    ld (hl),0
    ldir
    ld de,probes
    jp chip.route
probes: dw ym,mos,yamaha
step:
    jp core.finish

; Check both edges. A floating bus or a latched status is not a pass.
ym:
    ld e,0
    ld a,1
    ld (results+6),a
    ld hl,results
    call ym_one
    inc e
ym_one:
    ld d,#24
    ld a,#ff
    call fm.put
    inc d
    ld a,3
    call fm.put
    inc d
    ld a,#ff
    call fm.put
    ld d,#27
    ld c,1
    call timer
    inc c
    call timer
    ; Sample BUSY immediately following a data write, then after a frame.
    ld bc,#fffd
    ld a,#f9
    sub e
    out (c),a
    ld a,#40
    out (c),a
    ld b,#bf
    ld a,#7f
    out (c),a
    ld b,#ff
    in a,(c)
    ld d,a
    halt
    in a,(c)
    cpl
    and d
    and #80
    ld (hl),a
    inc hl
    ret
timer:
    call status
    and 3
    ld b,a
    ld a,c
    add a,a
    add a,a
    or c
    call fm.put
    halt
    call status
    and 3
    xor c
    or b
    ld b,a
    ; While one timer is running the other chip must remain clear.
    ld a,e
    xor 1
    ld e,a
    call status
    and 3
    jr z,.ok
    xor a
    ld (results+6),a
.ok:
    ld a,e
    xor 1
    ld e,a
    ld a,#30
    call fm.put
    call status
    and 3
    or b
    jr nz,.bad
    inc (hl)
    inc hl
    ret
.bad:
    xor a
    ld (results+6),a
    inc hl
    ret
status:
    push bc
    ld bc,#fffd
    ld a,#f9
    sub e
    out (c),a
    in a,(c)
    pop bc
    ret
mos:
    ld d,#0f
    ld a,#10
    call sid.put
    ld d,#14
    ld a,#f0
    call sid.put
    ld d,#12
    ld a,#28
    call sid.put
    halt
    ld d,#1b
    call sid.read
    ld e,a
    ld d,#12
    ld a,#21
    call sid.put
    halt
    ld d,#1b
    call sid.read
    ld c,a
    halt
    call sid.read
    xor c
    jr z,.env
    ld a,e
    or a
    jr nz,.env
    ld a,1
    ld (results),a
.env:
    inc d
    call sid.read
    ld c,a
    ld d,#12
    ld a,#20
    call sid.put
    halt
    ld d,#1c
    call sid.read
    cp 16
    ret nc
    ld a,c
    cp 224
    ret c
    ld (results+1),a
    ret
yamaha:
    ld hl,results
    ld de,#0200
    ld a,#ff
    call opl.put
    inc d
    ld a,#ff
    call opl.put
    inc d
    ld c,1
    ld b,#c0
    call opl_timer
    inc c
    ld b,#a0
opl_timer:
    call opl_status
    push af
    ld a,c
    call opl.put
    halt
    call opl_status
    xor b
    ld b,a
    pop af
    or b
    ld b,a
    ld a,#60
    call opl.put
    ld a,#80
    call opl.put
    call opl_status
    or b
    jr nz,.end
    inc (hl)
.end:
    inc hl
    ret
opl_status:
    ld a,#ff
    in a,(#c4)
    and #e0
    ret

draw:
    INK theme.current.title
    ld de,headings
    ld a,(banked.device)
    ATXY 4,2
    call ui.choice
    ld a,(banked.device)
    ld de,rows
    call ui.lookup
    ld ix,results
    ATXY 6,2
.loop:
    INK theme.current.text
    call ui.print
    push de
    ld l,17
    ld a,(ix)
    or a
    jr z,.unknown
    INK theme.current.success
    call ui.literal
    db "OK           ",0
    jr .next
.unknown:
    INK theme.current.warning
    call ui.literal
    db "NO READBACK",0
.next:
    pop de
    inc ix
    inc h : inc h
    ld l,2
    ld a,(de)
    or a
    jr nz,.loop
    INK theme.current.text
    ld a,(banked.device)
    cp 2
    jr nz,.audio
    TEXT 12,2,"OPL3 4-op / stereo"
    INK theme.current.warning
    TEXT 14,2,"Verify by listening"
    INK theme.current.text
.audio:
    TEXT 20,2,"Check audio in Sound test"
    ret
headings: dw ym_title,sid_title,opl_title
ym_title: db "YM2203 status",0
sid_title: db "Voice 3 response",0
opl_title: db "OPL timers only",0
rows: dw ym_rows,sid_rows,opl_rows
ym_rows:
    db "1 Timer A",0,"1 Timer B",0,"1 BUSY",0
    db "2 Timer A",0,"2 Timer B",0,"2 BUSY",0,"Independent",0,0
sid_rows: db "OSC3",0,"ENV3",0,0
opl_rows: db "Timer 1",0,"Timer 2",0,0
    endmodule

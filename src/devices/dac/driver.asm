    module outputs
ports:
    db #fb,0,0,0
    db #dd,0,0,0
    db gs.data,0,0,0
    db #df,0,0,0
    db #0f,#4f,0,0
    db #fb,#4f,0,0
    db #0f,#1f,#4f,#5f
    db #f1,#f3,#f9,#fb

; Menu and tests use the same zero-padded group of four ports at HL.
selected_ports:
    ld a,(profile)
    ld l,a : ld h,0
    add hl,hl : add hl,hl
    ld de,ports
    add hl,de
    ret

; Count the populated ports of the selected profile, preserving HL.
count_ports:
    push hl
    ld b,4
.scan:
    ld a,(hl)
    or a
    jr z,.end
    inc hl
    djnz .scan
.end:
    ld a,4
    sub b
    pop hl
    ret

; A session starts only once the test is ready to produce samples.
; Keep routing/scan changes and the timed loops free of GS commands.
active_ports: dw 0
open:
    ld (active_ports),hl
    ld a,(hl)
    cp gs.data
    jr nz,neutral
    ld a,gs.covox
    call gs.command
    push af
    call neutral
    pop af
    ret

; A finished test can receive a second stop on return to its menu.
close:
    ld hl,(active_ports)
    ld a,h
    or l
    ret z
    ld de,0
    ld (active_ports),de
    ld a,(hl)
    cp gs.data
    jr nz,neutral
    call neutral              ; centre the DAC before leaving Covox mode
    ld a,gs.reset_flags
    jp gs.command

; A = output code, C = low port byte. The sample loop has a separate
; fixed-time path. Editors and neutral output use this port convention.
put:
    ld b,#ff
    out (c),a
    ret

; Send midscale to each physical output of the group at HL.
neutral:
    ld d,4
.loop:
    ld a,(hl)
    or a
    ret z
    ld c,a
    ld a,#80
    call put
    inc hl
    dec d
    jr nz,.loop
    ret
    endmodule

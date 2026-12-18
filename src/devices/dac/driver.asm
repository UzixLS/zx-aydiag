    module outputs
ports:
    db #fb,0,0,0
    db #dd,0,0,0
    db #b3,0,0,0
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

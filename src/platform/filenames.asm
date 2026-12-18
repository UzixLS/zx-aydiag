; TR-DOS tools store the last two extension bytes in the load address.
; Our sector loader only needs the length and position fields.
    module playlist
pt3_ext: db "pt3"
ts_ext:  db "ts "
etc_ext: db "etc"
rtt_ext: db "rtt"

; IX = directory entry, DE = lowercase three-byte extension. Return Z
; on a complete match. Digits are literal, TS accepts NUL or space.
matches:
    ld h,d : ld l,e
    ld a,(ix+8)
    or #20
    cp (hl)
    ret nz
    inc hl
    ld a,(ix+9)
    or #20
    cp (hl)
    ret nz
    inc hl
    ld a,(ix+10)
    or a
    jr z,.fold
    cp 'A'
    jr c,.compare
.fold:
    or #20
.compare:
    cp (hl)
    ret

; Trim only the right-hand padding and clear a longer previous name.
show_name:
    TEXT 3,2,"            "
    ld hl,extension-1
    ld b,8
.trim:
    ld a,(hl)
    cp ' '
    jr nz,.print
    dec hl
    djnz .trim
    ret
.print:
    ATXY 3,2
    ld de,name
    call text
    ld a,'.'
    call ui.char
    ld de,extension
    ld b,3
    jp text
    endmodule

    module report
draw:
    INK theme.current.text
    TEXT 4,2,"Detected"
    ld a,(ay.detected)
    ld b,a
    ld a,(ay.shared)
    or a
    ld a,b
    jr z,.name
    ld a,4
.name:
    ld de,hardware
    ATXY 4,13
    INK theme.current.value
    call ui.choice
    INK theme.current.text
    TEXT 5,2,"Stage"
    ld a,(check.phase)
    ld de,stages
    ATXY 5,13
    INK theme.current.value
    call ui.choice
    INK theme.current.title
    TEXT 7,2,"Register   0123456789ABCD"
    INK theme.current.text
    TEXT 8,2,"PSG 1"
    TEXT 9,2,"PSG 2"
    ld de,check.results
    ATXY 8,13
    call row
    ATXY 9,13
    call row
    INK theme.current.text
    TEXT 11,2,"+ Pass   ! Fail   - Untested"
    TEXT 13,2,"Passes         Errors"
    ld de,(check.passes)
    ATXY 13,9
    call ui.decimal
    ld de,(check.errors)
    ld a,d
    or e
    jr z,.good
    INK theme.current.error
.good:
    ATXY 13,24
    call ui.decimal
    ld a,(check.badchip)
    or a
    jp z,.status
    INK theme.current.error
    TEXT 15,2,"FIRST ERROR"
    INK theme.current.text
    TEXT 16,2,"PSG"
    ld a,(check.badchip)
    call ui.nibble
    TEXT 16,12,"Register #"
    ld a,(check.badreg)
    call ui.hex
    TEXT 18,2,"EXP    READ    XOR"
    INK theme.current.value
    ATXY 19,2
    ld a,(check.expected)
    call ui.hex
    ATXY 19,9
    ld a,(check.actual)
    call ui.hex
    ATXY 19,17
    ld a,(check.delta)
    call ui.hex
    ret
.status:
    ld a,(core.finished)
    or a
    ret z
    ld a,(ay.detected)
    cp 3
    jr z,.pass
    ld a,(ay.shared)
    or a
    jr nz,.pass
    INK theme.current.warning
    TEXT 17,2,"Only one selector responds"
.pass:
    INK theme.current.success
    TEXT 15,2,"PASS"
    ret
row:
    ld b,14
.loop:
    ld a,(de)
    inc de
    or a
    jr z,.blank
    dec a
    jr nz,.bad
    INK theme.current.success
    ld a,'+'
    jr .print
.bad:
    INK theme.current.error
    ld a,'!'
    jr .print
.blank:
    INK theme.current.text
    ld a,'-'
.print:
    call ui.char
    djnz .loop
    ret
hardware: dw none,first,second,both,single
none: db "NO READBACK     ",0
first: db "PSG 1 ONLY      ",0
second: db "PSG 2 ONLY      ",0
both: db "TWO SELECTORS   ",0
single: db "SINGLE / SHARED ",0
stages: dw cfg,cfg,read,address,pair
cfg: db "CONFIGURATION",0
read: db "REGISTER BITS",0
address: db "ADDRESSES    ",0
pair: db "TURBOSOUND   ",0
    endmodule

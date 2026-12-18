; Exercise all eight data lines on five full-width registers. Read each
; write twice without another data write. Disagreement is evidence of an
; unstable transaction, not proof of which end of the bus is at fault.
    module bus
title: db "Data bus test",0
stress: db "I/O stress test",0
regs: db 0,2,4,11,12
burst: db 0
seed: dw 1
; Per selector: observed highs, observed lows, mismatches, unequal pairs.
lines: block 8,0
init:
    call check.clear
    ld a,(core.again)
    or a
    jr nz,.start
    ld hl,lines
    ld de,lines+1
    ld (hl),0
    ld bc,7
    ldir
    call ay.probe
    ld a,(ay.mode)
    or a
    jr nz,.start
    ld a,(ay.shared)
    or a
    jr nz,.start
    ; A completely failed echo must not suppress the diagnostics.
    ld a,3
    ld (ay.active),a
.start:
    call ay.first
    xor a
    ld (burst),a
    ret
step:
    ld ix,lines
    ld a,(ay.chip)
    or a
    jr z,.first
    ld ix,lines+4
.first:
    ld a,(core.kind)
    cp 10
    jr nz,.random
    ld a,(burst)
    ld hl,regs
    ld e,a : ld d,0
    add hl,de
    ld d,(hl)
    ld hl,check.patterns
    ld b,check.patterns_end-check.patterns
.fixed:
    ld e,(hl)
    call transaction
    inc hl
    djnz .fixed
    ld a,5
    jr .advance
.random:
    ; 256 bursts of 16 randomized writes per PSG. A 16-bit Galois LFSR
    ; continues across passes, independently of register sequencing.
    ld b,16
    ld hl,(seed)
.loop:
    srl h
    rr l
    sbc a,a
    and #b4
    xor h
    ld h,a
    and 3
    add a,a
    cp 6
    jr nz,.reg
    ld a,11
    bit 2,h
    jr z,.reg
    inc a
.reg:
    ld d,a
    ld e,l
    call transaction
    djnz .loop
    ld (seed),hl
    xor a
.advance:
    ld hl,burst
    inc (hl)
    cp (hl)
    jr z,.next
    ld a,(hl)
    and 15
    ret nz
    jp core.refresh
.next:
    ld (hl),0
    ld a,(ay.active)
    cp 3
    jp nz,check.done
    ld a,(ay.chip)
    or a
    jp nz,check.done
    inc a
    call ay.select
    jp core.refresh

transaction:
    ld a,e
    call ay.raw
    call read
    ld c,a
    call read
    xor c
    or (ix+3)
    ld (ix+3),a
    ret
read:
    call ay.get
    push af
    call check.observe
    pop af
    push af
    or (ix)
    ld (ix),a
    pop af
    push af
    cpl
    or (ix+1)
    ld (ix+1),a
    pop af
    push af
    xor e
    or (ix+2)
    ld (ix+2),a
    pop af
    ret
draw:
    ld a,(report.painted)
    or a
    jp nz,.data
    inc a
    ld (report.painted),a
    INK theme.current.title
    TEXT 4,2,"Bus    76543210  Retry XOR"
    INK theme.current.text
    TEXT 5,2,"PSG 1"
    TEXT 6,2,"PSG 2"
    TEXT 8,2,"0/1 Fixed   ! Mismatch"
    TEXT 9,2,"+ OK   - Not tested"
    TEXT 11,2,"PSG       Batch"
.data:
    ld ix,lines
    ATXY 5,9
    call display
    ld ix,lines+4
    ATXY 6,9
    call display
    INK theme.current.value
    ATXY 11,6
    ld a,(ay.chip)
    inc a
    call ui.nibble
    ld a,(burst)
    ld e,a : ld d,0
    ld a,(core.finished)
    or a
    jr z,.batch
    ld a,(core.kind)
    cp 10
    ld de,5
    jr z,.batch
    ld de,256
.batch:
    ATXY 11,18
    call ui.number
    call report.counters
    ld a,(ay.detected)
    or a
    jr nz,.result
    ld a,(lines+2)
    cp 255
    jr nz,.result
    INK theme.current.warning
    TEXT 20,2,"Check PSG / bus readback"
.result:
    ld a,(check.badchip)
    or a
    jp nz,report.failure
    ld a,(core.finished)
    or a
    ret z
    ld a,(core.repeat)
    or a
    ret nz
    jp report.passed
display:
    ld b,#80
.bit:
    INK theme.current.text
    ld a,(ix)
    or (ix+1)
    ld c,'-'
    jr z,.print
    INK theme.current.success
    ld a,(ix+2)
    and b
    ld c,'+'
    jr z,.print
    INK theme.current.error
    ld a,(ix)
    and b
    ld c,'0'
    jr z,.print
    ld a,(ix+1)
    and b
    ld c,'1'
    jr z,.print
    ld c,'!'
.print:
    ld a,c
    call ui.char
    srl b
    jr nz,.bit
    INK theme.current.value
    ld l,19
    ld a,(ix+3)
    jp ui.hex
    endmodule

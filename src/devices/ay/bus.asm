; Exercise all eight data lines on five full-width registers. Read each
; write twice without another data write. Disagreement is evidence of an
; unstable transaction, not proof of which end of the bus is at fault.
    module bus
title: db "Data bus test",0
regs: db 0,2,4,11,12
reg_count equ $-regs
burst: db 0
seed: dw 1
; Per selector: observed highs, observed lows, mismatches, unequal pairs.
lines: block 8,0
; Published failures persist until a complete clean pass. Each PSG
; contributes one byte to both the live and completed masks.
current: dw 0
last: dw 0
init:
    call check.clear
    ld a,(core.again)
    or a
    jr nz,.start
    ld hl,lines
    ld de,lines+1
    ld (hl),0
    ld bc,last+2-lines-1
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
    ld hl,0
    ld (current),hl
    xor a
    ld (burst),a
    ld a,check.bus_fixed
    ld (check.phase),a
    jp ay.first
step:
    ld ix,lines
    ld a,(ay.chip)
    or a
    jr z,.first
    ld ix,lines+4
.first:
    ld a,(check.phase)
    cp check.bus_random
    jr z,.random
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
    ld a,reg_count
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
    ; Five short fixed batches, then update the longer run every 16.
    or a
    jp nz,core.refresh
    ld a,(hl)
    and 15
    ret nz
    jp core.refresh
.next:
    ld (hl),0
    ld a,(ay.active)
    cp 3
    jr nz,.end_phase
    ld a,(ay.chip)
    or a
    jr nz,.end_phase
    inc a
    call ay.select
    jp core.refresh
.end_phase:
    ; Check every selected PSG with fixed patterns before the long phase.
    ld hl,check.phase
    ld a,(hl)
    cp check.bus_random
    jr nz,.random_phase
    ld hl,(current)
    ld (last),hl
    jp check.done
.random_phase:
    inc (hl)
    call ay.first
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
    jr z,.ok
    push hl
    ld hl,current
    push af
    ld a,(ay.chip)
    or a
    jr z,.mark
    inc hl
.mark:
    pop af
    or (hl)
    cp (hl)
    jr z,.recorded
    ld (hl),a
    call core.refresh
    ld a,(hl)
.recorded:
    pop hl
    or (ix+2)
    ld (ix+2),a
.ok:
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
    TEXT 8,2,"0/1 Stuck   ! Mismatch"
    TEXT 9,2,"+ OK   - Not tested"
    TEXT 11,2,"PSG"
    call report.counters
.data:
    ld ix,lines
    ld a,(current)
    ld hl,last
    or (hl)
    ld e,a
    ATXY 5,9
    call display
    ld ix,lines+4
    ld a,(current+1)
    ld hl,last+1
    or (hl)
    ld e,a
    ATXY 6,9
    call display
    INK theme.current.value
    ld a,(core.finished)
    or a
    jr nz,.finished             ; silence has already reselected PSG 1
    ATXY 11,6
    ld a,(ay.chip)
    inc a
    call ui.nibble
    ld l,9
    ld a,(check.phase)
    ld de,report.stages
    call ui.choice
    ld a,(burst)
    ld e,a : ld d,0
    jr .batch
.finished:
    ld de,256
.batch:
    ATXY 11,17
    call ui.decimal
    ld a,(check.phase)
    cp check.bus_random
    ld de,fixed_total
    jr nz,.total
    ld de,random_total
.total:
    call ui.print
    ld a,(ay.detected)
    or a
    jr nz,.result
    ld a,(lines+2)
    cp 255
    jr nz,.result
    INK theme.current.warning
    TEXT 20,2,"Check PSG / bus readback"
.result:
    jp report.progress
fixed_total: db " / ",'0'+reg_count,"  ",0
random_total: db " / 256",0

display:
    ld b,#80
.bit:
    ld a,(ix)
    or (ix+1)
    ld c,'-'
    ld a,(theme.current.text)
    jr z,.print
    ld a,(ix+2)
    and b
    ld c,'+'
    ld a,(theme.current.success)
    jr z,.print
    ld a,(ix)
    and b
    ld c,'0'
    jr z,.fail
    ld a,(ix+1)
    and b
    ld c,'1'
    jr z,.fail
    ld c,'!'
.fail:
    ld a,e
    and b
    ld a,(theme.current.warning)
    jr z,.print
    ld a,(theme.current.error)
.print:
    ld (ui.ink),a
    ld a,c
    call ui.char
    srl b
    jr nz,.bit
    INK theme.current.value
    ld l,19
    ld a,(ix+3)
    jp ui.hex
    endmodule

    module gs_ram
    include "ram_agent.asm"
title: db "RAM test",0
; GS ROM keeps a list of usable 32 KiB selectors at #4000, followed
; by page 1. Its upper half aliases fixed RAM and must never be filled
; while the program runs there. Keep the map on the Spectrum throughout.
pages: block 127,0
stats:
passes: dw 0
index: db 0
phase: db 0                    ; two phases per pattern, write then read
area: db 0                     ; high byte of current 16 KiB block
failure: db 0
address: db 0,0
expected: db 0
actual: db 0
stats_end:

init:
    xor a
    ld (link.state),a
    ld (link.fault),a
    ld hl,stats
    ld de,stats+1
    ld bc,stats_end-stats-1
    ld (hl),a
    ldir
    call ui.clear
    TEXT 2,2,"GS RAM test"
    ret
step:
    ld a,(link.state)
    or a
    jp nz,block_test
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    ret nz
    call core.suppress
    call ui.clear
    TEXT 2,2,"GS RAM test"
    call ui.back
    call link.prepare
    jp c,link.fail
    cp 127
    jr nc,.bad_map
    ld de,pages
    call read_map
    jp c,link.timeout
    ld hl,pages
    ld a,(link.page_count)
    ld b,a
    ld c,1
.validate:
    ld a,(hl)
    cp 128
    jr nc,.bad_map
    cp c
    jr c,.bad_map
    jr z,.bad_map
    ld c,a
    inc hl
    djnz .validate
    ld a,(hl)
    cp 1
    jr z,.valid
.bad_map:
    ld a,2
    jp failed
.valid:
    ld hl,image
    ld a,length
    call link.upload
    jp c,link.fail
    INK theme.current.text
    TEXT 4,2,"RAM size KiB"
    TEXT 5,2,"Passes"
    TEXT 7,2,"Pattern"
    TEXT 8,2,"Operation"
    TEXT 9,2,"Page HEX"
    TEXT 10,2,"Block HEX"
    ld a,(link.page_count)
    inc a
    ld l,a : ld h,0
    dup 5
    add hl,hl
    edup
    ex de,hl
    ATXY 4,19
    INK theme.current.value
    call ui.number
    ld a,#80
    ld (area),a
    jp core.refresh

read_map:
    ld a,(link.page_count)
    inc a
    ld b,a
    ld hl,#4000
    jp gsio.read

selector:
    ld a,(area)
    cp #40
    ld a,1
    ret z
    ld a,(index)
    ld e,a : ld d,0
    ld hl,pages
    add hl,de
    ld a,(hl)
    ret

; A full block takes longer than the ordinary latch timeout. The
; agent publishes its result before clearing the command flag.
exchange:
    out (#b3),a
    ld a,b
    call gsio.slow
    ret c
    jp gsio.get
failed:
    ld (failure),a
    jp core.unavailable

block_test:
    ld a,(area)
    ld hl,phase
    or (hl)
    ld b,a
    call selector
    call exchange
    jp c,link.timeout
    cp #a5
    jr z,.advance
    cp #ed
    jr nz,.check_error
    ld a,5
    jr failed
.check_error:
    cp #ee
    ld a,4
    jr nz,failed
    ld hl,address
    ld b,4
.detail:
    ld a,#20
    call gsio.query
    jp c,link.timeout
    ld (hl),a
    inc hl
    djnz .detail
    ld a,1
    jr failed

.advance:
    ld a,(area)
    cp #40
    jr z,.next_phase
    ld a,(index)
    ld hl,link.page_count
    cp (hl)
    jr z,.next_phase          ; page 1 only has #8000-#BFFF here
    ld a,(area)
    xor #40
    ld (area),a
    cp #c0
    jp z,core.refresh
    ld hl,index
    inc (hl)
    jp core.refresh
.next_phase:
    xor a
    ld (index),a
    ld hl,phase
    inc (hl)
    ld a,(hl)
    cp pattern_count*2
    jp c,core.refresh
    ld (hl),0
    ld a,(area)
    cp #40
    jr z,.complete
    ld b,#10 : ld c,#40
    jr .move
.complete:
    ld hl,(passes)
    inc hl
    ld a,h
    or l
    jr z,.saturated
    ld (passes),hl
.saturated:
    ld a,(core.repeat)
    or a
    jr z,.stop
    ld b,#11 : ld c,#80
.move:
    ; B = relocation command, C = first block at the new location.
    ld a,1
    call exchange
    jp c,link.timeout
    cp #a5
    ld a,3
    jp nz,failed
    ld a,c
    ld (area),a
    jp core.refresh
.stop:
    call core.stop
    ld b,a
    ld a,(link.fault)
    or a
    jp nz,core.failed
    ; A cold boot can remove a faulty bank or change the list even
    ; when every byte compared equal. Recheck the new ROM map.
    ld a,(link.page_count)
    cp b
    jr nz,.changed
    ld de,link.verify_buffer
    call read_map
    jp c,link.timeout
    ld a,(link.page_count)
    inc a
    ld b,a
    ld hl,pages
    ld de,link.verify_buffer
.compare:
    ld a,(de)
    cp (hl)
    jr nz,.changed
    inc hl : inc de
    djnz .compare
    jp core.completed
.changed:
    ld a,6
    ld (failure),a
    jp core.failed

stop:
    ld a,(link.state)
    cp 2
    jp nz,link.stop
    INK theme.current.warning
    TEXT 19,2,"Restarting GS..."
    call link.stop
    push af
    INK theme.current.text
    TEXT 19,2,"                "
    pop af
    ret

draw:
    ld a,(core.finished)
    or a
    jr nz,.result
    ld a,(link.state)
    or a
    jp z,link.draw.prompt
    INK theme.current.value
    ld de,(passes)
    ATXY 5,19
    call ui.number
    ld a,(phase)
    srl a
    ld de,patterns
    ATXY 7,19
    call ui.choice
    ld a,(phase)
    and 1
    ld de,operations
    ATXY 8,19
    call ui.choice
    ld a,(area)
    ATXY 10,19
    call ui.hex
    TEXT 10,21,"00"
    ld a,(area)
    cp #40
    jr z,.fixed
    call selector
    ATXY 9,19
    call ui.hex
    TEXT 9,21,"   "
    ret
.fixed:
    TEXT 9,19,"FIXED"
    ret
.result:
    cp core.blocked
    jr z,.error
    INK theme.current.value
    ld de,(passes)
    ATXY 5,19
    call ui.number
    INK theme.current.success
    TEXT 13,2,"RAM OK"
    ret
.error:
    INK theme.current.error
    ld a,(failure)
    or a
    jp z,link.warning
    ld de,errors
    ATXY 13,2
    call ui.choice
    ld a,(failure)
    cp 1
    jp nz,link.warning
    TEXT 14,2,"Address HEX"
    TEXT 15,2,"Exp/got HEX"
    TEXT 16,2,"Bad bits HEX"
    INK theme.current.value
    ATXY 14,19
    ld a,(address)
    call ui.hex
    ld a,(address+1)
    call ui.hex
    ATXY 15,19
    ld a,(expected)
    call ui.hex
    inc l
    ld a,(actual)
    call ui.hex
    ld hl,expected
    ld a,(actual)
    xor (hl)
    ATXY 16,19
    call ui.hex
    jp link.warning

patterns: dw zeros,ones,even,odd,bank,high_byte,low_byte
pattern_count equ ($-patterns)/2
zeros: db "00  ",0
ones: db "FF  ",0
even: db "55  ",0
odd: db "AA  ",0
bank: db "PAGE",0
high_byte: db "HIGH",0
low_byte: db "LOW ",0
operations: dw writing,reading
writing: db "WRITE",0
reading: db "READ ",0
errors: dw 0,mismatch,bad_map,bad_copy,invalid,mirror,changed
mismatch: db "RAM ERROR",0
bad_map: db "Invalid GS page map",0
bad_copy: db "GS code copy failed",0
invalid: db "Invalid GS response",0
mirror: db "Page mirrors fixed RAM",0
changed: db "GS page map changed",0
    endmodule

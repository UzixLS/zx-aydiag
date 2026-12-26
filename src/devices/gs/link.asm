    module link
    include "agent.asm"
verify_buffer equ pt3.second
state: db 0                   ; 0 prompt, 1 uploading, 2 agent active
fault: db 0
stats:
passes: dw 0
transactions: dw 0,0
command_errors: dw 0,0
data_errors: dw 0,0
timeouts: dw 0
cmd_mask: db 0
data_mask: db 0
expected: db 0
received: db 0
rate: dw 0
window: dw 0
start_time: db 0
stats_end:
index: dw 0
seed: dw #ac73
per_pass equ 20+256+4096

init:
    call ui.clear
    TEXT 2,2,"GS Data bus test"
    xor a
    ld (state),a
    ld (fault),a
    ld hl,stats
    ld de,stats+1
    ld bc,stats_end-stats-1
    ld (hl),0
    ldir
    ret
step:
    ld a,(state)
    or a
    jp nz,burst
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    ret nz
    call core.suppress
    call ui.clear
    TEXT 2,2,"GS Data bus test"
    call ui.back
    ld hl,agent_image
    ld a,agent_size
    call launch
    jp c,fail
    ld hl,0
    ld (index),hl
    ld a,(frames)
    ld (start_time),a
    jp core.refresh

; Load and verify a card program at #5000. HL = image, A = size.
; Return carry with A = fault code. Caller owns shutdown via link.stop.
image: dw 0
length: db 0
page_count: db 0
launch:
    push af
    push hl
    call prepare
    pop hl
    pop bc
    ret c
    ld a,b
    jr upload

; The RAM test also needs the ROM page table before taking over the Z80.
prepare:
    xor a
    ld (fault),a
    call gsio.probe
    jp c,upload.timeout
    ld a,1
    ld (state),a
    call gsio.restart
    jp c,upload.timeout
    ld (page_count),a
    ret
upload:
    ld (image),hl
    ld (length),a
    out (#b3),a
    ld a,#14
    call gsio.command
    jp c,.timeout
    xor a
    call gsio.put
    jp c,.timeout
    ld a,low agent
    call gsio.put
    jp c,.timeout
    ld a,high agent
    call gsio.put
    jp c,.timeout
    ld hl,(image)
    ld a,(length)
    ld b,a
.send:
    ld a,(hl)
    call gsio.put
    jp c,.timeout
    inc hl
    djnz .send
    ld hl,agent
    ld de,verify_buffer
    ld a,(length)
    ld b,a
    call gsio.read
    jp c,.timeout
    ld hl,(image)
    ld de,verify_buffer
    ld a,(length)
    ld b,a
.verify:
    ld a,(de)
    cp (hl)
    jr nz,.mismatch
    inc hl : inc de
    djnz .verify
    ld a,low agent
    out (#b3),a
    ld a,#13
    call gsio.command
    jp c,.timeout
    ld a,high agent
    call gsio.put
    jp c,.timeout
    ld a,2
    ld (state),a
    ld a,#5a
    call gsio.query
    jp c,.timeout
    cp #a5
    ret z
    ld a,3
    scf
    ret
.mismatch:
    ld (received),a
    ld a,(hl)
    ld (expected),a
    ld a,2
    scf
    ret
.timeout:
    ld a,1
    scf
    ret
timeout:
    ld a,1
fail:
    ld (fault),a
    dec a
    jr nz,.done
    ld hl,timeouts
    inc (hl)
.done:
    jp core.unavailable

; On a successful restart, return the ROM's new page count in A.
stop:
    ld a,(state)
    or a
    ret z
    ld b,a
    xor a
    ld (state),a
    ld (general.reset_needed),a
    ld a,b
    cp 2
    jr nz,.rom
    ; Drain a response left by a timeout and abort the idle agent.
    in a,(#b3)
    ld a,#f3
    call gsio.command
    halt
    ld a,(page_count)
    call gsio.cold_ready
    jr .check
.rom:
    call gsio.restart
.check:
    ret nc
    ld a,1
    ld (general.reset_needed),a
    ld a,4
    ld (fault),a
    ret

; 32-bit counters saturate on very long soak tests.
increment:
    push bc
    ld b,4
.loop:
    inc (hl)
    jr nz,.done
    inc hl
    djnz .loop
    ld b,4
.full:
    dec hl
    dec (hl)
    djnz .full
.done:
    pop bc
    ret

burst:
    ld b,32
.loop:
    ld hl,(index)
    ld de,20
    or a
    sbc hl,de
    jr nc,.full
    ld de,check.patterns+20
    add hl,de
    ld a,(hl)
    jr .pattern
.full:
    ld a,h
    or a
    jr nz,.random
    ld a,l
.pattern:
    ld d,a
    cpl
    ld e,a
    jr .send
.random:
    ld de,(seed)
    srl d : rr e
    sbc a,a
    and #b4
    xor d
    ld d,a
    ld (seed),de
.send:
    ld a,e
    out (#b3),a
    ld a,d
    call gsio.query
    jp c,timeout
    cp d
    jr z,.second
    ld (received),a
    xor d
    ld hl,cmd_mask
    or (hl)
    ld (hl),a
    ld a,d
    ld (expected),a
    ld hl,command_errors
    call increment
.second:
    call gsio.get
    jp c,timeout
    cp e
    jr z,.count
    ld (received),a
    xor e
    ld hl,data_mask
    or (hl)
    ld (hl),a
    ld a,e
    ld (expected),a
    ld hl,data_errors
    call increment
.count:
    ld hl,transactions
    call increment
    ld hl,(window)
    inc hl
    ld (window),hl
    ld hl,(index)
    inc hl
    ld (index),hl
    ld de,per_pass
    or a
    sbc hl,de
    jr z,.complete
    dec b
    jp nz,.loop
    ld a,(frames)
    ld hl,start_time
    sub (hl)
    cp 25
    ret c
    ld c,a : ld b,0
    push bc
    ld a,(frames)
    ld (hl),a
    ld de,(window)
    ld hl,0
    ld (window),hl
    ld a,50
    call sweep.multiply
    pop de
    call math.divide
    ld (rate),hl
    jp core.refresh
.complete:
    ld hl,(passes)
    inc hl
    ld a,h
    or l
    jr z,.saturated
    ld (passes),hl
.saturated:
    ld hl,0
    ld (index),hl
    ld a,(core.repeat)
    or a
    jp nz,core.refresh
    call core.stop
    ld a,(fault)
    or a
    jp nz,core.failed
    jp core.completed

draw:
    ld a,(state)
    or a
    jp nz,.stats
    ld a,(core.finished)
    or a
    jp nz,.stats
.prompt:
    INK theme.current.warning
    TEXT 6,2,"This test restarts GS."
    TEXT 8,2,"GS RAM will be erased."
    TEXT 10,2,"Loads code into GS Z80."
    INK theme.current.cursor
    TEXT 22,1,"ENTER Start        SPACE Back"
    ret
.stats:
    INK theme.current.text
    TEXT 4,2,"Passes"
    TEXT 5,2,"Transfers HEX"
    TEXT 7,2,"Cmd errors HEX"
    TEXT 8,2,"Data errors HEX"
    TEXT 9,2,"Timeouts"
    TEXT 11,2,"Mask cmd/data"
    TEXT 12,2,"Last exp/got"
    TEXT 14,2,"Transfers/s"
    TEXT 16,2,"Phase"
    INK theme.current.value
    ld de,(passes)
    ATXY 4,19
    call ui.number
    ld de,transactions+3
    ATXY 5,19
    call long_hex
    ATXY 7,19
    ld de,command_errors+3
    call long_hex
    ATXY 8,19
    ld de,data_errors+3
    call long_hex
    ATXY 9,19
    ld de,(timeouts)
    call ui.number
    ATXY 11,19
    ld a,(cmd_mask)
    call ui.hex
    inc l
    ld a,(data_mask)
    call ui.hex
    ATXY 12,19
    ld a,(expected)
    call ui.hex
    inc l
    ld a,(received)
    call ui.hex
    ATXY 14,19
    ld de,(rate)
    call ui.number
    ld hl,(index)
    ld de,276
    or a
    sbc hl,de
    ld de,fixed
    jr c,.status
    ld de,random
.status:
    ld a,(core.finished)
    or a
    jr z,.phase
    ld de,done
.phase:
    ATXY 16,19
    call ui.print
warning:
    ld a,(fault)
    or a
    ret z
    INK theme.current.error
    ld de,errors
    ATXY 19,2
    jp ui.choice
long_hex:
    ld b,4
.loop:
    ld a,(de)
    call ui.hex
    dec de
    djnz .loop
    ret
fixed: db "FIXED ",0
random: db "RANDOM",0
done: db "STOP  ",0
errors: dw 0,lost,verify,bad_agent,reset
lost: db "GS timeout / no response",0
verify: db "GS upload verify failed",0
bad_agent: db "Invalid GS signature",0
reset: db "RESET GS REQUIRED",0
    endmodule

; General Sound protocol. All waits are bounded. The existing GS Covox
; driver deliberately has different fallback behavior on a bare B3 DAC.
    module gsio
command:
    out (#bb),a
ack:
    push bc
    ld bc,(budget)
.loop:
    in a,(#bb)
    rra
    jr nc,ok
    dec bc
    ld a,b
    or c
    jr nz,.loop
timeout:
    pop bc
    scf
    ret
ok:
    pop bc
    or a
    ret
; Firmware answers may contain more than one byte. Check Data rather
; than assuming that a zero Command flag proves a device is present.
query:
    call command
    ret c
get:
    push bc
    ld bc,(budget)
.loop:
    in a,(#bb)
    rlca
    jr c,.read
    dec bc
    ld a,b
    or c
    jr nz,.loop
    jr timeout
.read:
    in a,(#b3)
    jr ok
put:
    out (#b3),a
    push bc
    ld bc,(budget)
.loop:
    in a,(#bb)
    rlca
    jr nc,ok
    dec bc
    ld a,b
    or c
    jr nz,.loop
    jr timeout
; Processing a MOD, rebooting and detecting RAM take longer than a latch
; handshake. Sleep between polls so the timeout is independent of CPU speed.
slow:
    out (#bb),a
.wait:
    push bc
    ld b,150
.loop:
    in a,(#bb)
    rra
    jr nc,ok
    halt
    djnz .loop
    jr timeout
restart:
    ld a,#f3
    call command
    ret c
    halt
ready:
    xor a
    call slow
    ret c
    jp pages
; JP 0 in a native program starts a cold boot. Classic GS ROMs test
; up to 62 pages (~10 s at 12 MHz). Allow 3 s per 16 pages and keep
; the same command pending throughout the test. A = ROM page count.
cold_ready:
    cp 64
    jr c,.count
    ld a,64
.count:
    dec a
    and #30
    rrca : rrca : rrca : rrca
    inc a
    ld b,a
    xor a
    out (#bb),a
.poll:
    call slow.wait
    jp nc,pages
    djnz .poll
    ret
; ROM commands can be delayed by a MOD row. Allow about 55 ms on
; every CPU profile, without penalizing an immediate acknowledgement.
budgets: db 16,16,16,32,64,128
budget: dw 4096
probe:
    ld a,(cpu_index)
    ld e,a : ld d,0
    ld hl,budgets
    add hl,de
    ld a,(hl)
    ld (budget+1),a
    xor a
    call command
    ret c
pages:
    ld a,#23
    call query
    ret c
    or a
    jr z,.bad
    cp #ff
    jr z,.bad
    push af
    in a,(#bb)
    and #81
    jr z,.clear
    pop af
    jr .bad
.clear:
    pop af
    or a
    ret
.bad:
    scf
    ret

; Read HL..HL+B into DE using firmware DE and auto increment commands.
read:
    ld a,l
    out (#b3),a
    ld a,#18
    call command
    ret c
    ld a,h
    call put
    ret c
.loop:
    ld a,#1a
    call query
    ret c
    ld (de),a
    inc de
    ld a,#1b
    call command
    ret c
    djnz .loop
    ret

; Read a little-endian 24-bit RAM count. Store whole KiB at HL.
ram:
    call query
    ret c
    call get
    ret c
    ld e,a
    call get
    ret c
    ld d,a
    srl d : rr e
    srl d : rr e
    ld (hl),e : inc hl : ld (hl),d
    or a
    ret
    endmodule

; Bank 1 stays selected from device entry to menu exit. Disk I/O and
; cache refills must execute in fixed RAM while the caller is paged out.
    module midi_io
name: db "MIDI OUT",0
track: db 0
ext: db "mid"
enter:
    ld a,3
    jp playlist.page_in
load:
    call playlist.home
    ld hl,track
    ld de,ext
    ld bc,playlist.matches
    call playlist.filtered
    jp enter

; A = high byte of a checked file offset. The cache belongs exclusively
; to this test. PT3 builds a new second context on its next invocation.
cache equ pt3.second
    assert cache+256 <= main
refill:
    ld h,a
    ld l,0
    ld a,(disk_mode)
    or a
    jr z,.embedded
    ld a,#10
    bit 6,h
    jr z,.map
    ld a,#14
    jr .map
.embedded:
    ld a,#13
    bit 6,h
    jr z,.map
    ; File page #40 starts at midi_tail, following the standalone MOD.
    ld a,high (midi_tail-#c000)
    add a,h
    ld h,a
    ld a,#14
.map:
    set 6,h
    set 7,h
    ld (#5b5c),a
    ld bc,#7ffd
    out (c),a
    ld de,cache
    ld bc,256
    ldir
    jp enter

; Software transmitter adapted from ZX MIDI Player's uart_putc.
; R14 stays selected. RR E shifts the stop bit in before the first
; data bit. OUT (C),A is 12 T. Both paths cost 84 + 14*n + pad T.
; The 2-byte pad instructions can each be changed from LD A,0 to NOPs.
uart:
    di
    ld e,a
    ld bc,#bffd
    ld d,10
    scf
    jr zero
.bit:
    rr e
    jp nc,zero
one:
    ld a,#fe
    out (c),a
    jr pad
zero:
    ld a,#fa
    out (c),a
    jr pad
pad:
    ld a,0
    ld a,0
delay:
    ld a,2
.wait:
    dec a
    jp nz,.wait
    dec d
    jp nz,uart.bit
    ei
    ret
    assert uart >= #8000 && $ <= #be00
    endmodule

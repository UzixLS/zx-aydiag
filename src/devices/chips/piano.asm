    module chip_keys
counts: db 6,3,13
init:
    ld hl,chip.settings
    ld de,chip.backup
    ld bc,chip.settings_end-chip.settings
    ldir
    ld hl,chip.defaults
    ld de,chip.settings
    ld bc,chip.settings_end-chip.settings
    ldir
    ld a,1
    ld (chip.listening),a
    call chip.open
    ld a,(banked.device)
    ld hl,counts
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ld hl,change
    ld bc,24*256+72
    jp piano.init
stop equ chip.listen_stop

; Program a single channel without chip.open, which resets all voices.
change:
    ld (chip.freq),hl
    ld (chip.channel),a
    ld a,(banked.device)
    or a
    jr z,.fm
    dec a
    jr z,.sid
    ld a,h
    or l
    jp nz,opl.tone
    ld a,(chip.channel)
    ld e,0
    cp 9
    jr c,.low
    sub 9
    inc e
.low:
    add a,#b0
    ld d,a
    xor a
    call opl.put
    jp opl.border
.sid:
    ld a,h
    or l
    jp nz,sid.tone
    ld a,(chip.channel)
    ld c,a
    add a,a : add a,a : add a,a
    sub c
    add a,4
    ld d,a
    ld a,#10
    jp sid.put
.fm:
    ld e,0
    ld a,(chip.channel)
    cp 3
    jr c,.bank
    inc e
    sub 3
    ld (chip.channel),a
.bank:
    ld a,e
    ld (chip.bank),a
    ld a,h
    or l
    jp nz,fm.tone
    ld d,#28
    ld a,(chip.channel)
    jp fm.put
    endmodule

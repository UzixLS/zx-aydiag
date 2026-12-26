    module stream
songs:
    dw vgy_song-#c000,sir_song-#c000,vg3_song-#c000,music_end-#c000
title: block 16,0
cursor: dw 0
limit: dw 0
cached: db 0
bank: db 0
duration: db 0
delay: db 0
started: db 0
init_count: dw 0
seconds: dw 0
fraction: db 0
lamps: block 18,0
drums: block 3,0
rhythm: db 0
columns: db 3,3,9
init:
    call chip.stop
    xor a
    ld (started),a
    ld (init_count),a
    ld (init_count+1),a
    ld (bank),a
    ld (delay),a
    ld (seconds),a
    ld (seconds+1),a
    ld (fraction),a
    dec a
    ld (cached),a
    ld a,(disk_mode)
    or a
    jr z,.embedded
    ld a,(banked.device)
    call banked.load
    ld a,(playlist.valid)
    or a
    jp z,invalid
    ld de,(playlist.size)
    ld hl,0
    jr .setup
.embedded:
    ld hl,songs
    ld a,(banked.device)
    add a,a
    ld e,a : ld d,0
    add hl,de
    ld c,(hl) : inc hl : ld b,(hl) : inc hl
    ld e,(hl) : inc hl : ld d,(hl)
    ld h,b : ld l,c
.setup:
    ld (limit),de
    ld (cursor),hl
    ld b,3
    ld hl,magic
.check:
    call get
    jp c,invalid
    cp (hl)
    jp nz,invalid
    inc hl
    djnz .check
    call get
    jp c,invalid
    ld hl,banked.device
    cp (hl)
    jp nz,invalid
    ld hl,title
    ld b,16
.text:
    call get
    jp c,invalid
    ld (hl),a
    inc hl
    djnz .text
    ld a,1
    ld (playlist.valid),a
    ld hl,lamps
    ld de,lamps+1
    ld bc,rhythm-lamps
    ld (hl),0
    ldir
    call chip.open
    jp core.refresh
magic: db "AD1"
; Fetch one checked byte through the resident cache. Preserve all pairs.
get:
    push hl
    ld hl,(cursor)
    ld a,(limit+1)
    cp h
    jr c,.bad
    jr nz,.read
    ld a,(limit)
    cp l
    jr c,.bad
    jr z,.bad
.read:
    ld a,(cached)
    cp h
    jr z,.hit
    ld a,h
    ld (cached),a
    push hl
    push bc
    push de
    call banked.refill
    pop de
    pop bc
    pop hl
.hit:
    ld a,l
    inc hl
    ld (cursor),hl
    ld l,a
    ld h,high banked.cache
    ld a,(hl)
    pop hl
    or a
    ret
.bad:
    pop hl
    scf
    ret

step:
    call playlist.key
    jp nz,init
    ld a,(started)
    or a
    jr z,record
    ld hl,fraction
    inc (hl)
    ld a,(hl)
    cp 50
    jr c,.wait
    ld (hl),0
    ld hl,(seconds)
    inc hl
    ld (seconds),hl
    call time
.wait:
    ld hl,delay
    dec (hl)
    jp nz,meters
record:
    call get
    jp c,invalid
    ld (duration),a
    call get
    jp c,invalid
    ld b,a
    ld a,(duration)
    or a
    jr nz,.timed
    ld a,b
    or a
    jr z,end
    ld a,(started)
    or a
    jr nz,invalid
    ld hl,(init_count)
    ld c,b : ld b,0
    add hl,bc
    ld (init_count),hl
    ld b,c
    ld de,513
    or a
    sbc hl,de
    jr nc,invalid
    jr .events
.timed:
    ld (started),a
    ld (delay),a
    ld a,b
    cp 37
    jr nc,invalid
    or a
    jr z,.frame
.events:
    call get
    jr c,invalid
    ld d,a
    call get
    jr c,invalid
    ld c,a
    ld a,d
    cp #ff
    jr nz,.write
    ld a,(banked.device)
    cp 1
    jr z,invalid
    ld a,c
    cp 2
    jr nc,invalid
    ld (bank),a
    jr .next
.write:
    ld a,(bank)
    ld e,a
    call regview.function
    jr z,invalid
    ld a,c
    call chip.put
    call activity
.next:
    djnz .events
    ld a,(duration)
    or a
    jp z,record
.frame:
    ld a,(banked.device)
    cp 2
    call z,opl_frame
    jp meters
end:
    ld a,(started)
    or a
    jr z,invalid
    ld hl,(cursor)
    ld de,(limit)
    or a
    sbc hl,de
    jp z,core.finish
invalid:
    call core.stop
    call ui.clear
    TEXT 2,2,"Music test"
    xor a
    ld (playlist.valid),a
    jp core.failed

activity:
    ld a,(banked.device)
    or a
    jr z,.ym
    dec a
    jr z,.sid
    ld a,d
    cp #bd
    jr nz,.melody
    ld a,c
    ld (rhythm),a
    ret
.melody:
    sub #b0
    cp 9
    ret nc
    bit 0,e
    jr z,.opl
    add a,9
.opl:
    ld e,a
    ld a,c
    and #20
    jr .save
.ym:
    ld a,d
    cp #28
    ret nz
    ld a,c
    and 3
    cp 3
    ret z
    bit 0,e
    jr z,.fm
    add a,3
.fm:
    ld e,a
    ld a,c
    and #f0
    jr .save
.sid:
    ld e,0
    ld a,d
    cp 4
    jr z,.gate
    inc e
    cp 11
    jr z,.gate
    inc e
    cp 18
    ret nz
.gate:
    ld a,c
    and 1
.save:
    ld d,0
    ld hl,lamps
    add hl,de
    or a
    jr z,.value
    ld a,(hl)
    or a
    ret nz
    ld a,6
.value:
    ld (hl),a
    ret
; In rhythm mode #BD drives channels 7..9 in bank one. Keep the
; melodic gates intact so disabling rhythm restores their indicators.
opl_frame:
    call opl.border
    ld a,(rhythm)
    bit 5,a
    jr nz,.enabled
    xor a
.enabled:
    ld c,a
    ld e,18
    and #10                    ; bass drum
    call activity.save
    inc e
    ld a,c
    and #09                    ; snare and hi-hat
    call activity.save
    inc e
    ld a,c
    and #06                    ; tom and cymbal
    jp activity.save
draw:
    call playlist.draw
    INK theme.current.title
    ld a,(playlist.valid)
    or a
    ret z
    TEXT 6,2,"Track                     "
    ld de,title
    ld b,16
    ld l,11
    call playlist.text
    TEXT 9,2,"Time s"
    TEXT 12,2,"Channel gates"
    ld a,(banked.device)
    ld de,layouts
    call ui.lookup
    ATXY 14,2
    call ui.print
    ATXY 16,2
    call ui.print
    INK theme.current.text
    TEXT 19,2,"Key on"
    INK theme.current.cursor
    TEXT 19,10,"Attack"
    INK theme.current.success
    TEXT 19,19,"Sustain"
    call time
    ld a,(core.finished)
    or a
    jp z,meters
.empty:
    ld hl,lamps
    ld de,lamps+1
    ld bc,rhythm-lamps
    ld (hl),0
    ldir
    jp meters
layouts: dw ym_label,sid_label,opl_label
ym_label: db "YM 1    1 2 3",0,"YM 2    1 2 3",0
sid_label: db "Voice   1 2 3",0,0
opl_label: db "Bank 1  1 2 3 4 5 6 7 8 9",0,"Bank 2  1 2 3 4 5 6 7 8 9",0
time:
    INK theme.current.value
    ATXY 9,11
    ld de,(seconds)
    jp ui.number
meters:
    ld hl,columns
    ld a,(banked.device)
    ld e,a : ld d,0
    add hl,de
    ld c,(hl)
    ld de,lamps
    ld hl,#5800+14*32+10
    call row
    ld a,(banked.device)
    dec a
    ret z
    ld hl,#5800+16*32+10
    call row
    ld a,(rhythm)
    bit 5,a
    ret z
    ld de,drums
    ld hl,#5800+14*32+22
    ld c,3
row:
    ld b,c
.loop:
    ld a,(de)
    or a
    ld a,(theme.current.text)
    jr z,.paint
    ld a,(de)
    dec a
    jr z,.held
    ld (de),a
    ld a,(theme.current.cursor)
    jr .paint
.held:
    ld a,(theme.current.success)
.paint:
    ld (hl),a
    inc hl : inc hl
    inc de
    djnz .loop
    ret
    endmodule

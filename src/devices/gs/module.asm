    include "driver.asm"
    module general
tests:
    test_t generator.song,song,play,display,stop
    test_t generator.sound,sound,next,show,stop,2
    test_t piano.title,gs_keys.init,gs_keys.step,gs_keys.draw,gs_keys.stop
    test_t generator.name,gs_gen.init,gs_gen.step,gs_gen.draw,gs_gen.stop
    test_t psg_menu.auto,configure,core.finish,report,core.noop
    test_t bus.title,link.init,link.step,link.draw,link.stop
    test_t gs_ram.title,gs_ram.init,gs_ram.step,gs_ram.draw,gs_ram.stop
    test_t psg_menu.config,configure,core.finish,report,core.noop,1
    dw 0
options:
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
ports:
    ld de,ports_text
    call ui.print
    push hl
    INK theme.current.warning
    TEXT 15,2,"Playback resets GS RAM"
    ld a,(reset_needed)
    or a
    jr z,.ok
    INK theme.current.error
    TEXT 17,2,"RESET GS REQUIRED"
.ok:
    pop hl
    ret
ports_text: db "#B3 #BB",0
reset_needed: db 0
error: db 0
pages: db 0
total: dw 0
free: dw 0
version: block 16,0
prefix: db "Version "
unknown: db "UNKNOWN         "
configure:
    xor a
    ld (error),a
    call gsio.probe
    jp c,failed
    ld (pages),a
    ld hl,total
    ld a,#20
    call gsio.ram
    jp c,failed
    ld hl,free
    ld a,#21
    call gsio.ram
    jp c,failed
    ld hl,(total)
    ld a,h
    or l
    jp z,failed
    ld de,(free)
    or a
    sbc hl,de
    jp c,failed
    xor a
    ld (reset_needed),a
    ld a,(core.kind)
    or a
    ret z
    ld hl,#0130
    ld de,version
    ld b,16
    call gsio.read
    jr c,.unknown
    ld hl,version
    ld de,prefix
    ld b,8
.check:
    ld a,(de)
    cp (hl)
    jr nz,.unknown
    inc hl : inc de
    djnz .check
    ld a,(hl)
    sub '0'
    cp 10
    ret c
.unknown:
    ld hl,unknown
    ld de,version
    ld bc,16
    ldir
    ret
report:
    ld a,(error)
    or a
    jp nz,warning
    INK theme.current.success
    TEXT 5,2,"Command + data          OK"
    INK theme.current.text
    TEXT 8,2,"RAM pages"
    TEXT 10,2,"Total KiB"
    TEXT 12,2,"Free KiB"
    INK theme.current.value
    ld a,(pages)
    ld e,a : ld d,0
    ATXY 8,18
    call ui.number
    ld de,(total)
    ATXY 10,18
    call ui.number
    ld de,(free)
    ATXY 12,18
    call ui.number
    ld a,(core.kind)
    or a
    ret z
    INK theme.current.text
    TEXT 15,2,"ROM"
    ld l,9
    ld de,version
    ld b,16
    jp playlist.text

; One native stream per session. A warm restart releases old samples
; and modules on firmware which cannot free individual allocations.
active: db 0                 ; 1 loading, 2 FX, 3 module
handle: db 0
channel: db 0
ticks: db 0
open:
    xor a
    ld (error),a
    call gsio.probe
    ret c
    ld a,1
    ld (active),a
    call gsio.restart
    ret c
    xor a
    ld (reset_needed),a
    ld a,(core.kind)
    cp 2
    ld a,#38
    jr z,.fx
    ld a,#30
.fx:
    call gsio.command
    ret c
    ; The handle is latched before ACK. Some ROMs clear Data while
    ; accepting the command, so no additional read-ready wait here.
    in a,(#b3)
    ld (handle),a
    ld a,#d1
    jp gsio.command
close:
    ld a,#d2
    call gsio.command
    ret c
    ; Wait for the ROM to finish parsing the module.
    xor a
    jp gsio.slow
stop:
    ld a,(active)
    or a
    ret z
    ld b,a
    xor a
    ld (active),a
    dec b
    jr z,.abort
    dec b
    ld a,#32
    jr nz,.send
    ld a,#ff
    out (#b3),a
    ld a,#3a
.send:
    call gsio.command
    ret nc
.abort:
    call gsio.restart
    ret nc
    ld a,1
    ld (reset_needed),a
    ld (error),a
    ret
finish:
    call core.stop
    ld a,(error)
    or a
    jp nz,core.failed
    jp core.completed
failed:
    ld a,1
    ld (error),a
    ld hl,0
    ld (core.on_done),hl
    jp core.unavailable
warning:
    INK theme.current.error
    TEXT 19,2,"GS no ACK / invalid response"
    ld a,(reset_needed)
    or a
    ret z
    TEXT 20,2,"RESET GS REQUIRED"
    ret
sound:
    call open
    jp c,failed
    ; 4096 unsigned samples of a soft triangle.
    ld bc,4096
.fill:
    ld a,c
    and 31
    bit 5,c
    jr z,.ramp
    xor 31
.ramp:
    add a,a
    add a,a
    add a,66
    call gsio.put
    jp c,failed
    dec bc
    ld a,b
    or c
    jr nz,.fill
    call close
    jp c,failed
    ld a,2
    ld (active),a
    xor a
    ld (channel),a
trigger:
    ld a,#ff
    out (#b3),a
    ld a,#3a
    call gsio.command
    jp c,failed
    ld a,(handle)
    out (#b3),a
    ld a,(channel)
    or #80
    call gsio.command
    jp c,failed
    ld a,35
    ld (ticks),a
    jp core.refresh
next:
    ld hl,ticks
    dec (hl)
    ret nz
    ld hl,channel
    inc (hl)
    ld a,(hl)
    cp 4
    jp z,finish
    jr trigger
show:
    ld a,(error)
    or a
    jp nz,warning
    ld a,(channel)
    cp 4
    ret nc
    INK theme.current.title
    TEXT 6,2,"GS sample / channel"
    ld a,(channel)
    add a,'A'
    ld l,24
    jp ui.char

offset: dw 0
remain: dw 0
position: db 0
row: db 0
orders: db 0
seconds: dw 0
stamp: db 0
volumes: block 4,0
song:
    xor a
    ld (error),a
    ld (position),a
    ld (row),a
    ld (seconds),a : ld (seconds+1),a
    ld (offset),a
    ld (offset+1),a
    ld a,(disk_mode)
    or a
    jr z,.builtin
    ; Clear any meters and errors left by the preceding disk track.
    call ui.clear
    TEXT 2,2,"Music test"
    ld a,3
    call banked.load
    ld a,(playlist.valid)
    or a
    jp z,core.unavailable
    ld hl,(playlist.size)
    jr .prepare
.builtin:
    ld a,1
    ld (playlist.valid),a
    ld hl,#4000
    ld (offset),hl
    ld hl,embedded_size
.prepare:
    ld (remain),hl
    call check_mod
    jr nc,.start
    xor a
    ld (playlist.valid),a
    jp core.unavailable
.start:
    ld a,(orders)
    cp 1
    call z,pattern_loops
    call open
    jp c,failed
    jp core.refresh
; Verify pattern and sample extents before resetting GS. Both sources
; start on sector boundaries. The whole header fits in five cache lines.
header: block 5*256,0
read_block:
    ld de,header
    ld b,5
.sector:
    push bc
    push hl
    push de
    call banked.refill
    pop de
    ld hl,banked.cache
    ld bc,256
    ldir
    pop hl
    inc h
    pop bc
    djnz .sector
    ret
check_mod:
    ld de,2108
    or a
    sbc hl,de
    ret c
    ld hl,(offset)
    call read_block
    ld a,(header+950)
    ld (orders),a
    dec a
    cp 128
    jr nc,.bad
    ld hl,header+952
    ld b,128
    xor a
.pattern:
    cp (hl)
    jr nc,.advance
    ld a,(hl)
.advance:
    inc hl
    djnz .pattern
    cp 30                      ; 31 patterns alone exceed 32768 bytes
    jr nc,.bad
    add a,a
    add a,a
    ld h,a : ld l,0
    ld de,2108
    add hl,de
    ld ix,header+42
    ld b,31
.sample:
    ld d,(ix) : ld e,(ix+1)
    add hl,de
    jr c,.bad
    add hl,de
    jr c,.bad
    ld de,30
    add ix,de
    djnz .sample
    ld de,(remain)
    or a
    sbc hl,de
    jr nz,.bad
    ld de,signatures
    ld b,3
.try:
    ld hl,header+1080
    ld c,4
.compare:
    ld a,(de)
    inc de
    cp (hl)
    jr nz,.skip
    inc hl
    dec c
    jr nz,.compare
    or a
    ret
.skip:
    dec c
    jr z,.next
    inc de
    jr .skip
.next:
    djnz .try
.bad:
    scf
    ret
signatures: db "M.K.M!K!4CHN"
; With one position, the order never changes. A backward row jump
; can be an E6x pattern loop. Count the repeats allowed at each row
; before reusing the MOD header buffer for other tracks.
repeats: block 64,0
pattern_loops:
    ld a,(header+952)
    inc a
    add a,a
    add a,a
    ld hl,(offset)
    add a,h
    ld h,a
    call read_block
    ld hl,header+60+2          ; pattern begins 1084 bytes into the file
    ld de,repeats
    ld c,64
.row:
    xor a
    ld (de),a
    ld b,4
.channel:
    ld a,(hl)
    inc hl
    and 15
    cp 14
    jr nz,.next
    ld a,(hl)
    and #f0
    cp #60
    jr nz,.next
    ld a,(hl)
    and 15
    ld (de),a
.next:
    inc hl : inc hl : inc hl
    djnz .channel
    inc de
    dec c
    jr nz,.row
    ret
play:
    call playlist.key
    jr z,.run
    call stop
    ld a,(error)
    or a
    jp nz,failed
    jp song
.run:
    ld a,(active)
    cp 1
    jr nz,poll
    ld hl,(offset)
    call banked.refill
    ld de,(remain)
    ld hl,banked.cache
.loop:
    ld a,(hl)
    call gsio.put
    jp c,failed
    dec de
    ld a,d
    or e
    jr z,.start
    inc l
    jr nz,.loop
    ld (remain),de
    ld hl,offset+1
    inc (hl)
    ret
.start:
    call close
    jp c,failed
    ld a,(handle)
    out (#b3),a
    ld a,#31
    call gsio.slow
    jp c,failed
    ld a,3
    ld (active),a
    ld a,(frames)
    ld (stamp),a
    jp core.refresh
poll:
    ld a,(frames)
    ld hl,stamp
    sub (hl)
    cp 50
    jr c,.query
    ld a,(hl)
    add a,50
    ld (hl),a
    ld hl,(seconds)
    inc hl
    ld (seconds),hl
    call time
.query:
    ld a,#60
    call gsio.query
    jp c,failed
    ld hl,position
    cp (hl)
    jp c,finish
    ld (hl),a
    ld a,#61
    call gsio.query
    jp c,failed
    cp 64
    jp nc,failed
    ld c,a
    ld a,(orders)
    cp 1
    jr nz,.update
    ld a,(row)
    cp c
    jr c,.update
    jr z,.update
    ld e,a : ld d,0
    ld hl,repeats
    add hl,de
    ld a,(hl)
    or a
    jp z,finish
    dec (hl)
.update:
    ld a,c
    ld (row),a
    ld hl,volumes
    ld b,4
    ld a,#64
    call gsio.query
.volume:
    jp c,failed
    and #7f
    ld (hl),a
    inc hl
    dec b
    jp z,indicators
    call gsio.get
    jr .volume

display:
    call playlist.draw
    ld a,(error)
    or a
    jp nz,warning
    ld a,(playlist.valid)
    or a
    ret z
    INK theme.current.title
    TEXT 6,2,"GS hardware MOD   Sec"
    call time
    INK theme.current.title
    ld a,(disk_mode)
    or a
    jr nz,.status
    TEXT 3,2,"Paso"
.status:
    ld a,(active)
    cp 1
    jr nz,.running
    TEXT 8,2,"Uploading...              "
    ret
.running:
    TEXT 8,2,"Position      Row         "
    TEXT 10,2,"Channel       Volume"
    TEXT 12,2,"A"
    TEXT 14,2,"B"
    TEXT 16,2,"C"
    TEXT 18,2,"D"
    ld a,(active)
    or a
    jp nz,indicators
    ld hl,volumes
    ld (hl),a : inc hl : ld (hl),a : inc hl : ld (hl),a : inc hl : ld (hl),a
    jr indicators
time:
    INK theme.current.value
    ATXY 6,24
    ld de,(seconds)
    jp ui.number
indicators:
    INK theme.current.value
    ld a,(position)
    ld e,a : ld d,0
    ATXY 8,11
    call ui.number
    ld a,(row)
    ld e,a : ld d,0
    ATXY 8,20
    call ui.number
    ld ix,volumes
    ld h,12
.meter:
    push hl
    ld l,7
    ld a,(ix)
    cp 60
    jr c,.level
    ld a,60
.level:
    add a,3
    rrca : rrca
    and 15
    push af
    call ui.nibble
    pop af
    ld l,16
    ld de,#0601
    call saa_view.bar
    pop hl
    inc ix
    inc h : inc h
    ld a,h
    cp 20
    jr c,.meter
    ret
    endmodule
    include "link.asm"
    include "ram.asm"
    include "generator.asm"

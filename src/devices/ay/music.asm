    module music
; PT3 owns bank 0 during playback. Restore the diagnostic bank on exit.
stop:
    call ay.silence
    jp banked.enter
init:
    call playlist.home
    call ay.probe
    ld a,(ay.active)
    or a
    jp z,core.unavailable
    ld a,(disk_mode)
    or a
    jr z,.embedded
    call playlist.pt3
    ld a,(playlist.valid)
    or a
    ret z
    di
    ld a,(ay.active)
    cp 3
    jr nz,.primary
    ld hl,(playlist.second)
    call pt3.init_second
.primary:
    ld hl,#c000
    jr .one
.embedded:
    di
    ld a,(ay.active)
    cp 3
    ld hl,single_song
    jr nz,.one
    ld hl,(footer+4)
    ld de,dual_song
    add hl,de
    call pt3.init_second
    ld hl,dual_song
.one:
    call pt3.init_first
    ei
    ret

step:
    ld a,(disk_mode)
    or a
    jr z,.play
    call playlist.key
    jr z,.test
    call ay.silence
    jp init
.test:
    ld a,(playlist.valid)
    or a
    ret z
.play:
    di
    call pt3.PLAY
    ld a,(pt3.SETUP)
    bit 7,a
    jr nz,.end
    ; Decode both parts before writing either chip to minimize stereo skew.
    ld a,(ay.active)
    cp 3
    call z,pt3.play_second
    call ay.first
    ld de,pt3.AYREGS
    call ay.flush
    ld a,(ay.active)
    cp 3
    jr nz,.meters
    ld a,1
    call ay.select
    ld de,pt3.second_regs
    call ay.flush
.meters:
    ei
    ld hl,#5800+10*32+10
    ld de,pt3.AYREGS+8
    call bars
    ld a,(ay.active)
    cp 3
    ret nz
    ld hl,#5800+15*32+10
    ld de,pt3.second_regs+8
    jp bars
.end:
    ei
    jp core.finish

; Use attributes for level updates so decoding both modules fits one frame.
bars:
    ld c,3
.channel:
    push hl
    ld a,(de)
    and #1f
    cp 16
    jr c,.level
    ld a,16
.level:
    ld b,a
    or a
    jr z,.rest
    ld a,(theme.current.meter)
    ld (ui.ink),a
    call ui.fill
.rest:
    pop hl
    push hl
    ld a,(de)
    and #1f
    cp 16
    jr nc,.next
    ld b,a
    add a,l
    ld l,a
    ld a,16
    sub b
    ld b,a
    INK theme.current.empty
    call ui.fill
.next:
    pop hl
    push de
    ld de,32
    add hl,de
    pop de
    inc de
    dec c
    jr nz,.channel
    ret

draw:
    INK theme.current.title
    ld a,(core.finished)
    or a
    jr z,.active
    cp core.blocked
    jr z,.no
    ld a,(core.repeat)
    or a
    ret nz
    call ay.first
    INK theme.current.empty
    ld hl,#5800+10*32
    ld b,8*32-1
    call ui.fill
    INK theme.current.title
    TEXT 5,2,"Playback complete     "
    ret
.no:
    TEXT 5,2,"Check device selection"
    ret
.active:
    call playlist.draw
    ld a,(disk_mode)
    or a
    jr z,.fixed
    ld a,(playlist.valid)
    or a
    jr nz,.valid
    INK theme.current.empty
    ld hl,#58a0
    ld b,64
    call ui.fill
    ld hl,#5940
    ld b,255
    jp ui.fill
.valid:
    INK theme.current.title
    ATXY 5,2
    ld de,#c000+30
    ld b,28
    call playlist.text
    INK theme.current.value
    ATXY 6,2
    ld de,#c000+66
    ld b,28
    call playlist.text
    ld a,(ay.active)
    cp 3
    jr z,.dual_meters
    jp .channels
.fixed:
    ld a,(ay.active)
    cp 3
    jr z,.dual
    TEXT 5,2,"LyraII8 (1991)        "
    INK theme.current.value
    TEXT 6,2,"Ziutek"
    jp .channels
.dual:
    TEXT 5,2,"LYRA II part 8 (2009) "
    INK theme.current.value
    TEXT 6,2,"Ziutek, Voxel 3umf"
.dual_meters:
    INK theme.current.text
    TEXT 15,2,"PSG2 A"
    TEXT 16,7,"B"
    TEXT 17,7,"C"
    ld hl,#48ea
    call meter_pixels
    ld hl,#500a
    call meter_pixels
    ld hl,#502a
    call meter_pixels
.channels:
    INK theme.current.text
    TEXT 10,2,"PSG"
    ld a,(ay.chip)
    inc a
    call ui.nibble
    TEXT 10,7,"A"
    TEXT 11,7,"B"
    TEXT 12,7,"C"
    ld hl,#484a
    call meter_pixels
    ld hl,#486a
    call meter_pixels
    ld hl,#488a
meter_pixels:
    ld c,6
    inc h
.line:
    ld b,16
    push hl
.pixel:
    ld (hl),#7e
    inc l
    djnz .pixel
    pop hl
    inc h
    dec c
    jr nz,.line
    ret
    endmodule

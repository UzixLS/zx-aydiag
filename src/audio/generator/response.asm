; Stepped frequency response stimulus. No recording hardware is assumed.
; The selected generator channel stays fixed. All levels are constant.
    module response
name: db "Frequency response",0
mode: db 0                    ; 0 ULA, 1 DAC, 2 AY, 3 SAA
point: db 0
last: db 0
hold: db 0
frames_left: db 0
nominal: dw 0
actual: dw 0

start_ula:
    call ula.setup
    ld a,50
    call ula.square
    xor a
    jr software
start_dac:
    call outputs.init
    call dac.quiet
    ld a,(dac.scan)
    push af
    xor a
    ld (dac.scan),a
    call dac.route
    pop af
    ld (dac.scan),a
    ld hl,(waves.shape)
    push hl
    ld hl,(waves.amplitude)
    push hl
    ld hl,(waves.offset)
    push hl
    xor a
    ld (waves.shape),a
    ld a,50
    ld (waves.amplitude),a
    ld a,128
    ld (waves.offset),a
    call waves.make
    pop hl
    ld (waves.offset),hl
    pop hl
    ld (waves.amplitude),hl
    pop hl
    ld (waves.shape),hl
    ld a,1
software:
    ld b,22
    jr begin
start_ay:
    call ay.probe
    ld a,(ay.active)
    cp 3
    jr nz,.chip
    ld a,(tone.target)
    call ay.select
.chip:
    ld b,27
    ld a,2
    jr begin
start_saa:
    ld b,23
    ld a,3
begin:
    ld (mode),a
    ld a,b
    ld (last),a
    xor a
    ld (point),a
    ld (hold),a
apply:
    call core.refresh
    ld a,50
    ld (frames_left),a
    ld a,(point)
    ld de,freq
    call ui.lookup
    ld (nominal),de
    ld a,(mode)
    cp 2
    jr z,ay_tone
    jr nc,saa_tone
    ex de,hl
    call synth.tune
    ld hl,(synth.actual)
    ld (actual),hl
    ld hl,(synth.rate)
    ld (synth.duration),hl
    jp synth.start

ay_tone:
    ld a,(point)
    ld de,ay_actual
    call ui.lookup
    ld (actual),de
    ld de,periods
    call ui.lookup
    ld h,d
    ld a,(tone.channel)
    add a,a
    ld d,a
    ld a,e
    call ay.put
    inc d
    ld a,h
    call ay.put
    ld a,(tone.channel)
    ld c,a
    ld b,0
    ld hl,saa.mask
    add hl,bc
    ld a,(hl)
    xor 63
    ld d,7
    call ay.put
    ld a,c
    add a,8
    ld d,a
    ld a,10
    jp ay.put
saa_tone:
    ld a,(point)
    ld de,saa_actual
    call ui.lookup
    ld (actual),de
    ld de,codes
    call ui.lookup
    ld l,d
    ld h,#99
    ld a,(saa.mixer)
    push af
    xor a
    ld (saa.mixer),a
    ld a,(saa.channel)
    ld d,a
    ld a,e
    ld e,d
    call saa.tone_on
    pop af
    ld (saa.mixer),a
    ret

step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,.hold
    cp INPUT_KEY_LEFT
    jr z,.prev
    cp INPUT_KEY_RIGHT
    jr z,.next
    ld a,(hold)
    or a
    ret nz
    ld a,(mode)
    cp 2
    jr c,.elapsed
    ld hl,frames_left
    dec (hl)
    ret nz
    jr .auto
.elapsed:
    ld a,(synth.elapsed)
    or a
    ret z
.auto:
    ld a,(last)
    ld hl,point
    cp (hl)
    jp z,core.finish
.next:
    ld hl,point
    ld a,(last)
    cp (hl)
    ret z
    inc (hl)
    jr .update
.prev:
    ld hl,point
    ld a,(hl)
    or a
    ret z
    dec (hl)
    jr .update
.hold:
    call core.suppress
    ld a,(hold)
    xor 1
    ld (hold),a
.update:
    call apply
    ld a,(hold)
    or a
    ret z
    ld hl,0
    ld (synth.duration),hl
    ret
draw:
    INK theme.current.title
    ATXY 4,2
    ld ix,(core.device)
    ld e,(ix+device_t.name)
    ld d,(ix+device_t.name+1)
    call ui.print
    INK theme.current.text
    TEXT 7,2,"Nominal Hz"
    TEXT 9,2,"Calculated Hz"
    INK theme.current.value
    ATXY 7,18
    ld de,(nominal)
    call ui.number
    ATXY 9,18
    ld de,(actual)
    call ui.number
    ld a,(mode)
    or a
    jr z,.sq
    dec a
    jr z,.dac
    dec a
    jr z,.ay
    ld a,(saa.channel)
    jr .channel
.ay:
    TEXT 13,2,"PSG "
    ld a,(ay.chip)
    inc a
    call ui.nibble
    ld a,(tone.channel)
.channel:
    add a,'A'
    push af
    TEXT 12,2,"Channel"
    pop af
    ld l,18
    call ui.char
.sq:
    TEXT 14,2,"Square"
    jr .status
.dac:
    ld a,(outputs.profile)
    ld de,outputs.profiles
    ATXY 12,2
    call ui.choice
    ld a,(dac.current)
    dec a
    ld de,dac.masks
    ATXY 12,18
    call ui.choice
    TEXT 14,2,"Sine 50%"
.status:
    INK theme.current.text
    TEXT 18,2,"Reference 1000 Hz"
    INK theme.current.cursor
    TEXT 22,1,"ENTER Hold/Run    SPACE Back "
    INK theme.current.text
    TEXT 23,1,"O/P Frequency"
    ld a,(core.finished)
    or a
    jr nz,.end
    ld a,(hold)
    or a
    jr nz,.held
    INK theme.current.success
    TEXT 20,2," SWEEP "
    ret
.held:
    INK theme.current.warning
    TEXT 20,2," HOLD  "
    ret
.end:
    TEXT 20,2," DONE  "
    ret
    endmodule

    module tone
; Parameters are reused by the automated listening sequence.
channel: dw 0
period: dw 252
volume: dw 10
mixer: dw 0
noise: dw 12
envelope: dw 2000
shape: dw 10
use_env: dw 0
target: dw 0
running: db 0
params:
    field_t chip_name,target,1,chips
    field_t chan_name,channel,2,channels
    field_t pitch_name,period,4095,0,period_steps
    field_t amp_name,volume,15,0
    field_t mix_name,mixer,3,mixes
    field_t noise_name,noise,31,0
    field_t env_name,use_env,1,core.boolean
    field_t speed_name,envelope,65535,0
    field_t shape_name,shape,15,0
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
period_steps: dw 1,1,10,100
chip_name: db "PSG",0
chan_name: db "Channel",0
pitch_name: db "Tone period",0
amp_name: db "Volume",0
mix_name: db "Mixer",0
noise_name: db "Noise period",0
env_name: db "Envelope",0
speed_name: db "Env period",0
shape_name: db "Env shape",0
chips: dw one,two
one: db "1",0
two: db "2",0
channels: dw a_name,b_name,c_name
a_name: db "A",0
b_name: db "B",0
c_name: db "C",0
mixes: dw sine,hiss,both,off
sine: db "TONE",0
hiss: db "NOISE",0
both: db "TONE+NOISE",0
off: db "OFF",0

init:
    call ay.probe
    ld a,(ay.active)
    cp 3
    ld a,1
    jr z,.two
    ld a,(ay.chip)
    ld (target),a
    xor a
.two:
    ld (params+field_t.max),a
    ld hl,params
    ld a,11
    call fields.init
    xor a
    ld (running),a
    ret
step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.adjust
    ld a,(fields.index)
    cp 10
    ld hl,sweep_driver
    jp z,sweep.open
    call core.suppress
    ld a,(running)
    xor 1
    ld (running),a
    jr .apply
.adjust:
    call fields.key
    ret nc
    ld a,(ay.active)
    cp 2
    jr nz,.apply
    ld a,1
    ld (target),a
.apply:
    call ay.silence
    call core.refresh
    ld a,(running)
    or a
    ret z
    ld a,(target)
    call ay.select
    jp play
draw:
    call fields.draw
    INK theme.current.text
    TEXT 16,2,"Tone step"
    ld a,(fields.step_size)
    ld de,period_steps
    call ui.lookup
    ATXY 16,18
    INK theme.current.value
    call ui.number
    ld a,(running)
    jp fields.status

; Program a single channel. R13 is only written when starting an envelope.
play:
    ld a,(channel)
    add a,a
    ld d,a
    ld a,(period)
    call ay.put
    inc d
    ld a,(period+1)
    call ay.put
    ld d,6
    ld a,(noise)
    call ay.put
    ld a,(mixer)
    ld hl,mask
    ld e,a
    ld d,0
    add hl,de
    ld a,(channel)
    ld b,a
    or a
    ld a,(hl)
    jr z,.mixed
.shift:
    add a,a
    djnz .shift
.mixed:
    xor #3f
    ld d,7
    call ay.put
    ld a,(use_env)
    or a
    ld a,(volume)
    jr z,.volume
    ld d,11
    ld a,(envelope)
    call ay.put
    inc d
    ld a,(envelope+1)
    call ay.put
    inc d
    ld a,(shape)
    call ay.put
    ld a,16
.volume:
    ld e,a
    ld a,(channel)
    add a,8
    ld d,a
    ld a,e
    jp ay.put
mask: db 1,8,9,0

sweep_driver: sweep_t sweep_start,ay_tone,ay.silence,0,28,16000,31,16000
sweep_start:
    ld a,(target)
    jp ay.select
ay_tone:
    ld de,(sweep.nominal)
    call ay_div
    push hl
    ex de,hl
    call ay_div
    ld (sweep.actual),hl
    pop hl
    ld a,(tone.channel)
    add a,a
    ld d,a
    ld a,l
    call ay.put
    inc d
    ld a,h
    call ay.put
    ld a,(tone.channel)
    ld c,a : ld b,0
    ld hl,channel_masks
    add hl,bc
    ld a,(hl)
    xor 63
    ld d,7
    call ay.put
    ld a,c
    add a,8
    ld d,a
    ld a,(tone.volume)
    jp ay.put
channel_masks: db 1,2,4
ay_div:
    ld hl,1
    ld bc,110841-65536
    jp sweep.divide


    endmodule

    module listen
; Save manual settings around a scripted pass.
saved: block tone.target-tone.channel,0
position: db 0
stage: db 0
timer: db 0
which: db 0
init:
    ld hl,tone.channel
    ld de,saved
    ld bc,tone.target-tone.channel
    ldir
    call ay.probe
    xor a
    ld (position),a
    ld (stage),a
    ld a,(ay.chip)
    ld (which),a
    ld a,(ay.active)
    or a
    jp z,core.finish
    ld a,(core.kind)
    cp 6
    jr nz,start
    ld a,(ay.active)
    cp 3
    jp nz,core.finish
start:
    call ay.silence
    ld a,(which)
    call ay.select
    ld a,(ay.stereo)
    ld hl,abc
    or a
    jr z,.order
    ld hl,acb
.order:
    ld a,(position)
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ld (tone.channel),a
    ld hl,252
    ld (tone.period),hl
    ld hl,1400
    ld (tone.envelope),hl
    ld a,10
    ld (tone.volume),a
    ld (tone.shape),a
    ld (tone.noise),a
    xor a
    ld (tone.mixer),a
    ld (tone.use_env),a
    ld a,60
    ld (timer),a
    ld a,(stage)
    or a
    jr z,.play
    dec a
    jr nz,.env
    inc a
    ld (tone.mixer),a
    jr .play
.env:
    dec a
    jr nz,.ramp
    inc a
    ld (tone.use_env),a
    jr .play
.ramp:
    dec a
    jr nz,.sweep
    ld (tone.volume),a
    ld a,80
    ld (timer),a
    jr .play
.sweep:
    ld hl,992
    ld (tone.period),hl
.play:
    call tone.play
    jp core.refresh
step:
    ld hl,timer
    dec (hl)
    jr z,next
    ld a,(stage)
    cp 3
    ret c
    jr nz,.sweep
    ld a,80
    sub (hl)
    ld b,0
.div:
    sub 5
    jr c,.level
    inc b
    jr .div
.level:
    ld a,(tone.volume)
    cp b
    ret z
    ld a,b
    ld (tone.volume),a
    jp tone.play
.sweep:
    ld hl,(tone.period)
    ld de,-16
    add hl,de
    ld (tone.period),hl
    jp tone.play
next:
    ld a,(core.kind)
    cp 6
    jr nz,.normal
    ld a,(which)
    xor 1
    ld (which),a
    jp nz,start
.normal:
    ld hl,position
    inc (hl)
    ld a,(hl)
    cp 3
    jp c,start
    ld (hl),0
    ld a,(core.kind)
    cp 6
    jp z,core.finish
    ld hl,stage
    inc (hl)
    ld a,(hl)
    cp 5
    jp c,start
    ld a,(ay.active)
    cp 3
    jp nz,core.finish
    ld a,(which)
    or a
    jp nz,core.finish
    inc a
    ld (which),a
    xor a
    ld (stage),a
    jp start
stop:
    ld hl,saved
    ld de,tone.channel
    ld bc,tone.target-tone.channel
    ldir
    jp ay.silence
draw:
    INK theme.current.title
    ld a,(core.finished)
    or a
    jr z,.live
    ld a,(core.repeat)
    or a
    ret nz
    ld a,(ay.active)
    or a
    jr z,.missing
    ld a,(core.kind)
    cp 6
    jr nz,.done
    ld a,(ay.active)
    cp 3
    jr z,.done
.missing:
    INK theme.current.warning
    TEXT 6,2,"Check device selection"
    ret
.done:
    TEXT 6,2,"Playback complete"
    ret
.live:
    TEXT 6,2,"PSG"
    ld a,(which)
    inc a
    call ui.nibble
    TEXT 6,6,"    Channel "
    ld a,(tone.channel)
    add a,'A'
    call ui.char
    INK theme.current.value
    ATXY 9,2
    ld a,(stage)
    ld de,stages
    call ui.choice
    ATXY 12,2
    ld a,(position)
    ld de,places
    call ui.choice
    INK theme.current.text
    TEXT 16,2,"Wiring  "
    ld a,(ay.stereo)
    ld de,psg_menu.layouts
    jp ui.choice
abc: db 0,2,1
acb: db 0,1,2
places: dw left,right,center
left: db "LEFT  ",0
right: db "RIGHT ",0
center: db "CENTER",0
stages: dw plain,noise,env,vol,sweep
plain: db "TONE       ",0
noise: db "NOISE      ",0
env: db "ENVELOPE   ",0
vol: db "LEVEL 0-15 ",0
sweep: db "SWEEP      ",0
    endmodule

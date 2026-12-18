    module dac
ports: dw 0
channels: dw 0                ; binary output mask minus one
scan: dw 0
current: db 0
params:
    field_t waveform,waves.shape,6,shapes
frequency_index equ ($-params)/field_t
    field_t generator.freq,synth.frequency,5000,0
    field_t amp,waves.amplitude,100,0
    field_t bias,waves.offset,255,0
    field_t generator.duty,synth.duty,99,0
channel_index equ ($-params)/field_t
channel_field:
    field_t mask_name,channels,14,masks
    field_t scan_name,scan,1,core.boolean
step_index equ ($-params)/field_t
    field_t fields.step_name,fields.step_size,3,fields.steps
sweep_index equ ($-params)/field_t
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
param_count equ ($-params)/field_t
waveform: db "Waveform",0
amp: db "Amplitude  %",0
bias: db "Offset / DC",0
mask_name: db "Channels",0
scan_name: db "Scan",0
shapes: dw sine,square,triangle,saw,noise,dc,walk
sine: db "SINE",0
square: db "SQUARE",0
triangle: db "TRIANGLE",0
saw: db "SAW",0
noise: db "NOISE",0
dc: db "DC",0
walk: db "BIT WALK",0
masks:
    dw m1,m2,m3,m4,m5,m6,m7,m8,m9,m10,m11,m12,m13,m14,m15
m1: db "A---",0
m2: db "-B--",0
m3: db "AB--",0
m4: db "--C-",0
m5: db "A-C-",0
m6: db "-BC-",0
m7: db "ABC-",0
m8: db "---D",0
m9: db "A--D",0
m10: db "-B-D",0
m11: db "AB-D",0
m12: db "--CD",0
m13: db "A-CD",0
m14: db "-BCD",0
m15: db "ABCD",0

; HL points to the device's four port bytes. Keep the mask on Sweep return.
init:
    ld de,(ports)
    ld (ports),hl
    or a
    sbc hl,de
    jr z,.same
    xor a
    ld (channels),a
.same:
    xor a
    ld (current),a
    ld hl,(ports)
    inc hl
    ld a,(hl)
    or a
    jr z,.set
    inc hl
    ld a,(hl)
    or a
    ld a,2
    jr z,.set
    ld a,14
.set:
    ld (channel_field+field_t.max),a
    ld hl,params
    ld a,param_count
    call fields.init
    call synth.init
    call synth.tune_current
    jp waves.make

; Send midscale only to the selected hardware profile. Profiles may overlap.
quiet:
    ld hl,(ports)
    ld b,#ff
    ld d,4
.loop:
    ld a,(hl)
    or a
    ret z
    ld c,a
    ld a,#80
    out (c),a
    inc hl
    dec d
    jr nz,.loop
    ret
stop:
    ld a,(synth.running)
    or a
    ret z
    call synth.stop
    jp quiet

step:
    ld a,(synth.elapsed)
    or a
    jr z,.input
    call quiet
    call route
    jp draw_mask
.input:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.edit
    ld a,(fields.index)
    cp sweep_index
    ld hl,sweep_driver
    jp z,sweep.open
    call core.suppress
    call core.refresh
    ld a,(synth.running)
    or a
    jp nz,stop
    call quiet
    xor a
    ld (current),a
    call route
    jp synth.start
.edit:
    call fields.key
    ret nc
    call core.refresh
    ld a,(fields.index)
    cp step_index
    ret z
    cp frequency_index
    jp z,synth.tune_current
    cp channel_index
    jr nc,.reroute
    call synth.ensure_duty
    jp waves.make
.reroute:
    ld a,(synth.running)
    or a
    ret z
    call quiet
    xor a
    ld (current),a
    jp route

route:
    call synth.reset_slots
    ld hl,0
    ld (synth.duration),hl
    ld a,(channels)
    inc a
    ld e,a
    ld a,(scan)
    or a
    jr z,.mask
    ld hl,(synth.rate)
    ld (synth.duration),hl
    ld a,(current)
.next:
    add a,a
    and 15
    jr nz,.try
    inc a
.try:
    ld b,a
    and e
    ld a,b
    jr z,.next
    ld e,a
.mask:
    ld a,e
    ld (current),a
    ld hl,(ports)
    ld d,0
.loop:
    srl e
    jr nc,.skip
    push hl
    push de
    ld c,(hl)
    ld a,d
    call synth.install
    pop de
    pop hl
.skip:
    inc hl
    inc d
    ld a,d
    cp 4
    jr nz,.loop
    ret

draw:
    ld a,(fields.previous)
    cp #ff
    jr z,.full
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jp z,.status
    call fields.draw
    ld a,(fields.index)
    cp channel_index
    jp nc,draw_mask
    jp .actual
.full:
    call fields.draw
    INK theme.current.text
    ld a,(channel_field+field_t.max)
    cp 14
    jr z,.quad
    or a
    jr nz,.stereo
    TEXT 15,2,"Mono"
    jr .clock
.stereo:
    TEXT 15,2,"A left     B right"
    jr .clock
.quad:
    TEXT 15,2,"A/B left   C/D right"
.clock:
    call generator.clock_info
    call .actual
.status:
    ld a,(synth.running)
    call fields.status
    jr draw_mask
.actual:
    ld a,(waves.shape)
    cp 4
    jr z,.na
    cp 5
    jp nz,generator.actual
.na:
    INK theme.current.value
    TEXT 18,18,"N/A  "
    ret
draw_mask:
    INK theme.current.title
    TEXT 20,15,"Out "
    ld a,(synth.running)
    or a
    jr z,.off
    ld a,(current)
    dec a
    ld de,masks
    jp ui.choice
.off:
    TEXT 20,19,"----"
    ret
; The music test takes all ports. The mask and Scan belong to the generator.
all_outputs:
    call quiet
    call synth.reset_slots
    ld a,(channel_field+field_t.max)
    inc a
    ld e,a
    jp route.mask
sine_output:
    call all_outputs
    jr make_sine
fixed_route:
    call dac.quiet
    ld a,(dac.scan)
    push af
    xor a
    ld (dac.scan),a
    call dac.route
    pop af
    ld (dac.scan),a
    ret
make_sine:
    ld hl,(waves.amplitude)
    push hl
    ld hl,(waves.offset)
    push hl
    ld a,50
    ld (waves.amplitude),a
    ld a,128
    ld (waves.offset),a
    call sine_shape
    pop hl
    ld (waves.offset),hl
    pop hl
    ld (waves.amplitude),hl
    ret
sine_shape:
    ld hl,(waves.shape)
    push hl
    xor a
    ld (waves.shape),a
    call waves.make
    pop hl
    ld (waves.shape),hl
    ret

sweep_driver: sweep_t sweep_start,sweep.dds,stop,1,1,5000,31,5000
sweep_start:
    call synth.init
    call fixed_route
    ld a,(waves.shape)
    cp 4
    jp nc,sine_shape
    jp waves.make
    endmodule

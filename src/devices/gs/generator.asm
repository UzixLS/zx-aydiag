    module gs_audio
    include "oscillator.asm"
open:
    ld hl,37500
    ld (synth.rate),hl
    ld hl,image
    ld a,length
    jp link.launch

; A = shape. A complete table wraps the card cursor to zero.
upload:
    cp 4
    ld a,0
    jr nz,.normal
    inc a
.normal:
    out (#b3),a
    ld a,9
    call gsio.command
    ret c
    ld hl,synth.wave
    ld b,0
.byte:
    ld a,(hl)
    out (#b3),a
    ld a,8
    call gsio.command
    ret c
    inc hl
    djnz .byte
    ret

; Commit a new 16-bit phase increment on voice A. Zero mutes.
pitch:
    push af
    ld a,(synth.delta)
    out (#b3),a
    xor a
    call gsio.command
    jr c,.error
    ld a,(synth.delta+1)
    out (#b3),a
    pop af
    add a,4
    jp gsio.command
.error:
    pop af
    scf
    ret

failed:
    ld (link.fault),a
    jp core.unavailable
warning:
    INK theme.current.error
    ld a,(link.fault)
    ld de,link.errors
    ATXY 19,2
    jp ui.choice
timeout:
    ld a,1
    jr failed
    endmodule

    module gs_keys
init:
    call gs_audio.open
    jp c,gs_audio.failed
    call dac_listen.sine
    xor a
    call gs_audio.upload
    jp c,gs_audio.timeout
    ld hl,change
    ld bc,24*256+84
    ld a,4
    jp piano.init
stop equ link.stop
draw:
    ld a,(link.fault)
    or a
    jp nz,gs_audio.warning
    jp piano.draw
step:
    call piano.step
    ld a,(core.state)
    cp 2
    ret nz
    ld a,(link.fault)
    or a
    ret z
    jp gs_audio.failed
change:
    ld c,a
    ld a,(link.fault)
    or a
    ret nz
    push bc
    call synth.tune
    pop bc
    ld a,c
    call gs_audio.pitch
    ret nc
    ld a,1
    ld (link.fault),a
    ret
    endmodule

    module gs_gen
shape: dw 0
frequency: dw 1000
amplitude: dw 50
offset: dw 128
duty: dw 50
channels: dw 0
scan: dw 0
current: db 0
ticks: db 0
params:
    field_t dac.waveform,shape,5,dac.shapes
    field_t generator.freq,frequency,16000,0
    field_t dac.amp,amplitude,100,0
    field_t dac.bias,offset,255,0
    field_t generator.duty,duty,99,0
    field_t dac.mask_name,channels,14,dac.masks
    field_t dac.scan_name,scan,1,core.boolean
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
init:
    ld hl,params
    ld a,9
    call fields.init
    ; Returning from an active sweep can fail to hand control to ROM.
    ld a,(fields.index)
    or a
    jr z,.fresh
    ld a,(link.fault)
    or a
    jp nz,core.failed
.fresh:
    xor a
    ld (link.fault),a
    ld (current),a
    ld hl,37500
    ld (synth.rate),hl
    jp tune
step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.adjust
    ld a,(fields.index)
    cp 8
    jr nz,.toggle
    call stop
    ld a,(link.fault)
    or a
    jp nz,core.failed
    ld hl,driver
    jp sweep.open
.toggle:
    call core.suppress
    call core.refresh
    ld a,(link.state)
    or a
    jr z,.start
    call stop
    ld a,(link.fault)
    or a
    ret z
    jp core.failed
.start:
    call gs_audio.open
    jp c,gs_audio.failed
    jr .wave
.adjust:
    call fields.key
    jr nc,.clock
    call core.refresh
    call tune
    ld a,(link.state)
    or a
    ret z
    ld a,(fields.index)
    cp 7
    ret nc
    cp 5
    jr nc,.route
    cp 1
    jr z,.route
    xor a
    call route
    ld a,(core.finished)
    or a
    ret nz
.wave:
    ld a,(shape)
    call make
    jp c,gs_audio.timeout
.route:
    xor a
    ld (current),a
    jr select
.clock:
    ld a,(scan)
    or a
    ret z
    ld a,(link.state)
    or a
    ret z
    ld hl,ticks
    dec (hl)
    ret nz
    call core.refresh
select:
    ld a,50
    ld (ticks),a
    ld a,(channels)
    inc a
    ld e,a
    ld a,(scan)
    or a
    ld a,e
    jr z,.send
    ld a,(current)
.next:
    add a,a
    and 15
    jr nz,.test
    inc a
.test:
    ld d,a
    and e
    ld a,d
    jr z,.next
.send:
    ld (current),a
    ld hl,(frequency)
    jp play
stop:
    xor a
    ld (current),a
    jp link.stop

tune:
    ld hl,duty
    ld a,(hl)
    or a
    jr nz,.freq
    inc (hl)
.freq:
    ld hl,(frequency)
    ld a,h
    or l
    jr nz,.tune
    inc hl
    ld (frequency),hl
.tune:
    jp synth.tune

; Use the resident waveform builder without changing the Spectrum DAC.
make:
    ld hl,(waves.shape)
    push hl
    ld (waves.shape),a
    ld hl,(waves.amplitude)
    push hl
    ld hl,(amplitude)
    ld (waves.amplitude),hl
    ld hl,(waves.offset)
    push hl
    ld hl,(offset)
    ld (waves.offset),hl
    ld hl,(synth.duty)
    push hl
    ld hl,(duty)
    ld (synth.duty),hl
    call waves.make
    ld a,(waves.shape)
    pop hl
    ld (synth.duty),hl
    pop hl
    ld (waves.offset),hl
    pop hl
    ld (waves.amplitude),hl
    pop hl
    ld (waves.shape),hl
    jp gs_audio.upload

driver: sweep_t prepare,sweep_tone,sweep_stop,0,1,16000,31,16000
sweep_stop:
    call stop
    ld a,(link.fault)
    ld de,link.errors
    call ui.lookup
    ld (sweep.failure),de
    ret
prepare:
    call gs_audio.open
    jp c,gs_audio.failed
    ld a,(shape)
    cp 4
    jr c,.use
    xor a
.use:
    call make
    jp c,gs_audio.timeout
    ret
sweep_tone:
    ld a,(channels)
    inc a
    ld hl,(sweep.nominal)
play:
    push af
    call synth.tune
    ld hl,(synth.actual)
    ld (sweep.actual),hl
    pop af
; A selects the enabled voices, independent of automatic scan for sweeps.
route:
    ld c,a
    ld b,4
.loop:
    srl c
    ld hl,(synth.delta)
    push hl
    jr c,.on
    ld hl,0
    ld (synth.delta),hl
.on:
    ld a,4
    sub b
    call gs_audio.pitch
    pop hl
    ld (synth.delta),hl
    jp c,gs_audio.timeout
    djnz .loop
    ret

draw:
    ld a,(link.fault)
    or a
    jr z,.normal
    xor a
    call fields.status
    TEXT 20,19,"----"
    jp gs_audio.warning
.normal:
    call fields.draw
    INK theme.current.text
    TEXT 15,2,"A/B left   C/D right"
    call generator.clock_info
    ld a,(shape)
    cp 4
    jr c,.status
    TEXT 18,18,"N/A  "
.status:
    ld a,(link.state)
    call fields.status
    INK theme.current.title
    TEXT 20,15,"Out "
    ld a,(current)
    or a
    jr z,.off
    dec a
    ld de,dac.masks
    jp ui.choice
.off:
    TEXT 20,19,"----"
    ret
    endmodule

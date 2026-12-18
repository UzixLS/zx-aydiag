    module ula
bit_mask: db 0
position: db 0
tests:
    test_t generator.name,init,step,draw,stop
    test_t generator.sound,sequence,advance,show,stop
    test_t generator.song,rtttl.init,rtttl.step,rtttl.draw,stop
    dw 0
options:
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
params:
    field_t generator.freq,synth.frequency,5000,0
    field_t generator.duty,synth.duty,99,0
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t sweep.label,sweep.zero,0,sweep.setup_choice

init:
    ld hl,params
    ld a,4
    call fields.init
    call setup
    jp prepare
setup:
    call synth.init
    xor a
    ld c,#fe
    jp synth.install
prepare:
    call synth.tune_current
    ld a,(synth.duty)
square:
    call synth.width
    ld a,(theme.current.border)
    ld e,a
    ld a,(bit_mask)
    or e
    ld d,a
    jp waves.square
step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.adjust
    ld a,(fields.index)
    cp 3
    ld hl,sweep_driver
    jp z,sweep.open
    call core.suppress
    call core.refresh
    ld a,(synth.running)
    or a
    jp z,synth.start
    jp stop
.adjust:
    call fields.key
    ret nc
    call prepare
    jp core.refresh
stop:
    call synth.stop
    ld a,(theme.current.border)
    out (#fe),a
    ret
title:
    INK theme.current.title
    ld a,(bit_mask)
    cp #10
    jr z,.beeper
    TEXT 3,2,"Tape Out    #FE.3"
    ret
.beeper:
    TEXT 3,2,"Beeper      #FE.4"
    ret
draw:
    ld a,(fields.previous)
    cp #ff
    jr z,.full
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,.status
    call fields.draw
    jp generator.actual
.full:
    call title
    call fields.draw
    call generator.clock_info
.status:
    ld a,(synth.running)
    jp fields.status

sequence:
    call setup
    ld a,50
    call square
    xor a
    ld (position),a
    call note
    jp synth.start
advance:
    ld a,(synth.elapsed)
    or a
    ret z
    ld hl,position
    inc (hl)
    ld a,(hl)
    cp 16
    jp z,core.finish
    call note
    jp core.refresh
note:
    ld de,sweep
    ld a,(position)
    call ui.lookup
    ex de,hl
    call synth.tune
    ld hl,(synth.rate)
    srl h : rr l
    srl h : rr l
    ld (synth.duration),hl
    ret
show:
    call title
    INK theme.current.text
    TEXT 7,2,"Step"
    ld a,(position)
    inc a
    cp 17
    jr c,.valid
    dec a
.valid:
    ld e,a : ld d,0
    call ui.decimal
    TEXT 7,12,"/ 16"
    jp generator.clock_info
sweep: dw 80,100,125,160,200,250,315,400,500,630,800,1000,1250,1600,2000,2500

sweep_driver: sweep_t sweep_start,sweep.dds,stop,1,1,5000,31,5000
sweep_start:
    call setup
    jp prepare
    endmodule

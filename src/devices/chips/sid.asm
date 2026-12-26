    module sid
device: db 0
clock: db 1
devices: dw direct,via_ay
direct: db "SID #xxCF",0
via_ay: db "SID AY ports",0
clock_name: db "SID clock",0
clocks: dw pal,mhz
pal: db "985248 Hz",0
mhz: db "1000000 Hz",0
port_cf: db "#xxCF",0
ports:
    ld a,(device)
    or a
    jp nz,psg_menu.menu_ports
    ld de,port_cf
    jp ui.print

waves: dw triangle,saw,pulse,noise
triangle: db "Triangle",0
saw: db "Saw",0
pulse: db "Pulse",0
noise: db "Noise",0
wave_bits: db #10,#20,#40,#80
filter_name: db "Filter",0
filters: dw core.off,lp,bp,hp
lp: db "Low pass",0
bp: db "Band pass",0
hp: db "High pass",0
filter_bits: db 0,#10,#20,#40
effects: dw core.off,sync,ring,both
sync: db "Sync",0
ring: db "Ring",0
both: db "Sync + ring",0
width_name: db "Pulse width",0
attack: db "Attack",0
decay: db "Decay",0
sustain: db "Sustain",0
release: db "Release",0
cut_name: db "Cutoff",0
res_name: db "Resonance",0
fx_name: db "Modulation",0
params:
    field_t chip.ch_name,chip.channel,2,chip.channels
    field_t chip.wave_name,chip.wave,3,waves
    field_t chip.freq_name,chip.hz,3000,0
    field_t fields.step_name,fields.step_size,3,fields.steps
    field_t chip.vol_name,chip.level,15,0
    field_t width_name,chip.width,4095,0
    field_t attack,chip.attack,15,0
    field_t decay,chip.decay,15,0
    field_t sustain,chip.sustain,15,0
    field_t release,chip.release,15,0
    field_t fx_name,chip.sync,3,effects
    field_t filter_name,chip.filter,3,filters
    field_t cut_name,chip.cutoff,2047,0
    field_t res_name,chip.resonance,15,0
    field_t sweep.label,sweep.zero,0,sweep.setup_choice
panel:
    ld hl,params
    ld a,15
    jp fields.init

; D = register #00..#1C. Both NSID Player variants use #FC for SID.
put:
    push bc
    push af
    call address
    pop af
    out (c),a
    pop bc
    ret
address:
    ld a,(device)
    or a
    ld b,d
    ld c,#cf
    ret z
    ld bc,#fffd
    out (c),d
    ld b,#bf
    ret
read:
    push bc
    call address
    jr z,.cf
    ld b,#ff
.cf:
    in a,(c)
    pop bc
    ret
clear:
    ld a,(device)
    or a
    jr z,.mute
    ld bc,#fffd
    ld a,#fc
    out (c),a
.mute:
    ld d,24
.loop:
    xor a
    call put
    dec d
    jp p,.loop
    ret
stop:
    call clear
    ld a,(device)
    or a
    ret z
    ld bc,#fffd
    out (c),b
    ret

tone:
    ld a,(clock)
    or a
    ld de,17437
    jr z,.scale
    ld de,17180
.scale:
    call chip.multiply
    ld a,6
.shift:
    sla c : rl b
    adc hl,hl
    dec a
    jr nz,.shift
    bit 7,b
    jr z,.pitch
    inc hl
.pitch:
    ld a,6
    call chip.actual
    ld a,(chip.channel)
    ld c,a
    add a,a
    add a,a
    add a,a
    sub c
    ld c,a
    ld d,a
    ld a,l
    call put
    inc d
    ld a,h
    call put
    inc d
    ld a,(chip.width)
    call put
    inc d
    ld a,(chip.width+1)
    call put
    inc d : inc d
    push hl
    ld a,(chip.attack)
    rlca : rlca : rlca : rlca
    ld hl,chip.decay
    or (hl)
    call put
    inc d
    ld a,(chip.sustain)
    rlca : rlca : rlca : rlca
    ld hl,chip.release
    or (hl)
    pop hl
    call put
    ld a,(chip.sync)
    or a
    jr z,.filter
    ; A silent oscillator drives sync/ring on the following voice.
    ld a,c
    sub 7
    jr nc,.source
    ld a,14
.source:
    ; At a 1:2 ratio sync would reset the carrier at the same phase.
    push hl
    srl h : rr l
    pop de
    srl d : rr e
    srl d : rr e
    add hl,de
    ld d,a
    ld a,l
    call put
    inc d
    ld a,h
    call put
.filter:
    ld hl,(chip.cutoff)
    ld d,21
    ld a,l
    and 7
    call put
    inc d
    dup 3
    srl h : rr l
    edup
    ld a,l
    call put
    ld a,(chip.filter)
    or a
    jr z,.volume
    ld e,a
    ld a,(chip.channel)
    ld hl,voice_bits
    add a,l : ld l,a
    jr nc,.voice
    inc h
.voice:
    ld a,(chip.resonance)
    rlca : rlca : rlca : rlca
    or (hl)
    inc d
    call put
    ld a,e
.volume:
    ld d,0
    ld e,a
    ld hl,filter_bits
    add hl,de
    ld a,(chip.level)
    or (hl)
    ld d,24
    call put
    ld a,(chip.wave)
    ld e,a : ld d,0
    ld hl,wave_bits
    add hl,de
    ld a,(chip.sync)
    add a,a
    or (hl)
    or 1
    ld d,c
    inc d : inc d : inc d : inc d
    jp put
voice_bits: db 1,2,4

voice: db "Voice",0
pwm: db "Narrow pulse",0
wide: db "Half-width pulse",0
env: db "ADSR / release",0
names: dw voice,voice,voice,saw,pwm,wide,noise,env,sync,ring,lp,bp,hp
; Leave the voice and master volume enabled while the envelope decays.
listen_gate:
    ld a,(chip.pos)
    cp 7
    ret nz
    ld a,(chip.ticks)
    cp 24
    ret nz
    ld d,4
    ld a,#10
    jp put
scenario:
    ld hl,512
    ld (chip.width),hl
    ld hl,280
    ld (chip.cutoff),hl
    ld a,8
    ld (chip.resonance),a
    ld a,12
    ld (chip.sustain),a
    ld a,5
    ld (chip.release),a
    ld a,(chip.pos)
    ld de,names
    call ui.lookup
    ld (chip.detail),de
    ld a,(chip.pos)
    cp 3
    jr nc,.waves
    ld (chip.channel),a
    ret
.waves:
    cp 7
    jr nc,.effect
    cp 5
    jr c,.select
    jr nz,.noise
    ld hl,2048
    ld (chip.width),hl
.noise:
    dec a
.select:
    sub 2
    ld (chip.wave),a
    ret
.effect:
    cp 10
    jr nc,.filter
    sub 7
    jr z,.adsr
    ld (chip.sync),a
    ret
.adsr:
    ld a,64
    ld (chip.ticks),a
    ld a,9
    ld (chip.attack),a
    ld a,6
    ld (chip.decay),a
    ld a,3
    ld (chip.sustain),a
    ld a,8
    ld (chip.release),a
    ret
.filter:
    sub 9
    ld (chip.filter),a
    ld a,1
    ld (chip.wave),a
    ret
info:
    INK theme.current.text
    TEXT 14,2,"Waveform       "
    ld a,(chip.wave)
    ld de,waves
    ld l,18
    call ui.choice
    jp menu_ui.pad_value
    endmodule

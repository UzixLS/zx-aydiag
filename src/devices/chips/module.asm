    module chip
tests:
    test_t generator.song,stream.init,stream.step,stream.draw,stop
    test_t generator.sound,listen_init,listen_step,listen_draw,listen_stop
    test_t piano.title,chip_keys.init,piano.step,piano.draw,chip_keys.stop
    test_t generator.name,init,step,draw,stop
    test_t editor.name,regview.init,regview.step,editor.draw,editor.stop
    test_t psg_menu.auto,probe.init,probe.step,probe.draw,stop
    dw 0
sid_options:
    option_t core.device_name,sid.device,2,sid.devices
    option_t sid.clock_name,sid.clock,2,sid.clocks
options:
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
; A table with one word per device. All routing stays inside page 7.
route:
    ld a,(banked.device)
    call ui.lookup
    ex de,hl
    jp (hl)
; Preserve BC/DE/HL. D = register, E = chip or bank, A = data.
put:
    push af
    ld a,(banked.device)
    or a
    jr z,.fm
    dec a
    jr z,.sid
    pop af
    jp opl.put
.fm:
    pop af
    jp fm.put
.sid:
    pop af
    jp sid.put

active: db 0
open:
    ld a,(cpu_index)
    ld hl,delays
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ld (fm.pause+1),a
    ld hl,opl_delays
    add hl,de
    ld a,(hl)
    ld (opl.pause+1),a
    ld a,1
    ld (active),a
    ld de,open_table
    jp route
open_table: dw fm.clear,sid.clear,opl.clear
delays: db 16,16,16,32,64,128
opl_delays: db 1,1,1,2,4,8
stop:
    ld a,(active)
    or a
    ret z
    xor a
    ld (active),a
    ld de,stops
    jp route
stops: dw fm.stop,sid.stop,opl.stop

; Shared live panel. Snapshot and restore the settings for the listening test.
; Every device keeps its own panel even when the corresponding menu is closed.
defaults:
    dw 0,440,10,0,2,25,0,0,4,0,2,2048,1,2,12,5,0,700,6,0
saved:
    block 3*(settings_end-settings),0
address:
    ld a,(banked.device)
    ld hl,saved
    ld de,settings_end-settings
    or a
    ret z
    add hl,de
    dec a
    ret z
    add hl,de
    ret
restore:
    call address
    inc hl : inc hl
    ld a,(hl)
    inc hl
    or (hl)
    dec hl : dec hl : dec hl
    jr nz,.load
    ld hl,defaults
.load:
    ld de,settings
    ld bc,settings_end-settings
    ldir
    jp opl.adjust
save:
    call address
    ex de,hl
    ld hl,settings
    ld bc,settings_end-settings
    ldir
    ret
settings:
channel: dw 0
hz: dw 440
level: dw 10
wave: dw 0
feedback: dw 2
depth: dw 25
mode: dw 0
bank: dw 0
algorithm: dw 4
patch: dw 0
pan: dw 2
width: dw 2048
attack: dw 1
decay: dw 2
sustain: dw 12
release: dw 5
filter: dw 0
cutoff: dw 700
resonance: dw 6
sync: dw 0
settings_end:
backup: block settings_end-settings
ch_name: db "Channel",0
freq_name: db "Frequency Hz",0
vol_name: db "Volume",0
wave_name: db "Waveform",0
feedback_name: db "Feedback",0
depth_name: db "Modulation",0
one: db "1",0
two: db "2",0
three: db "3",0
channels: dw one,two,three
init:
    ld de,panels
    jp route
panels: dw fm.panel,sid.panel,opl.panel
step:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr nz,.change
    ld a,(fields.count)
    dec a
    ld hl,fields.index
    cp (hl)
    ld hl,sweep_driver
    jp z,sweep.open
    call core.suppress
    call core.refresh
    ld a,(active)
    or a
    jp nz,stop
    jr play
.change:
    call fields.key
    ret nc
    call core.refresh
    ld a,(banked.device)
    cp 2
    jr nz,.freq
    ld a,(fields.index)
    cp 1
    call z,opl.adjust
.freq:
    ld a,(hz)
    ld hl,hz+1
    or (hl)
    jr nz,.check
    ld a,1
    ld (hz),a
.check:
    ld a,(active)
    or a
    ret z
play:
    ld hl,(hz)
    jr tone
draw:
    call fields.draw
    ld a,(active)
    jp fields.status
sweep_driver: sweep_t core.noop,sweep_tone,stop,0,20,3000,31,2500
sweep_tone:
    ld hl,(sweep.nominal)
tone:
    ld (freq),hl
    call open
    ld de,players
    jp route
players: dw fm.tone,sid.tone,opl.tone

; Multiply frequency by a fixed-point scale, result HL:BC. The ratio
; used to calculate FNUM is inverted for the calculated Hz readout.
freq: dw 0
ratio: dw 0
multiply:
    ld (ratio),de
    ld bc,(freq)
    ld hl,0
    ld a,16
.bit:
    ; Shift one multiplier bit out at a time. Feed carry from ADD
    ; into the upper half before the next iteration.
    or a
    bit 0,c
    jr z,.next
    add hl,de
.next:
    rr h : rr l : rr b : rr c
    dec a
    jr nz,.bit
    ret

; FM scale at block 7 in Q16. A = high byte of half the FNUM range.
fm_pitch:
    push af
    call multiply
    pop af
    ld d,a
    ld e,7
.scale:
    ld a,h
    cp d
    jr nc,.round
    ld a,e
    or a
    jr z,.round
    sla c : rl b
    adc hl,hl
    dec e
    jr .scale
.round:
    bit 7,b
    jr z,.ready
    inc hl
    ld a,d
    add a,d
    cp h
    jr nz,.ready
    dec hl
.ready:
    push de
    ld a,7
    sub e
    call actual
    pop de
    ret
; A = number of right shifts to apply to the inverse numerator.
actual:
    push hl
    ld bc,0
.shift:
    or a
    jr z,.divide
    srl h : rr l : rr b : rr c
    dec a
    jr .shift
.divide:
    ld de,(ratio)
    call math.divide
    ld (sweep.actual),hl
    pop hl
    ret

pos: db 0
ticks: db 0
detail: dw 0
listening: db 0
listen_init:
    ld hl,settings
    ld de,backup
    ld bc,settings_end-settings
    ldir
    ld a,1
    ld (listening),a
    xor a
    ld (pos),a
listen_start:
    ld a,30
    ld (ticks),a
    ld hl,settings
    ld de,settings+1
    ld (hl),0
    ld bc,settings_end-settings-1
    ldir
    ld hl,440
    ld (hz),hl
    ld a,10
    ld (level),a
    ld de,scenarios
    call route
    call play
    jp core.refresh
scenarios: dw fm.scenario,sid.scenario,opl.scenario
limits: db 18,13,39
listen_step:
    ld a,(banked.device)
    dec a
    call z,sid.listen_gate
    ld hl,ticks
    dec (hl)
    ret nz
    ld hl,pos
    inc (hl)
    ld a,(banked.device)
    ld e,a : ld d,0
    ld hl,limits
    add hl,de
    ld a,(pos)
    cp (hl)
    jp z,core.finish
    jr listen_start
listen_stop:
    call stop
    ld a,(listening)
    or a
    ret z
    xor a
    ld (listening),a
    ld hl,backup
    ld de,settings
    ld bc,settings_end-settings
    ldir
    ret
listen_draw:
    ld a,(core.finished)
    or a
    ret nz
    INK theme.current.title
    TEXT 6,2,"Listen for"
    TEXT 10,2,"Channel"
    TEXT 12,2,"Step"
    INK theme.current.value
    TEXT 8,2,"                          "
    ATXY 8,2
    ld de,(detail)
    call ui.print
    ATXY 10,18
    ld de,(channel)
    inc de
    call ui.number
    ATXY 12,18
    ld a,(pos)
    inc a
    ld e,a : ld d,0
    call ui.number
    ld de,info
    jp route
info: dw fm.info,sid.info,opl.info
    endmodule
    include "fm.asm"
    include "sid.asm"
    include "opl.asm"
    include "probe.asm"
    include "editor.asm"
    include "stream.asm"

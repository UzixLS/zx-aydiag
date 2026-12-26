    module ula_keys
ports: db #fe,0,0,0
init:
    call synth.init
    ld a,50
    call ula.square
    ld hl,ports
    ld a,1
    jp dac_keys.setup
stop equ ula.stop
    endmodule

    module dac_keys
; Four independent DDS slots. Unconnected ports have a 12 T JR instead
; of OUT. A silent slot has zero phase and step, so its sample is #80.
init:
    call synth.init
    call dac_listen.sine
    call outputs.selected_ports
    call outputs.start
    ld hl,(outputs.active_ports)
    call outputs.count_ports
setup:
    push af
    push hl
    ld a,(cpu_index)
    ld e,a : ld d,0
    ld hl,delays
    add hl,de
    ld a,(hl)
    ld (delay+1),a
    ld a,e
    ld de,rates
    call ui.lookup
    ld (synth.rate),de
    pop hl
    ld ix,sample
    ld de,stride
    ld b,4
.slot:
    xor a
    ld (ix+1),a
    ld (ix+2),a
    ld (ix+4),a
    ld (ix+5),a
    ld a,(hl)
    ld (ix+port-sample+1),a
    or a
    jr z,.unused
    ld (ix+port-sample+3),#ed
    ld (ix+port-sample+4),#79
    jr .next
.unused:
    ld (ix+port-sample+3),#18
    ld (ix+port-sample+4),0
.next:
    add ix,de
    inc hl
    djnz .slot
    pop af
    ld hl,change
    ld bc,24*256+72
    jp piano.init
stop:
    call synth.stop
    jp outputs.close
change:
    push af
    call synth.tune
    pop af
    ld de,slots
    call ui.lookup
    ex de,hl
    ld (hl),0
    inc hl
    ld (hl),0
    inc hl : inc hl
    ld de,(synth.delta)
    ld (hl),e
    inc hl
    ld (hl),d
    ld hl,piano.used
    ld a,(hl)
    inc hl : or (hl)
    inc hl : or (hl)
    inc hl : or (hl)
    jr nz,.run
    ld a,(port+1)
    cp #fe
    jp z,ula.stop
    call synth.stop
    ld hl,(outputs.active_ports)
    jp outputs.neutral
.run:
    ld hl,stream
    ld (core.pump),hl
    ld a,1
    ld (synth.running),a
    ret

slots: dw sample+1,sample+stride+1,sample+stride*2+1,sample+stride*3+1
; 4 * 87 + 2 + 13*n + 22 = 372 + 13*n T per sample.
delays: db 10,10,10,48,125,255
; Include 602 T per 140 samples for the keyboard and loop overhead.
rates: dw 6913,7006,7079,6998,6995,7585
stream:
    di
    ld c,140
    exx
sample:
    dup 4,slot
    ld hl,0
    ld de,0
    add hl,de
    ld (sample+slot*stride+1),hl
    ld c,h
    ld b,high synth.wave
    ld a,(bc)
    IF slot == 0
port:
    ENDIF
    ld bc,#ff00
    out (c),a
    edup
stride equ ($-sample)/4
delay:
    ld b,10
.wait:
    djnz .wait
    exx
    dec c
    exx
    jp nz,sample
    exx
    ld hl,piano.keys
    ld bc,#fefe
.check:
    in a,(c)
    xor (hl)
    and 31
    jr nz,.changed
    inc hl
    rlc b
    jr c,.check
    ld a,1
    ld (core.idle),a
    ret
.changed:
    xor a
    ld (core.idle),a
    ei
    ret
    endmodule

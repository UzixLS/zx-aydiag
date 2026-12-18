; ZX MIDI Player transports. No hardware access while browsing Device.
; Open/close form a session. An error latches until the next open, so a
; disconnected parallel board cannot turn cleanup into repeated timeouts.
    module midi_port
active: db 0
error: db 0
saved_mixer: db 0
saved_port: db 0
delays: db 2,2,2,10,26,58
open:
    xor a
    ld (error),a
    ld a,(midi.device)
    cp 3
    jr z,.sam
    call serial
    jr .ok
.sam:
    call shama.init
    jr c,.fail
.ok:
    ld a,1
    ld (active),a
    or a
    ret
.fail:
    ld a,1
    ld (error),a
    scf
    ret

serial:
    or a
    jr z,.setup
    dec a
    call ay.select
.setup:
    ld a,(cpu_index)
    ld l,a : ld h,0
    ld de,delays
    add hl,de
    ld a,(hl)
    ld (midi_io.delay+1),a
    ld a,(cpu_index)
    ld b,#3e
    ld c,b
    cp 1
    jr nz,.pentagon
    ld b,0
.pentagon:
    cp 2
    jr nz,.patch
    ld bc,0
.patch:
    ld a,b
    ld (midi_io.pad),a
    ld a,c
    ld (midi_io.pad+2),a
    ld d,7
    call ay.get
    ld (saved_mixer),a
    ld d,14
    call ay.get
    ld (saved_port),a
    ; A2 is TX. Keep keypad CTS low as in midiplayer.
    and #fa
    ld (midi_io.zero+1),a
    or 4
    ld (midi_io.one+1),a
    call ay.raw
    ld d,7
    ld a,(saved_mixer)
    or #40
    call ay.raw
    ld a,14
    ld bc,#fffd
    out (c),a
    ret

; Send one byte, preserving all register pairs except AF.
put:
    push bc
    push de
    ld e,a
    ld a,(error)
    or a
    jr nz,.done
    ld a,(midi.device)
    cp 3
    ld a,e
    jr z,.parallel
    call midi_io.uart
    jr .done
.parallel:
    call shama.send
    jr nc,.done
    ld a,2
    ld (error),a
.done:
    pop de
    pop bc
    ret

close:
    ld a,(active)
    or a
    ret z
    xor a
    ld (active),a
    ld a,(midi.device)
    cp 3
    jp z,shama.close
    ld d,7
    ld a,(saved_mixer)
    call ay.raw
    ld d,14
    ld a,(saved_port)
    call ay.raw
    ld a,(midi.device)
    or a
    ret z
    xor a
    jp ay.select
    endmodule

; ShamaZX SAM2695. A1CF is CONTROL/STATUS, A0CF is DATA8.
    module shama
init:
    call close
    ld bc,#a1cf
    ld a,#3f
    out (c),a
    ; Read the acknowledgement within 1 ms. The count scales with CPU.
    ld a,(cpu_index)
    ld e,a
    ld d,0
    ld hl,limits
    add hl,de
    ld d,(hl)
.wait:
    in a,(c)
    bit 7,a
    jr z,.ready
    dec d
    jr nz,.wait
.fail:
    call close
    scf
    ret
.ready:
    ld b,#a0
    in a,(c)
    cp #fe
    jr nz,.fail
    ret
limits: db 32,32,32,64,128,255

; E = data. RF must clear before a write. Calls are spaced by at least
; 3.5 us even at 28 MHz. Limit busy waits independently of interrupts.
send:
    ld bc,#a1cf
    ld d,0
.wait:
    in a,(c)
    and #40
    jr z,.ready
    dec d
    jr nz,.wait
    scf
    ret
.ready:
    ld b,#a0
    out (c),e
    ret
close:
    ld bc,#a1cf
    ld a,#ff
    out (c),a
    ld b,20
    djnz $
    ret
    endmodule

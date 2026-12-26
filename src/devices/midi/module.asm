    module midi
tests:
    test_t generator.song,mid_song.init,mid_song.step,mid_song.draw,mid_song.stop
    test_t generator.sound,scenario.sound,scenario.tick,scenario.draw,scenario.stop
    test_t piano.title,midi_keys.init,midi_keys.step,midi_keys.draw,stop
    test_t channels,scenario.channels,scenario.tick,scenario.draw,stop
    test_t manual,midi_panel.init,midi_panel.step,midi_panel.draw,stop
    dw 0
options:
    option_t core.device_name,device,4,devices
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
channels: db "Channel test",0
manual: db "Manual control",0
device: db 0
devices: dw standard,ts1,ts2,sam
standard: db "128 std",0
ts1: db "TS chip 1",0
ts2: db "TS chip 2",0
sam: db "ShamaZX",0
parallel: db "#A1CF #A0CF",0
ports:
    ld a,(device)
    cp 3
    ld de,psg_ports
    jp nz,ui.print
    ld de,parallel
    jp ui.print

check:
    ld a,(midi_port.error)
    or a
    ret z
    jp core.unavailable
; All MIDI stop handlers return NZ on a transport error, including a
; failed last Note Off, SysEx terminator or controller release.
finish:
    call core.stop
    jp nz,core.failed
    jp core.completed
stop:
    call midi_tx.stop
    xor a
    ld (midi_panel.playing),a
    ld a,(midi_port.error)
    or a
    ret z
    ; Only Enter may retry a failed transport. Keep O/P for file errors.
    ld hl,0
    ld (core.on_done),hl
    ret
    endmodule
    include "driver.asm"
    include "messages.asm"
    include "view.asm"
    include "scenarios.asm"
    include "panel.asm"
    include "piano.asm"
    module smf
cache equ midi_io.cache
refill equ midi_io.refill
    endmodule
    include "../../audio/smf/decoder.asm"
    include "music.asm"

    ASSERT __SJASMPLUS__ >= 0x011402
    OPT --syntax=abf
    SLDOPT COMMENT WPMEM, LOGPOINT, ASSERTION
    DEVICE ZXSPECTRUM128,stack_top
    include "config.inc"

    page 0
    org #6000
begin:
    module pt3
    include "audio/pt3/decoder.asm"
    endmodule
    include "platform/input.asm"
    include "platform/system.asm"
    include "ui/themes/palette.asm"
    include "ui/draw.asm"
    include "ui/fields.asm"
    include "ui/menu.asm"
    include "audio/rtttl.asm"
    include "audio/etracker/decoder.asm"
    include "platform/disk.asm"
    include "audio/generator/tables.asm"
    include "audio/pcm_tables.asm"
    include "audio/generator/waves.asm"
    include "ui/registers.asm"
    include "audio/generator/panel.asm"
    display "Low RAM end ",$
    assert $ <= #8000

    org #8000
vectors:
    block 257,low irq
    module core
entries: block max_entries*2,0
    endmodule
    assert $ <= #8181
    org #8181
irq:
    push af
    ld a,(frames)
    inc a
    ld (frames),a
    pop af
    ei
    reti

frames: db 0
    include "audio/pt3/contexts.asm"

main:
    di
    ld sp,stack_top
    ld a,#10
    ld (#5b5c),a
    ld bc,#7ffd
    out (c),a
    ld a,high vectors
    ld i,a
    im 2
    call detect_cpu
    call theme.apply
    jp core.start

    include "platform/timing.asm"
    include "ui/art.asm"
    include "core/app.asm"
    include "core/math.asm"
    include "ui/piano.asm"
    include "platform/filenames.asm"
    include "ui/register_view.asm"
    include "audio/generator/engine.asm"
    include "audio/generator/dac.asm"
    include "audio/generator/ula.asm"
    include "audio/pcm.asm"
    include "platform/mod_io.asm"
    include "devices/dac/mod_output.asm"
    include "audio/generator/sweep.asm"
    include "devices/registry.asm"
end_code:
    display "High RAM end ",$
    assert $ <= #be00
stack_top equ #bfff
    org #c000
single_song:
    incbin "res/music/lyraii8.pt3"
dual_song:
    incbin "res/music/lyra8mix.pt3"
saa_song:
    incbin "res/music/again.etc"
bp_song:
    incbin "res/music/gravity-falls-2-2-arepeggios.rtttl"
    db 0
bp_end:
vgy_song:
    incbin "res/music/prism.vgy"
sir_song:
    incbin "res/music/orbit.sir"
vg3_song:
    incbin "res/music/relay.vg3"
music_end:
    assert $ <= #10000
    assert dual_song-single_song > 201
    assert {b single_song+100} > 0
footer equ saa_song-16
    assert {footer} == #5450 && {footer+2} == #2133
    assert {footer+6} == #5450 && {footer+8} == #2133
    assert {footer+12} == #3230 && {footer+14} == #5354
    assert dual_song+{footer+4}+{footer+10} == footer
    IFDEF TEST_DEVICE
    savebin "test.bin",begin,end_code-begin
    ELSE
    export main
    export stack_top
    export begin
    export bp_song
    export bp_end
    export vgy_song
    export sir_song
    export vg3_song
    export music_end
    export saa_song
    export dual_song
    export disk_mode
    savebin "main.bin",begin,end_code-begin
    savebin "music.bin",single_song,music_end-single_song
    ENDIF

; Both disk and standalone players run in uncontended bank 6.
    page 6
    org #c000
mod_image:
    include "audio/mod/decoder.asm"
    include "audio/mod/mixer.asm"
    include "devices/dac/mod.asm"
mod_end:
    assert $ <= mod_player.samples
    IFNDEF TEST_DEVICE
    savebin "mod.bin",mod_image,mod_end-mod_image
    ENDIF

    page 4
    org #c000
embedded:
    incbin "res/music/paso.mod"
embedded_size equ $-embedded
    ; SAVETAP needs a nonzero trailer. The MIDI cache reads whole pages.
    db #ff
    align 256
midi_tail:
    incbin "res/music/blues2.mid",#4000
midi_size equ #4000+$-midi_tail
    assert $ < #10000
    IFNDEF TEST_DEVICE
    export embedded_size
    export midi_tail
    ENDIF

    page 3
    org #c000
    incbin "res/music/blues2.mid",0,#4000

    page 1
    org #c000
midi_image:
    include "devices/midi/module.asm"
    include "ui/intro.asm"
    include "devices/gs/module.asm"
midi_end:
    display "MIDI end ",$
    assert $ < #10000
    IFDEF TEST_DEVICE
    savebin "test-midi.bin",midi_image,midi_end-midi_image
    ELSE
    savebin "midi.bin",midi_image,midi_end-midi_image
    ENDIF

    page 7
    org #c000
synth_image:
    include "devices/chips/module.asm"
    include "devices/ay/model.asm"
    include "devices/ay/checks.asm"
    include "devices/ay/report.asm"
    include "devices/ay/bus.asm"
    include "devices/ay/piano.asm"
    include "devices/chips/piano.asm"
synth_end:
    display "Synth end ",$
    assert $ < #10000
    IFDEF TEST_DEVICE
    savebin "test-chips.bin",synth_image,synth_end-synth_image
    ELSE
    savebin "chips.bin",synth_image,synth_end-synth_image
    ENDIF

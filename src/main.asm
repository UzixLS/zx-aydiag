    ASSERT __SJASMPLUS__ >= 0x011402
    OPT --syntax=abf
    SLDOPT COMMENT WPMEM, LOGPOINT, ASSERTION
    DEVICE ZXSPECTRUM128,stack_top
    include "config.inc"

    page 0
    org #6000
begin:
    module pt1
    include "audio/pt3/decoder.asm"
    endmodule
    module pt2
    include "audio/pt3/decoder.asm"
    endmodule
    include "platform/input.asm"
    include "platform/system.asm"
    include "ui/themes/palette.asm"
    include "ui/draw.asm"
    include "ui/fields.asm"
    include "audio/generator/waves.asm"
    include "platform/disk.asm"
    include "audio/generator/tables.asm"
    display "Low RAM end ",$
    assert $ <= #8000

    org #8000
vectors:
    block 257,low irq
frames: db 0
    org #8181
irq:
    push af
    ld a,(frames)
    inc a
    ld (frames),a
    pop af
    ei
    reti

main:
    di
    ld sp,stack_top
    ld a,#10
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
    include "ui/menu.asm"
    include "core/app.asm"
    include "audio/generator/panel.asm"
    include "audio/generator/engine.asm"
    include "audio/generator/dac.asm"
    include "audio/generator/ula.asm"
    include "audio/rtttl.asm"
    include "audio/pcm.asm"
    include "audio/generator/response.asm"
    include "audio/etracker/decoder.asm"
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
    incbin "res/music/mountain.rtttl"
    db 0
sample_song:
    incbin "res/music/pulse.wav",0,2444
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
    export sample_song
    export bp_song
    export saa_song
    export dual_song
    export disk_mode
    savebin "main.bin",begin,end_code-begin
    savebin "music.bin",single_song,music_end-single_song
    ENDIF

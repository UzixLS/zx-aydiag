    module ula
name: db "Beeper / Tape Out",0
tests:
    test_t generator.name,init,step,draw,stop
    test_t generator.sound,sequence,advance,show,stop
    test_t generator.song,rtttl.init,rtttl.step,music_draw,stop
    test_t editor.name,ula_edit.init,editor.step,editor.draw,editor.stop
    dw 0
options:
    option_t core.device_name,device,2,devices
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
device: db 0
devices: dw beeper,tapeout
beeper: db "Beeper",0
tapeout: db "Tape Out",0

; Resolve the selected output when building the waveform, before sampling.
mask:
    ld a,(device)
    or a
    ld a,#10
    ret z
    ld a,#08
    ret

; A contains the selected sound bit, other sound output is inactive.
; Return the complete byte sent to the ULA, including the theme border.
put:
    ld e,a
    ld a,(theme.current.border)
    or e
    out (#fe),a
    ret

music_draw:
    call rtttl.draw
    ATXY 4,2
    jr output
title:
    ATXY 3,2
output:
    INK theme.current.title
    ld a,(device)
    ld de,devices
    call ui.choice
    ld l,14
    call ui.literal
    db "#FE.",0
    ld a,(device)
    or a
    ld a,'4'
    jp z,ui.char
    ld a,'3'
    jp ui.char
    endmodule

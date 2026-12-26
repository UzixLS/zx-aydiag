    module ula
name: db "Beeper / Tape Out",0
tests:
    test_t generator.song,rtttl.init,rtttl.step,music_draw,stop
    test_t generator.sound,sequence,advance,show,stop
    test_t piano.title,ula_keys.init,piano.step,piano.draw,ula_keys.stop
    test_t generator.name,init,step,draw,stop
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

menu_ports:
    call ui.literal
    db "#FE.",0
pin:
    ld a,(device)
    neg
    add a,4
    jp ui.nibble

music_draw:
    call playlist.draw
    ATXY 4,2
    call output
    TEXT 6,2,"RTTTL"
    INK theme.current.value
    ld de,(rtttl.title)
    ATXY 8,2
    ld b,28
    ld a,(playlist.valid)
    or a
    jr z,.pad
.loop:
    ld a,(de)
    cp ':'
    jr z,.pad
    inc de
    call ui.char
    djnz .loop
    ret
.pad:
    ld a,' '
    call ui.char
    djnz .pad
    ret
output:
    INK theme.current.title
    ld a,(device)
    ld de,devices
    jp ui.choice
    endmodule

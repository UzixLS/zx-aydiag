    include "gs.asm"
    include "driver.asm"
    include "music.asm"
    module outputs
name: db "Covox / SounDrive",0
tests:
    test_t generator.song,dac_music.init,dac_music.step,dac_music.draw,dac_music.stop
    test_t generator.sound,dac_listen.init,dac_listen.step,dac_listen.draw,dac_listen.stop
    test_t piano.title,dac_keys.init,piano.step,piano.draw,dac_keys.stop
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    test_t editor.name,dac_edit.init,editor.step,editor.draw,editor.stop
    dw 0
options:
    option_t core.device_name,profile,8,profiles
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
profile: db 0
profiles: dw fb,dd,b3,df,stereo,sprinter,sd1,sd2
fb: db "Pentagon/ATM",0
dd: db "Scorpion",0
b3: db "GS Covox",0
df: db "SpecDrum",0
stereo: db "Stereo",0
sprinter: db "Sprinter",0
sd1: db "SD Mode 1",0
sd2: db "SD Mode 2",0

; Describe the physical outputs at the screen position in HL.
sides:
    push hl
    call selected_ports
    call count_ports
    pop hl
    cp 4
    jr z,.quad
    cp 2
    jr z,.stereo
    call ui.literal
    db "Mono",0
    ret
.stereo:
    call ui.literal
    db "A left     B right",0
    ret
.quad:
    call ui.literal
    db "A/B left   C/D right",0
    ret

menu_ports:
    push hl
    call selected_ports
    ex de,hl
    pop hl
    ld a,(de)
    cp gs.data
    jr nz,.plain
    call ui.literal
    db "B3 (cmd BB)",0
    ret
.plain:
    ld b,4
    jr .port
.next:
    ld a,(de)
    or a
    ret z
    ld a,' '
    call ui.char
.port:
    ld a,(de)
    call ui.hex
    inc de
    djnz .next
    ret

; Report an unacknowledged GS command in any DAC test. A raw B3 DAC
; can still play. Remove an earlier warning on successful retry.
start:
    ld a,(hl)
    cp gs.data
    jp nz,open
    call open
    ATXY 21,2
    INK theme.current.text
    ld de,fields.spaces
    jp nc,ui.print
    INK theme.current.warning
    call ui.literal
    db "GS no ACK",0
    ret

init:
    call selected_ports
    jp dac.init
    endmodule

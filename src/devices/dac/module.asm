    include "driver.asm"
    include "music.asm"
    module outputs
name: db "Covox / SounDrive",0
tests:
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    test_t generator.song,dac_music.init,dac_music.step,dac_music.draw,dac_music.stop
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
    call menu_ui.ports
    push hl
    call selected_ports
    ex de,hl
    pop hl
    ld b,4
.loop:
    ld a,(de)
    or a
    jr z,.blank
    call ui.hex
    jr .next
.blank:
    ld a,' '
    call ui.char
    ld a,' '
    call ui.char
.next:
    inc l
    inc de
    djnz .loop
    ret

init:
    call selected_ports
    jp dac.init
    endmodule

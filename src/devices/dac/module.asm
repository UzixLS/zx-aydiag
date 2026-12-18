    include "music.asm"
    module outputs
name: db "Covox / SounDrive",0
tests:
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    test_t generator.song,dac_music.init,dac_music.step,dac_music.draw,dac_music.stop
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
ports:
    db #fb,0,0,0
    db #dd,0,0,0
    db #b3,0,0,0
    db #df,0,0,0
    db #0f,#4f,0,0
    db #fb,#4f,0,0
    db #0f,#1f,#4f,#5f
    db #f1,#f3,#f9,#fb

; Menu and tests use the same zero-padded group of four ports at HL.
selected_ports:
    ld a,(profile)
    ld l,a : ld h,0
    add hl,hl : add hl,hl
    ld de,ports
    add hl,de
    ret

menu_ports:
    INK theme.current.text
    TEXT 3,2,"Ports"
    call selected_ports
    ex de,hl
    INK theme.current.value
    ATXY 3,18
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

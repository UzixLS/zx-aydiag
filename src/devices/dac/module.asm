    module outputs
name: db "Covox / SounDrive",0
tests:
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    test_t generator.song,pcm.init,pcm.step,pcm.draw,pcm.stop
    test_t response.name,response.start_dac,response.step,response.draw,dac.stop
    dw 0
options:
    option_t dac.profile_label,profile,8,profiles
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
profile: dw 0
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
init:
    ld hl,profile
    ld de,profiles
    ld bc,ports
    ld a,7
    jp dac.init
    endmodule

    module covox
name: db "Covox",0
tests:
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    dw 0
profile: dw 0
profiles: dw fb,dd,b3,df,stereo,sprinter
fb: db "Pentagon/ATM",0
dd: db "Scorpion",0
b3: db "GS Covox",0
df: db "SpecDrum",0
stereo: db "Stereo",0
sprinter: db "Sprinter",0
ports:
    db #fb,0,0,0
    db #dd,0,0,0
    db #b3,0,0,0
    db #df,0,0,0
    db #0f,#4f,0,0
    db #fb,#4f,0,0
init:
    ld hl,profile
    ld de,profiles
    ld bc,ports
    ld a,5
    jp dac.init
    endmodule

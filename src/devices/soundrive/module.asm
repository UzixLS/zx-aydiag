    module sd
name: db "SounDrive",0
tests:
    test_t generator.name,init,dac.step,dac.draw,dac.stop
    dw 0
profile: dw 0
profiles: dw mode1,mode2
mode1: db "Mode 1",0
mode2: db "Mode 2",0
ports:
    db #0f,#1f,#4f,#5f
    db #f1,#f3,#f9,#fb
init:
    ld hl,profile
    ld de,profiles
    ld bc,ports
    ld a,1
    jp dac.init
    endmodule

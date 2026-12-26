    module psg_menu
name: db "AY / YM / TurboSound",0
tests:
    test_t generator.song,music.init,music.step,music.draw,music.stop
    test_t generator.sound,listen.init,listen.step,listen.draw,listen.stop
    test_t piano.title,psg_keys.init,piano.step,psg_keys.draw,psg_keys.stop
    test_t generator.name,tone.init,tone.step,tone.draw,ay.silence
    test_t editor.name,ay_edit.init,ay_edit.step,editor.draw,editor.stop
    test_t auto,check.init,check.step,report.draw,ay.silence
    test_t registers,check.init,check.step,report.draw,ay.silence,2
    test_t address,check.init,check.step,report.draw,ay.silence,3
    test_t ts,check.init,check.step,report.draw,ay.silence,4
    test_t compare,listen.init,listen.step,listen.draw,listen.stop,6
    test_t bus.title,bus.init,bus.step,bus.draw,ay.silence
    test_t config,check.init,check.step,report.draw,ay.silence,1
    dw 0
options:
    option_t core.device_name,ay.mode,3,modes
    option_t stereo,ay.stereo,2,layouts
    option_t core.repeat_name,core.repeat,2,core.boolean
    option_t extra,model.arm,2,probes
    dw 0
auto: db "Auto test",0
config: db "Configuration",0
registers: db "Register test",0
address: db "Address test",0
ts: db "TurboSound test",0
stereo: db "Stereo",0
modes: dw detect,single,pair
detect: db "AUTO",0
single: db "SINGLE",0
pair: db "TURBOSOUND",0
layouts: dw abc,acb
abc: db "ABC",0
acb: db "ACB",0
compare: db "Channel comparison",0
extra: db "AY8930 probe",0
probes: dw core.off,reset
reset: db "RESET ONCE",0
menu_ports:
    ld de,psg_ports
    jp ui.print
    endmodule

    module psg_menu
name: db "AY / YM / TurboSound",0
tests:
    test_t auto,check.init,check.step,report.draw,ay.silence
    test_t config,check.init,check.step,report.draw,ay.silence
    test_t registers,check.init,check.step,report.draw,ay.silence
    test_t address,check.init,check.step,report.draw,ay.silence
    test_t ts,check.init,check.step,report.draw,ay.silence
    test_t sound,listen.init,listen.step,listen.draw,listen.stop
    test_t compare,listen.init,listen.step,listen.draw,listen.stop
    test_t generator,tone.init,tone.step,tone.draw,ay.silence
    test_t edit,editor.init,editor.step,editor.draw,editor.stop
    test_t song,music.init,music.step,music.draw,ay.silence
    test_t bus.title,bus.init,bus.step,bus.draw,ay.silence
    test_t bus.stress,bus.init,bus.step,bus.draw,ay.silence
    test_t response.name,response.start_ay,response.step,response.draw,ay.silence
    dw 0
options:
    option_t device,ay.mode,3,modes
    option_t stereo,ay.stereo,2,layouts
    option_t core.repeat_name,core.repeat,2,core.boolean
    dw 0
auto: db "Auto test",0
config: db "Configuration",0
registers: db "Register test",0
address: db "Address test",0
ts: db "TurboSound test",0
device: db "Device",0
stereo: db "Stereo",0
modes: dw detect,single,pair
detect: db "AUTO",0
single: db "SINGLE",0
pair: db "TURBOSOUND",0
layouts: dw abc,acb
abc: db "ABC",0
acb: db "ACB",0
sound: db "Sound test",0
compare: db "Channel comparison",0
generator: db "Signal generator",0
edit: db "Register editor",0
song: db "Music test",0
    endmodule

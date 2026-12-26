    include "ay/driver.asm"
    ; Shared with the GS link test in bank 1.
    module check
patterns:
    db 0,#ff,#55,#aa,1,2,4,8,16,32,64,128
    db #fe,#fd,#fb,#f7,#ef,#df,#bf,#7f
patterns_end:

    endmodule
    module bus
title: db "Data bus test",0
    endmodule
    include "ay/sound.asm"
    include "ay/editor.asm"
    include "ay/music.asm"
    include "ay/menu.asm"
    include "ula/module.asm"
    include "ula/editor.asm"
    include "dac/module.asm"
    include "dac/editor.asm"
    include "saa1099/module.asm"
    include "saa1099/editor.asm"
    include "saa1099/piano.asm"
    include "dac/listen.asm"
    include "dac/piano.asm"
    include "midi/resident.asm"
    include "banked.asm"
    IFDEF TEST_DEVICE
    include "tests/device.asm"
    ENDIF
no_options: dw 0
psg_ports: db "#FFFD #BFFD",0     ; shared AY and TSFM Pro interface
registry:
    device_t psg_menu.name,psg_menu.tests,psg_menu.options,banked.enter,playlist.home,psg_menu.menu_ports
    device_t ula.name,ula.tests,ula.options,core.noop,core.noop,ula.menu_ports
    device_t outputs.name,outputs.tests,outputs.options,core.noop,core.noop,outputs.menu_ports
    device_t saa.name,saa.tests,saa.options,core.noop,core.noop,saa.menu_ports
    device_t midi_io.name,midi.tests,midi.options,midi_io.enter,playlist.home,midi.ports
    device_t banked.fm,chip.tests,chip.options,banked.ym,banked.leave,psg_menu.menu_ports
    device_t banked.gs,general.tests,general.options,midi_io.enter,playlist.home,general.ports
    device_t banked.sid,chip.tests,chip.sid_options,banked.mos,banked.leave,sid.ports
    device_t banked.opl,chip.tests,chip.options,banked.yamaha,banked.leave,opl.ports
    IFDEF TEST_DEVICE
    device_t dummy.name,dummy.tests,no_options,core.noop,core.noop
    ENDIF
    dw 0

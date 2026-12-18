    include "ay/driver.asm"
    include "ay/checks.asm"
    include "ay/report.asm"
    include "ay/bus.asm"
    include "ay/sound.asm"
    include "ay/editor.asm"
    include "ay/music.asm"
    include "ay/menu.asm"
    include "beeper/module.asm"
    include "tapeout/module.asm"
    include "covox/module.asm"
    include "soundrive/module.asm"
    IFDEF TEST_DEVICE
    include "tests/device.asm"
    ENDIF
no_options: dw 0
registry:
    device_t psg_menu.name,psg_menu.tests,psg_menu.options,core.noop,core.noop
    device_t beeper.name,ula.tests,ula.options,beeper.enter,core.noop
    device_t tapeout.name,ula.tests,ula.options,tapeout.enter,core.noop
    device_t covox.name,covox.tests,no_options,core.noop,core.noop
    device_t sd.name,sd.tests,no_options,core.noop,core.noop
    IFDEF TEST_DEVICE
    device_t dummy.name,dummy.tests,no_options,core.noop,core.noop
    ENDIF
    dw 0

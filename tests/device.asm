    module dummy
name: db "Fixture",0
tests:
    dup 19
    test_t name,core.noop,core.finish,draw,core.noop
    edup
    dw 0
draw:
    INK theme.current.success
    TEXT 6,2,"TEST DEVICE"
    ret
    endmodule

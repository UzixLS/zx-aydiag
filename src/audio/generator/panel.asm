    module generator
name: db "Signal generator",0
freq: db "Frequency  Hz",0
duty: db "Duty       %",0
sound: db "Sound test",0
song: db "Music test",0
clock_info:
    INK theme.current.text
    TEXT 17,2,"Sample rate           Hz"
    TEXT 18,2,"Calculated            Hz"
    INK theme.current.value
    ld de,(synth.rate)
    ATXY 17,17
    call ui.decimal
actual:
    INK theme.current.value
    ld de,(synth.actual)
    ATXY 18,17
    jp ui.decimal
    endmodule

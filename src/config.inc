INPUT_KEY_NONE  equ 0
INPUT_KEY_RIGHT equ 1
INPUT_KEY_LEFT  equ 2
INPUT_KEY_DOWN  equ 4
INPUT_KEY_UP    equ 8
INPUT_KEY_ACT   equ 16
INPUT_KEY_BACK  equ 32
INPUT_REPEAT_FIRST equ 11
INPUT_REPEAT equ 2

    module core
max_entries equ 64
    endmodule

    STRUCT device_t
name    word
tests   word
options word
enter   word
leave   word
ports   word 0       ; optional value renderer, HL points to the Ports column
    ENDS

    STRUCT test_t
name    word
init    word
step    word
draw    word
stop    word
kind    byte 0       ; device-defined operation, independent of list order
    ENDS

    ; A sweep borrows a generator's route. prepare is called once,
    ; play reads sweep.nominal and returns the realized Hz in sweep.actual.
    STRUCT sweep_t
prepare word
play    word
stop    word
soft    byte         ; 1 = DDS sample clock, 0 = frame clock
minimum byte
maximum word
first   word
last    word
    ENDS

    STRUCT option_t
name    word
addr    word
count   byte
values  word
    ENDS

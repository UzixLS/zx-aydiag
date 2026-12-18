var_input_key: db 0
var_input_key_last: db 0
var_input_key_hold_timer: db 0
cpu_index: db 0

; ROM 48 BASIC paged in. Reset by passing through the 128 BASIC ROM.
exit:
    di
    xor a
    out (#fe),a
    ld bc,#7ffd
    out (c),a
    rst 0

    module beeper
name: db "Beeper",0
enter:
    ld a,#10
    ld (ula.bit_mask),a
    ret
    endmodule

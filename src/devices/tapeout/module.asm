    module tapeout
name: db "Tape Out",0
enter:
    ld a,#08
    ld (ula.bit_mask),a
    ret
    endmodule

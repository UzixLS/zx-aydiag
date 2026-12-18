; Only commands need a handshake. The B3 data stream runs through
; the same fixed-time loop as the other mono DACs.
    module gs
data equ #b3
control equ #bb
covox equ #0e
reset_flags equ 0

; A = command. Carry indicates timeout. Preserve HL (port group).
command:
    ld bc,#ff00 + control
    out (c),a
    ; Bit 0 clears when the GS firmware accepts the command. Bound the
    ; wait so a missing GS or a plain #B3 DAC cannot freeze the UI.
    ld de,4096
.wait:
    in a,(c)
    rrca
    ret nc
    dec de
    ld a,d
    or e
    jr nz,.wait
    scf
    ret

    endmodule

    module math
; Round unsigned HL:BC / DE to nearest. Quotient fits in 16 bits.
divide:
    ld a,16
.bit:
    sla c : rl b
    adc hl,hl
    or a
    sbc hl,de
    jr nc,.one
    add hl,de
    jr .next
.one:
    inc c
.next:
    dec a
    jr nz,.bit
    add hl,hl
    or a
    sbc hl,de
    jr c,.done
    inc bc
.done:
    ld h,b : ld l,c
    ret
    endmodule

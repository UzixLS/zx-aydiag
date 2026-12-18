; Non-timed part of the DAC stream player. Keep only the sample loop
; and its working state in uncontended RAM.
    module pcm
header: db "RIFF",#ff,#ff,#ff,#ff,"WAVEfmt "
    dd 16
    dw 1,1
    dw #ffff,0,#ffff,0
    dw 1,8
    db "data"
; Each row is 8 kHz then 4 kHz, indexed by CPU profile.
delays:     db 16,16,16,43,98,207, 43,44,44,98,207,0
two_delay:  db 17,17,17,44,99,208, 44,45,45,99,208,0
four_delay: db 12,13,13,40,94,204, 40,40,41,94,204,0
    endmodule

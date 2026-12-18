    module pt3
; INIT builds the tables in the decoder workspace. Save PSG2 first, then
; initialize PSG1 in place. Only the live prefix changes during playback.
live equ VAR0END-VARS
    assert live == VT_+16-VARS

; The original INIT clears channels, but retains control bytes such as
; envelope slide delay. Reset these too when switching parts or tracks.
init_first:
    push hl
    ld hl,VARS
    ld de,VARS+1
    ld bc,NoteTable-VARS-1
    ld (hl),0
    ldir
    pop hl
    jp INIT
init_second:
    call init_first
    ld hl,VARS
    ld de,second
    ld bc,VARSEND-VARS
    ldir
    ld hl,second+(NT_-VARS)
    ld (second+(NoteTable-VARS)),hl
    ld hl,second+(VT_-VARS)
    ld (second+(VolumeTable-VARS)),hl
    ret

; Interrupts remain disabled until both register images have been sent.
play_second:
    ld hl,VARS
    ld de,saved
    call copy_live
    ld hl,second
    ld de,VARS
    call copy_live
    call PLAY
    ld hl,VARS
    ld de,second
    call copy_live
    ld hl,saved
    ld de,VARS
copy_live:
    ld bc,live
    ldir
    ret

; Use the gap after the IM2 handler for the routines above and align
; the second context for its other use as two DDS lookup tables.
    assert $ <= #8200
    align 256
second: block VARSEND-VARS,0
second_regs equ second+(AYREGS-VARS)
saved: block live,0
    endmodule

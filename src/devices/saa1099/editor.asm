    module saa_edit
layout: editor_t 1,count,heading,paint,write,saa.stop
; Keep holes out of both the cursor sequence and the output trace.
regs: db #00,#01,#02,#03,#04,#05,#08,#09,#0a,#0b,#0c,#0d
    db #10,#11,#12,#14,#15,#16,#18,#19,#1c
count equ $-regs
    assert count <= editor.max_rows
labels:
    db "Level A ","Level B ","Level C ","Level D ","Level E ","Level F "
    db "Freq A  ","Freq B  ","Freq C  ","Freq D  ","Freq E  ","Freq F  "
    db "Oct A/B ","Oct C/D ","Oct E/F ","Tone    ","Noise   ","Noise CK"
    db "Env A-C ","Env D-F ","Control "
    assert $-labels == count*8

init:
    ld hl,layout
    call editor.init
    ; Hold sync during setup. Start the oscillators only after all
    ; six channels and both mixers have known, silent values.
    call saa.prepare
    ld hl,editor.written
    ld de,regs
    ld b,count
.loop:
    ld a,(de)
    push bc
    push de
    ld d,a
    cp #1c
    ld a,0
    jr nz,.send
    inc a
.send:
    ld (hl),a
    call saa.put
    inc hl
    pop de
    pop bc
    inc de
    djnz .loop
    ret

write:
    ld (hl),a
    ld c,d : ld b,0
    ld hl,regs
    add hl,bc
    ld d,(hl)
    jp saa.put

heading:
    ld a,(saa.device)
    ld de,saa.devices
    call editor.output_heading
    TEXT 2,23,"SAA1099"
    TEXT 20,2,"Q/A Select       Page "
    ld a,(editor.top)
    or a
    ld a,'1'
    jr z,.page
    inc a
.page:
    call ui.char
    call ui.literal
    db "/2",0
    ret

paint:
    ld a,'R'
    call ui.char
    push hl
    ld hl,regs
    add hl,bc
    ld a,(hl)
    pop hl
    push bc
    call editor.value
    pop bc
    push hl
    ld h,b : ld l,c
    add hl,hl : add hl,hl : add hl,hl
    ld de,labels
    add hl,de
    ex de,hl
    pop hl
    ld b,8
.loop:
    ld a,(de)
    call ui.char
    inc de
    djnz .loop
    ret
    endmodule

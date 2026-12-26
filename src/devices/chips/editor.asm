    module regview
    align 256
maps:
    lua allpass
        dofile("lua/chip_regs.lua")
    endlua
    assert $-maps == 1024
; These tables are built for the selected bank. A group is at most 12
; physical addresses. The runtime shadow covers both banks simultaneously.
shadow: block 512,0
list: block 256,0
    assert low shadow == 0 && low list == 0
bank: db 0
first: db 0
length: db 0
layout: editor_t 0,12,heading,paint,write,chip.stop
; D=address E=bank. Return A=function or zero. Preserve the other registers.
function:
    push hl
    ld a,(banked.device)
    cp 2
    jr nz,.page
    add a,e
.page:
    add a,high maps
    ld h,a
    ld l,d
    ld a,(hl)
    pop hl
    or a
    ret

init:
    call chip.open
    ld hl,layout
    call editor.init
    xor a
    ld (bank),a
    ld (first),a
    ld (editor.index),a
    ; Initialize only documented registers to a known silent state.
    ld e,0
    call zero
    ld a,(banked.device)
    cp 1
    jr z,.start
    inc e
    call zero
.start:
    call restore_border
    call scan
    jr page
zero:
    ld d,0
.loop:
    call function
    jr z,.next
    xor a
    ld c,a
    ld a,(banked.device)
    cp 2
    jr nz,.send
    ld a,e
    or a
    jr z,.send
    ld a,d
    cp 5
    jr nz,.send
    inc c
.send:
    ld a,c
    call store
.next:
    inc d
    jr nz,.loop
    ret
scan:
    ld a,(bank)
    ld e,a
    ld d,0
    ld hl,list
.loop:
    call function
    jr z,.next
    ld (hl),d
    inc l
.next:
    inc d
    jr nz,.loop
    ld a,l
    ld (length),a
    ret
page:
    ld a,(first)
    ld c,a
    ld a,(length)
    sub c
    cp 12
    jr c,.count
    ld a,12
.count:
    ld (layout+editor_t.count),a
    ld b,a
    ld a,(bank)
    add a,high shadow
    ld d,a
    ld hl,editor.written
.loop:
    push hl
    ld h,high list : ld l,c
    ld e,(hl)
    ld a,(de)
    pop hl
    ld (hl),a
    inc hl : inc c
    djnz .loop
    ; Erase the tail when changing to a shorter group.
    ld a,(layout+editor_t.count)
    add a,5
.blank:
    cp 17
    jp z,core.refresh
    ld h,a : ld l,1
    INK theme.current.text
    call ui.literal
    db "                              ",0
    ld a,h
    inc a
    jr .blank

step:
    ld a,(editor.index)
    or a
    jr nz,.key
    ld a,(var_input_key)
    cp INPUT_KEY_RIGHT
    jr z,.right
    cp INPUT_KEY_LEFT
    jr nz,.key
    ld a,(first)
    sub 12
    jr nc,.move
    call toggle
    ld a,(length)
    dec a
    ld b,0
.prev:
    sub 12
    jr c,.done
    inc b
    jr .prev
.done:
    ld a,b
    add a,a
    add a,b
    add a,a
    add a,a
    jr .move
.right:
    ld a,(first)
    add a,12
    ld hl,length
    cp (hl)
    jr c,.move
    call toggle
    xor a
.move:
    ld (first),a
    jp page
.key:
    ld a,(var_input_key)
    or a
    jp nz,editor.step
    jp readings
toggle:
    ld a,(banked.device)
    cp 1
    ret z
    ld a,(bank)
    xor 1
    ld (bank),a
    jp scan
heading:
    INK theme.current.text
    TEXT 3,2,"Bank "
    ld a,(bank)
    inc a
    call ui.nibble
    call ui.literal
    db "  O/P Group",0
    xor a
    call editor.row
    INK theme.current.title
    TEXT 4,2,"Reg   Set  Bits      Name"
    INK theme.current.warning
    TEXT 23,1,"Set = last byte sent"
readings:
    ld a,(banked.device)
    cp 1
    ret nz
    INK theme.current.text
    TEXT 18,2,"Read  POTX POTY OSC3 ENV3"
    ld d,#19
    ATXY 19,9
.loop:
    call sid.read
    call ui.hex
    inc l : inc l : inc l
    inc d
    ld a,d
    cp #1d
    jr nz,.loop
    ret
address:
    ld a,(first)
    add a,c
    ld l,a : ld h,high list
    ld d,(hl)
    ld a,(bank)
    ld e,a
    ret
write:
    ld (hl),a
    push af
    ld c,d
    call address
    pop af
    call store
restore_border:
    ld a,(banked.device)
    cp 2
    jp z,opl.border
    ret
store:
    ld h,high shadow
    ld l,d
    bit 0,e
    jr z,.save
    inc h
.save:
    ld (hl),a
    jp chip.put
paint:
    push hl
    push de
    call address
    call function
    ld b,a
    ld a,d
    pop de
    pop hl
    push af
    ld a,'R'
    call ui.char
    pop af
    push bc
    call editor.value
    pop bc
    ld a,b
    ld de,labels
    call ui.choice
.pad:
    ld a,l
    cp 30
    ret nc
    ld a,' '
    call ui.char
    jr .pad
labels:
    dw 0,timer,control,key,mult,level,ad,decay,sustain,release,ssg
    dw freq,alg,rhythm,pair,pitch,pan,wave,pulse,cutoff,filter,volume,sid_ad,sid_sr
sid_ad: db "Atk/Dec",0
sid_sr: db "Sus/Rel",0
timer: db "Timer",0
control: db "Control",0
key: db "Key on",0
mult: db "Mult",0
level: db "Level",0
ad: db "Attack",0
decay: db "Decay",0
sustain: db "Sustain",0
release: db "Release",0
ssg: db "SSG-EG",0
freq: db "Freq",0
alg: db "Alg/FB",0
rhythm: db "Rhythm",0
pair: db "4-op",0
pitch: db "Key/Hz",0
pan: db "Pan/FB",0
wave: db "Wave",0
pulse: db "Width",0
cutoff: db "Cutoff",0
filter: db "Filter",0
volume: db "Volume",0
    endmodule

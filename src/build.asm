    ASSERT __SJASMPLUS__ >= 0x011402
    OPT --syntax=abf
    DEVICE ZXSPECTRUM128,stack_top
    include "build/main.exp"

    page 0
    org begin
    incbin "build/main.bin"
code_end:
    assert $ <= #be00
    org #c000
    incbin "build/music.bin"
payload_end:
    assert $ <= #10000
    savesna "main.sna",main

; BASIC 10 CLEAR 24499 : LOAD "" CODE : RANDOMIZE USR main
    MACRO NUMBER n
    db "0",#0e,0,0
    dw n
    db 0
    ENDM

ramtop equ #5fb3
    org #5d3b
tape:
    dw #0a00,.end-$-4
    db #fd
    NUMBER ramtop
    db ":",#ef,'""',#af,":",#f9,#c0
    NUMBER main
    db #0d
.end:
    emptytap "main.tap"
    savetap "main.tap",BASIC,"AYDiag",tape,tape.end-tape,10
    savetap "main.tap",CODE,"AYDiag.bin",begin,payload_end-begin

; As in midiplayer, TR-DOS leaves the next sector in #5cf4 after boot.B.
    org #5d3b
boot:
    dw #0a00,.end-$-4
    db #fd
    NUMBER ramtop
    db ":",#f9,#c0
    NUMBER .enter
    db ":",#ea
.enter:
    di
    ld sp,ramtop
    ld a,#10
    ld bc,#7ffd
    out (c),a
    ld hl,begin
    ld de,(#5cf4)
    ld bc,(((code_end-begin+255)/256)<<8)+5
    call #3d13
    ; Keep the directory in screen RAM until the first menu clears it.
    ld hl,#4000
    ld de,0
    ld bc,#0805
    call #3d13
    ld de,.single
    ld hl,#c000
    call .load
    ld de,.dual
    ld hl,dual_song
    call .load
    jp main
.single: db "LYRAII8 C" : dw dual_song-#c000
.dual:   db "LYRA8MIXC" : dw payload_end-dual_song
.load:
    push hl
    ld hl,#4000
.file:
    push hl
    push de
    ld b,9
.match:
    ld a,(de)
    cp (hl)
    jr nz,.next
    inc de
    inc hl
    djnz .match
    inc hl : inc hl
    ld a,(de)
    cp (hl)
    jr nz,.next
    inc de : inc hl
    ld a,(de)
    cp (hl)
    jr nz,.next
    inc hl
    ld a,(de)
    ld b,a
    dec de
    ld a,(de)
    or a
    jr z,.aligned
    inc b
.aligned:
    ld a,(hl)
    cp b
    jr nz,.next
    inc hl
    ld e,(hl) : inc hl : ld d,(hl)
    pop hl : pop hl : pop hl
    ld c,5
    jp #3d13
.next:
    pop de
    pop hl
    ld bc,16
    add hl,bc
    ld a,h
    cp #48
    jr c,.file
    ; Missing or incompatible module. Do not feed stale RAM to a decoder.
    ld a,2
    out (#fe),a
    jr $

    db #0d
.end:
    assert ramtop-boot.end > 256
    emptytrd "main.trd","AYDIAG"
    savetrd "main.trd","boot.B",boot,boot.end-boot,10
    savetrd "main.trd",&"boot.B",begin,code_end-begin
    savetrd "main.trd","LYRAII8.C",#c000,dual_song-#c000
    savetrd "main.trd","LYRA8MIX.C",dual_song,payload_end-dual_song
    assert dual_song+((payload_end-dual_song+255)/256)*256 <= #10000

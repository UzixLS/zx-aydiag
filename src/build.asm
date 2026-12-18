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
    page 6
    org #c000
    incbin "build/mod.bin"
disk_end:
    assert (disk_end-begin+255)/256 <= 110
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
    im 1
    ld sp,ramtop
    ld a,#16
    ld (#5b5c),a
    ld bc,#7ffd
    out (c),a
    ld hl,begin
    ld de,(#5cf4)
    ld bc,(((disk_end-begin+255)/256)<<8)+5
    call #3d13
    ld a,1
    ld (disk_mode),a
    jp main
    db #0d
.end:
    assert ramtop-boot.end > 256
    emptytrd "main.trd","AYDIAG"
    savetrd "main.trd","boot.B",boot,boot.end-boot,10
    savetrd "main.trd",&"boot.B",begin,disk_end-begin
    page 0
    savetrd "main.trd","LYRAII8.PT3",#c000,dual_song-#c000  ; trdext3-ok
    savetrd "main.trd","LYRA8MIX.TS",dual_song,saa_song-dual_song  ; trdext3-ok
    savetrd "main.trd","AGAIN.ETC",saa_song,bp_song-saa_song  ; trdext3-ok
    savetrd "main.trd","ENTERTNR.RTT",bp_song,bp_end-bp_song-1  ; trdext3-ok
    org 0
    incbin "res/music/paso.mod"
    assert $ <= 32768
    savetrd "main.trd","PASO.MOD",0,$  ; trdext3-ok
    org 0
    incbin "res/music/toxic.mod"
    assert $ <= 32768
    savetrd "main.trd","TOXIC.MOD",0,$  ; trdext3-ok
    savetrd "main.trd","SIDEWALK.AD4",dac_song,payload_end-dac_song  ; trdext3-ok

    ; Text viewers use the three-letter extension, TR-DOS CAT shows .T.
    org 0
    lua allpass
        dofile("lua/readme.lua")("docs/readme-en.txt")
    endlua
    savetrd "main.trd","READMEEN.TXT",0,$  ; trdext3-ok
    org 0
    lua allpass
        dofile("lua/readme.lua")("docs/readme-ru.txt")
    endlua
    savetrd "main.trd","READMERU.TXT",0,$  ; trdext3-ok

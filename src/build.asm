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
    ; SAVETAP trims zero tails. Preserve terminators even on a cold 128K.
    db #ff
music_tail:
    assert $ <= #10000
    page 4
    org #c000
    incbin "res/music/paso.mod"
    assert $ == #c000+embedded_size
    db #ff
    assert $ <= midi_tail
    org midi_tail
    incbin "res/music/blues2.mid",#4000
    db #ff
    assert $ <= #10000
    page 3
    org #c000
    incbin "res/music/blues2.mid",0,#4000
    page 1
    org #c000
    incbin "build/midi.bin"
midi_end:
    db #ff
    assert $ <= #10000
    page 7
    org #c000
    incbin "build/chips.bin"
synth_end:
    db #ff
    assert $ <= #10000
    page 6
    org #c000
    incbin "build/mod.bin"
disk_end:
    db #ff
    assert (disk_end-begin+255)/256 <= 110
    page 0
    savesna "main.sna",main
    ; Omit the assembler's default BASIC stack and user-defined graphics
    ; from the tape blocks. Keep the SNA's initial system state intact.
    org code_end
    db #ff
    block #c000-$,0
    org music_tail
    block #10000-$,0
    ; SAVETAP skips the system area below #5E00. Program starts at #6000.
    assert begin >= #5e00
    emptytap "main.tap"
    savetap "main.tap",main  ; full snapshot, system variables intentionally omitted

    MACRO NUMBER n
    db "0",#0e,0,0
    dw n
    db 0
    ENDM

ramtop equ #5fb3
; As in midiplayer, TR-DOS leaves the next sector in #5cf4 after boot.B.
    page 6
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
    ; A failed read can advance the TR-DOS cursor. Retry all blocks
    ; from the sector following the BASIC loader, even after a partial read.
    ld de,(#5cf4)
.retry:
    push de
    ld a,#16
    ld hl,begin
    ld b,(disk_end-begin+255)/256
    call .read
    jr nz,.failed
    ld a,#11
    ld b,(midi_end-#c000+255)/256
    call .bank
    jr nz,.failed
    ld a,#17
    ld b,(synth_end-#c000+255)/256
    call .bank
    jr nz,.failed
    pop de
    ld a,1
    ld (disk_mode),a
    jp main

.failed:
    ; Retry from the first block. Draw directly from the 48K ROM font.
    ld de,.message
    ld c,4
.letter:
    ld a,(de)
    inc de
    ld l,a
    ld h,0
    add hl,hl : add hl,hl : add hl,hl
    ld a,h
    add a,#3c
    ld h,a
    ld b,#40
.line:
    ld a,(hl)
    ld (bc),a
    inc hl
    inc b
    bit 3,b
    jr z,.line
    ld b,#58
    ld a,#17
    ld (bc),a
    inc c
    ld a,c
    cp 4+.message_end-.message
    jr c,.letter
.release:
    ld a,#bf
    in a,(#fe)
    rra
    jr nc,.release
.wait:
    ld a,#bf
    in a,(#fe)
    rra
    jr c,.wait
    pop de
    jp .retry
.message:
    db "Disk error ENTER Retry"
.message_end:
.bank:
    ld de,(#5cf4)
    ld hl,#c000
.read:
    ld (#5b5c),a
    push bc
    ld bc,#7ffd
    out (c),a
    pop bc
    include "platform/read_sectors.inc"
    ret
    db #0d
.end:
    assert ramtop-boot.end > 256
    assert boot.end-boot+4 <= 256  ; boot.B and its autostart trailer
    emptytrd "main.trd","AYDIAG"
    savetrd "main.trd","boot.B",boot,boot.end-boot,10
    savetrd "main.trd",&"boot.B",begin,disk_end-begin
    page 1
    savetrd "main.trd",&"boot.B",#c000,midi_end-#c000
    page 7
    savetrd "main.trd",&"boot.B",#c000,synth_end-#c000
    page 0
    savetrd "main.trd","LYRAII8.PT3",#c000,dual_song-#c000  ; trdext3-ok
    savetrd "main.trd","LYRA8MIX.TS",dual_song,saa_song-dual_song  ; trdext3-ok
    savetrd "main.trd","AGAIN.ETC",saa_song,bp_song-saa_song  ; trdext3-ok
    savetrd "main.trd","GRAVITY.RTT",bp_song,bp_end-bp_song-1  ; trdext3-ok
    savetrd "main.trd","PRISM.VGY",vgy_song,sir_song-vgy_song  ; trdext3-ok
    savetrd "main.trd","ORBIT.SIR",sir_song,vg3_song-sir_song  ; trdext3-ok
    savetrd "main.trd","RELAY.VG3",vg3_song,music_end-vg3_song  ; trdext3-ok
    org 0
    incbin "res/music/toccata-no-24-in-d-minor.rtttl"
    assert $ < 16384
    savetrd "main.trd","TOCCATA.RTT",0,$  ; trdext3-ok
    page 4
    savetrd "main.trd","PASO.MOD",#c000,embedded_size  ; trdext3-ok
    org 0
    incbin "res/music/toxic.mod"
    assert $ <= 32768
    savetrd "main.trd","TOXIC.MOD",0,$  ; trdext3-ok
    org 0
    incbin "res/music/blues2.mid"
    assert $ <= 32768
    savetrd "main.trd","BLUES2.MID",0,$  ; trdext3-ok
    org 0
    incbin "res/music/canyon.mid"
    assert $ <= 32768
    savetrd "main.trd","CANYON.MID",0,$  ; trdext3-ok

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

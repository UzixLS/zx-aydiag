disk_mode: db 0
    module playlist
; The catalog and the selected module share the same 16K page.
; Keep a cursor per playlist. Count matching entries in directory order.
positions: db 0,0
count: db 0
name: block 8,0
extension: block 3,0
size: dw 0
second: dw 0
valid: db 0
index: dw 0
requested: dw 0
; Return NZ only on a track switch.
key:
    ld a,(disk_mode)
    or a
    ret z
    ld a,(count)
    cp 2
    jr c,.none
    ld hl,(index)
    ld b,a
    ld a,(var_input_key)
    cp INPUT_KEY_RIGHT
    jr z,.next
    cp INPUT_KEY_LEFT
    jr nz,.none
    ld a,(hl)
    or a
    jr nz,.prev
    ld (hl),b
.prev:
    dec (hl)
    jr .changed
.next:
    inc (hl)
    ld a,(hl)
    cp b
    jr c,.changed
    ld (hl),0
.changed:
    call core.suppress
    call core.refresh
    ld a,1
    or a
    ret
.none:
    xor a
    ret
draw:
    ld a,(disk_mode)
    or a
    ret z
    INK theme.current.cursor
    TEXT 22,1,"O/P Track          SPACE Back"
    INK theme.current.title
    ld a,(count)
    or a
    jr z,.empty
    call show_name
    ld a,(valid)
    or a
    jr z,.bad
    INK theme.current.text
    TEXT 3,15,"              "
    ret
.empty:
    INK theme.current.warning
    TEXT 3,2,"No matching files"
    ret
.bad:
    INK theme.current.error
    TEXT 3,15,"Invalid file"
    ret
text:
    ld a,(de)
    call ui.char
    inc de
    djnz text
    ret
cursor:
    ld hl,positions
    ld de,pt3_ext
    ld a,(ay.active)
    cp 3
    ret nz
    inc hl
    ld de,ts_ext
    ret
; DI and BASIC 48 ROM required. Never read more than 64 sectors.
read:
    ld hl,#c000
read_to:
    ; TR-DOS may enable interrupts between sectors. Its IM1 stub is
    ; inside the disk ROM. Fetching our IM2 handler would page it out.
    di
    im 1
    ld (.buffer+1),hl
    ld c,5
    ld iy,#5c3a
    ld (iy),#ff
    ld a,#c9
    ld (#5cc2),a
    ld a,#83
    ld (#5cc8),a
    xor a
    ld (#5d0f),a
    ld (#5d10),a
    ld (#5c12),a
    ld hl,(#5c3d)
    ld (.err_sp+1),hl
    ld (.stack+1),sp
    ld hl,.error
    push hl
    ld (#5c3d),sp
.buffer:
    ld hl,#c000
    call #3d13
    di
    ld a,(#5d0f)
    jr .done
.error:
    di
    ld a,#ff
    ld (#5c3a),a
.done:
.stack:
    ld sp,0
.err_sp:
    ld hl,0
    ld (#5c3d),hl
    or a
    ld a,high vectors
    ld i,a
    im 2
    ret

; Read the first sector for a filter without overwriting the directory
; at #C000..#C7FF. TR-DOS may destroy both the cursor and the loop count.
preview equ #c800
peek:
    push bc
    push ix
    ld d,(ix+15) : ld e,(ix+14)
    ld b,1
    ld hl,preview
    call read_to
    pop ix
    pop bc
    ret

; Filters receive IX = entry, A = nonzero sector count, DE = extension.
; Preserve BC, DE, IX and return Z to include this file in the list.
single_page:
    cp 65
    jp c,matches
    or a
    ret
load:
    ld bc,single_page
filtered:
    ld (.filter+1),bc
    ld (index),hl
    ld (requested),de
    ld hl,key
    ld (core.on_done),hl
.reload:
    di
    xor a
    ld (valid),a
    ld (count),a
    ld de,0
    ld b,8
    call read
    jp nz,exit_load
    ld hl,(index)
    ld de,(requested)
    ld c,(hl)
    push hl
    ld ix,#c000
    ld b,128
    ld hl,0
    push hl
.loop:
    ld a,(ix)
    cp 2                       ; free and deleted entries
    jr c,.skip
    ld a,(ix+13)
    or a
    jr z,.skip
.filter:
    call single_page
    jr nz,.skip
    ld a,(count)
    cp c
    jr nz,.more
    pop hl
    push ix
.more:
    inc a
    ld (count),a
.skip:
    push de
    ld de,16
    add ix,de
    pop de
    djnz .loop
    pop ix
    pop hl
    ld a,(count)
    or a
    jp z,exit_load
    cp c
    jr z,.wrap
    jr nc,.file
.wrap:
    ld (hl),0
    jp .reload
.file:
    push ix : pop hl
    ld de,name
    ld bc,11
    ldir
    ld l,(ix+11)
    ld h,(ix+12)
    ld (size),hl
    ld a,l
    or a
    ld a,h
    jr z,.aligned
    inc a
.aligned:
    cp 129                      ; keep the MOD player in bank 6 intact
    jp nc,exit_load
    cp (ix+13)
    jp nz,exit_load
    ld b,a
    ld e,(ix+14)
    ld d,(ix+15)
    xor a
    ld (bank),a
.chunk:
    ld a,b
    cp 65
    jr c,.last
    sub 64
    push af
    push de
    ld b,64
    call read
    pop de
    jr nz,.failed
    inc d : inc d : inc d : inc d
    call next_bank
    pop af
    ld b,a
    jr .chunk
.failed:
    pop af
    call home
    jp exit_load
.last:
    call read
    push af
    call home
    pop af
    jp nz,exit_load
    ld a,1
    ld (valid),a
    jp exit_load
; File data occupies banks 0/4 only. Index 2 selects the MOD player.
bank: db 0
banks: db #10,#14,#16
home:
    ld a,(bank)
    or a
    ret z
    xor a
    jr page_in
next_bank:
    ld a,(bank)
    inc a
page_in:
    ld (bank),a
    ld b,0 : ld c,a
    ld hl,banks
    add hl,bc
    ld a,(hl)
    ld (#5b5c),a
    ld bc,#7ffd
    out (c),a
    ret
pt3:
    call cursor
    call load
    ld a,(valid)
    or a
    ret z
    xor a
    ld (valid),a
    ld de,(size)
    ld a,(ay.active)
    cp 3
    ld ix,#c000
    jr nz,.single
    ld hl,#c000-16
    add hl,de
    push hl : pop iy
    ld hl,420
    or a
    sbc hl,de
    jr nc,exit_load
    ld hl,signature
    push iy : pop de
    ld b,16
.tag:
    ld a,(hl)
    or a
    jr z,.any
    ex de,hl
    cp (hl)
    ex de,hl
    jr nz,exit_load
.any:
    inc hl : inc de
    djnz .tag
    ld e,(iy+4) : ld d,(iy+5)
    ld hl,(size)
    or a
    sbc hl,de
    jr c,exit_load
    call header
    jr nc,exit_load
    add ix,de
    ld (second),ix
    ld e,(iy+10) : ld d,(iy+11)
    push ix : pop hl
    add hl,de
    push iy : pop bc
    or a
    sbc hl,bc
    jr nz,exit_load
.single:
    call header
    jr nc,exit_load
    ld a,1
    ld (valid),a
exit_load:
    ld iy,#5c3a
    ei
    ret
; Both Pro Tracker 3 and Vortex Tracker II headers share this layout.
; Carry set if the position list, loop point and pattern table fit.
header:
    ld a,d
    cp #41
    jr nc,.bad
    ld hl,201
    or a
    sbc hl,de
    ret nc
    ld a,(ix+100)
    or a
    ret z
    ld a,(ix+101)
    ld l,a : ld h,0
    ld bc,201
    add hl,bc
    or a
    sbc hl,de
    jr nc,.bad
    ld a,(ix+102)
    cp (ix+101)
    jr nc,.bad
    ld l,(ix+103) : ld h,(ix+104)
    ld a,h
    cp #40
    jr nc,.bad
    or a
    jr nz,.table
    ld a,l
    cp 202
    jr c,.bad
.table:
    inc hl : inc hl : inc hl : inc hl : inc hl
    or a
    sbc hl,de
    ret
.bad:
    or a
    ret
signature: db "PT3!",0,0,"PT3!",0,0,"02TS"
    endmodule

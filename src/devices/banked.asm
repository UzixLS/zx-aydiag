; Resident entry points. Descriptors may refer to banked menus, but their
; names, disk filters and playlist cursors must be visible from page 0.
    module banked
fm: db "Turbo Sound FM",0
gs: db "General Sound",0
sid: db "SID",0
opl: db "OPL3",0
ym:
    xor a
    jr select
mos:
    ld a,1
    jr select
yamaha:
    ld a,2
select:
    ld (device),a
    call enter
    jp chip.restore
leave:
    call chip.save
    jp playlist.home
enter:
    ld a,4
    jp playlist.page_in
device: db 0
tracks: db 0,0,0,0
formats: db "vgysirvg3mod"
; A = stream type, 3 for a native GS module.
load:
    push af
    call playlist.home
    pop af
    push af
    ld c,a : ld b,0
    ld hl,formats
    add hl,bc : add hl,bc : add hl,bc
    ex de,hl
    ld hl,tracks
    add hl,bc
    ld bc,playlist.matches
    call playlist.filtered
    pop af
    cp 3
    jp z,midi_io.enter
    jr enter

; H = high byte of absolute file offset within pages 0/4 (standalone
; music starts at a page-relative offset). Copy one aligned cache line.
cache equ pt3.second
    assert low cache == 0
refill:
    ld a,(playlist.bank)
    push af
    ld a,h
    rlca : rlca
    and 1
    push hl
    call playlist.page_in
    pop hl
    set 6,h : set 7,h
    ld l,0
    ld de,cache
    ld bc,256
    ldir
    pop af
    jp playlist.page_in
    endmodule

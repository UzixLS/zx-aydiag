; Resident bridge. TRD uses banks 0/4. The built-in MOD uses bank 4. The player
; runs in uncontended bank 6, including sample data and gain tables.
    module mod_io
scratch equ pt3.second
    assert scratch+256 <= main
working:
    ld a,2
    jp playlist.page_in

; Copy BC bytes from file offset HL to DE.
; Split at 256-byte boundaries, including the 16K bank boundary.
; Return advanced HL and DE with the working bank visible again.
copy:
    ld a,b
    or c
    ret z
    ld a,(disk_mode)
    or a
    ld a,1
    jr z,.page
    ld a,h
    rlca : rlca
    and 1
.page:
    push hl
    push bc
    call playlist.page_in
    pop bc
    pop hl
    ld (destination),de
    push hl
    xor a
    sub l
    ld e,a : ld d,0
    jr nz,.partial
    inc d                     ; 256 bytes on a page boundary
.partial:
    ld h,b : ld l,c
    or a
    sbc hl,de
    jr nc,.chunk
    ld d,b : ld e,c
    ld hl,0
.chunk:
    ld b,d : ld c,e
    ex (sp),hl                ; HL = file offset, stack = remaining
    push hl
    add hl,bc
    ex (sp),hl
    set 6,h : set 7,h
    ld de,scratch
    push bc
    ldir
    call working
    pop bc
    ld de,(destination)
    ld hl,scratch
    ldir
    pop hl
    pop bc
    jr copy
destination: dw 0
    endmodule

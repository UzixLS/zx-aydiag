    module check
; One bounded unit of work per frame. Results live until the next init.
passes: dw 0
errors: dw 0
badpass: dw 0
badchip: db 0
badreg: db 0
expected: db 0
actual: db 0
delta: db 0
results: block 28,0            ; 0 untested, 1 OK, 2 fail
badphase: db 0
phase: db 0                     ; 1 config / 2 bits / 3 addresses / 4 banks
bus_fixed equ 5
bus_random equ 6
reg: db 0
mask: db 0
seen: db 0
init:
    call clear
    ld a,(core.kind)
    cp 4
    ld a,(ay.mode)
    jr nz,.probe
    ld a,2
.probe:
    call ay.probe_as
    ; A selector that disappears during a run must still be exercised.
    ld a,(core.again)
    or a
    ld a,(ay.active)
    jr z,.save
    ld hl,seen
    or (hl)
    ld (ay.active),a
.save:
    ld (seen),a
    ; A failed echo on a confirmed chip is diagnostic, even if the
    ; register responds on retry. With no chip, report the first failure.
    ld b,a
    ld a,1
    ld (phase),a
    ld a,b
    cp 2
    jr z,.second
    xor a
    ld ix,ay.primary
    call probe_error
.second:
    bit 1,b
    jr z,.models
    ld a,1
    ld ix,ay.secondary
    call probe_error
.models:
    call model.identify
    ld a,(core.kind)
    or a
    jr nz,.begin
    inc a
.begin:
    ld (phase),a
    jr reset
probe_error:
    ld d,(ix+ay.probe_t.reg)
    bit 7,d
    ret nz
    call ay.select
    ld e,(ix+ay.probe_t.expect)
    ld a,(ix+ay.probe_t.actual)
    jp observe_raw
clear:
    ld a,(core.again)
    or a
    ret nz
    call report.erase
    xor a
    ld hl,passes
    ld de,passes+1
    ld bc,phase-passes-1
    ld (hl),a
    ldir
    ld (report.painted),a
    ret
reset:
    xor a
    ld (reg),a
    jp ay.first

step:
    ld a,(phase)
    cp 1
    jr nz,.register
    ld a,(ay.active)
    cp 3
    jp nz,next_phase
    ; Check for asymmetric coupling even when both selectors echo.
    ld d,0
    ld a,#ff
    ld (mask),a
    ld hl,banks
    call ay.preserve_pair
    jp next_phase
.register:
    ld a,(ay.active)
    or a
    jp z,done
.work:
    ld a,(reg)
    ld d,a
    call ay.mask_for
    ld (mask),a
    ld a,(phase)
    cp 2
    jr nz,.other
    call bits
    jr .done
.other:
    cp 3
    jr nz,.pair
    call addresses
    jr .done
.pair:
    call banks
.done:
    call ay.mute
    ld hl,reg
    inc (hl)
    ld a,(hl)
    cp 14
    jp nz,core.refresh
    ld a,(phase)
    cp 4
    jr z,next_phase
    ld a,(ay.active)
    cp 3
    jr nz,next_phase
    ld a,(ay.chip)
    or a
    jr nz,next_phase
    inc a
    call ay.select
    xor a
    ld (reg),a
    jp core.refresh

next_phase:
    ld a,(core.kind)
    or a
    jr nz,done
    ld a,(ay.active)
    or a
    jr z,done
    ld hl,phase
    ld a,(hl)
    inc a
    cp 4
    jr c,.continue
    jr nz,done
    ld a,(ay.active)
    cp 3
    jr nz,done
.continue:
    inc (hl)
    call reset
    jp core.refresh
done:
    ld hl,(passes)
    call increment
    ld (passes),hl
    jp core.finish

increment:
    inc hl
    ld a,h
    or l
    ret nz
    dec hl
    ret

bits:
    ld hl,patterns
    ld b,patterns_end-patterns
.loop:
    ld a,(mask)
    and (hl)
    ld e,a
    call ay.put
    call compare
    inc hl
    djnz .loop
    ret
patterns:
    db 0,#ff,#55,#aa,1,2,4,8,16,32,64,128
    db #fe,#fd,#fb,#f7,#ef,#df,#bf,#7f
patterns_end:

; Clear all registers, change just one and read every neighbour.
addresses:
    ld d,0
.clear:
    xor a
    call ay.put
    inc d
    ld a,d
    cp 14
    jr nz,.clear
    ld a,(reg)
    ld d,a
    ld a,(mask)
    call ay.put
    ld d,0
.read:
    ld e,0
    ld a,(reg)
    cp d
    jr nz,.verify
    ld a,(mask)
    ld e,a
.verify:
    call compare
    inc d
    ld a,d
    cp 14
    jr nz,.read
    ret

; Complementary values, both orders. Verify the untouched bank after each.
banks:
    ld b,2
.round:
    ld a,b
    and 1
    call ay.select
    ld a,(mask)
    and #55
    ld e,a
    call ay.put
    ld a,(ay.chip)
    xor 1
    call ay.select
    ld a,(mask)
    and #aa
    call ay.put
    push de
    ld a,(mask)
    and #aa
    ld e,a
    call compare
    pop de
    ld a,(ay.chip)
    xor 1
    call ay.select
    call compare
    call ay.mute
    ld a,(ay.chip)
    xor 1
    call ay.select
    call ay.mute
    djnz .round
    ret

; D = register, E = expected. Keep first mismatch and accumulate failures.
compare:
    call ay.get
observe:
    push hl
    push bc
    ld c,a
    call ay.mask_for
    and c
    jr compare_bits
observe_raw:
    push hl
    push bc
compare_bits:
    push af
    ld hl,results
    ld a,(ay.chip)
    or a
    jr z,.base
    ld bc,14
    add hl,bc
.base:
    ld b,0 : ld c,d
    add hl,bc
    pop af
    ld c,a
    xor e
    jr nz,.failed
    ld a,(hl)
    or a
    jr nz,.exit
    inc (hl)
    jr .exit
.failed:
    ld (hl),2
    ld b,a
    ld hl,(errors)
    ld a,h
    or l
    jr nz,.count
    push hl
    ld hl,(passes)
    call increment
    ld (badpass),hl
    pop hl
    ld a,(phase)
    ld (badphase),a
    ld a,(ay.chip)
    inc a
    ld (badchip),a
    ld a,d
    ld (badreg),a
    ld a,e
    ld (expected),a
    ld a,c
    ld (actual),a
    ld a,b
    ld (delta),a
.count:
    call increment
    ld (errors),hl
.exit:
    pop bc
    pop hl
    ret
    endmodule

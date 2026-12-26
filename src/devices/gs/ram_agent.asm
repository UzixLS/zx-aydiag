; Stackless, position-independent GS code. Run from #5000 while testing
; the banks, then from the tested lower half of page 1 for #4000-#7FFF.
image:
    disp #5000
agent:
    di
    xor a
    out (6),a : out (7),a : out (8),a : out (9),a
    jr .wait

; #10/#11 move to page 1 / back to fixed RAM. Enter the copy only
; after comparing it with the original. Neither range touches the DAC.
.move:
    ld hl,agent
    ld de,#8000
    bit 0,b
    jr z,.copy
    ex de,hl
.copy:
    ld bc,length
    ldir
    ld l,b : ld e,b
    ld b,length
.compare:
    ld a,(de)
    cp (hl)
    jr nz,.bad_copy
    inc l : inc e
    djnz .compare
    ld h,d
    ld l,low .ok
    jp (hl)
.bad_copy:
    ld a,#ef
    jr .reply

.wait:
    exx
    ld hl,0
    ld b,12
.poll:
    in a,(4)
    rra
    jr c,.command
    dec hl
    ld a,h
    or l
    jr nz,.poll
    djnz .poll
.reset:
    in a,(2)
    out (5),a
    jp 0

; Bad paging or A14 can mirror fixed RAM into either bank half.
; Probe #9100 or #D100 against #5100 before each banked fill.
.protect:
    and #c0
    cp #40
    jr z,.block
    add a,high (agent+#100-#4000)
    ld h,a
    ld l,0
    ld a,(agent+#100)
    cpl
    ld (hl),a
    ld hl,agent+#100
.probe:
    cp (hl)
    jr nz,.block
    ld a,#ed
    jr .reply

; After a mismatch, four #20 requests return address (MSB first),
; expected and actual. Keep the registers intact while waiting.
.detail:
    ld a,h
    ld h,l : ld l,d : ld d,e
    jr .reply
.ok:
    ld a,#a5
.reply:
    out (3),a
    out (5),a
    jr .wait
.command:
    exx
    in a,(1)
    cp #f3
    jr z,.reset
    cp #5a
    jr z,.ok
    cp #20
    jr z,.detail
    ld b,a
    in a,(2)
    out (0),a
    ld d,a
    ld a,b
    cp #40
    jr c,.move
    bit 0,b
    jr z,.protect

; Data = page. Command bits 7..6 select a 16 KiB block, 3..1 the
; pattern, and bit 0 selects readback. All 256 bytes of each row
; use (L AND E) XOR C. D holds the constant or page number.
.block:
    ld a,b
    and #c0
    ld h,a
    ld l,0
    ld e,l
    ld a,b
    and #0e
    cp 8
    jr z,.row
    ld d,0
    cp 12
    jr nz,.fixed
    dec e
    jr .row
.fixed:
    or a
    jr z,.row
    ld d,#ff
    cp 2
    jr z,.row
    ld d,#55
    cp 4
    jr z,.row
    ld d,#aa
.row:
    ld c,d
    ld a,b
    and #0e
    cp 10
    jr nz,.mode
    ld c,h
.mode:
    bit 0,b
    jr nz,.read
.write:
    ld a,l
    and e
    xor c
    ld (hl),a
    inc l
    jr nz,.write
    jr .next
.read:
    ld a,l
    and e
    xor c
    ld ixl,a
    ld a,(hl)
    cp ixl
    jr nz,.mismatch
    inc l
    jr nz,.read
.next:
    inc h
    ld a,h
    and #3f
    jr nz,.row
    jr .ok
.mismatch:
    ld e,a
    ld d,ixl
    ld a,#ee
    jr .reply
    ent
length equ $-image
    assert length < 256 && agent == link.agent

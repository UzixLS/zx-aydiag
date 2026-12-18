    module report
; Only changed counters, status cells and phase labels touch screen RAM.
; Reset just the result area when manually rerunning a completed test.
erase:
    ld a,(painted)
    or a
    ret z
    INK theme.current.text
    ld h,15
.row:
    ld l,2
    ld b,28
.space:
    ld a,' '
    call ui.char
    djnz .space
    inc h
    ld a,h
    cp 21
    jr c,.row
    ret
painted: db 0
last_phase: db 0
last_types: dw 0
last_hardware: db 0
last_errors: dw 0
last_passes: dw 0
cells: block 28,0
draw:
    ld a,(painted)
    or a
    jp nz,update
    inc a
    ld (painted),a
    ld hl,cells
    ld de,cells+1
    ld (hl),#ff
    ld bc,27
    ldir
    ld a,#ff
    ld (last_hardware),a
    ld (last_types),a
    xor a
    ld (last_phase),a
    INK theme.current.text
    TEXT 4,2,"Detected"
    TEXT 5,2,"Stage"
    INK theme.current.title
    TEXT 7,2,"PSG  Family    0123456789ABCD"
    INK theme.current.text
    TEXT 8,2,"PSG1"
    TEXT 9,2,"PSG2"
    TEXT 11,2,"+ Pass   ! Fail   - Untested"
    call counters
    ; A configuration error can already exist before the first frame.
    ld a,(check.badchip)
    or a
    call nz,failure
update:
    ld hl,(last_types)
    ld de,(model.types)
    or a
    sbc hl,de
    jr z,.hardware
    ld (last_types),de
    INK theme.current.value
    ATXY 8,7
    ld a,(model.types)
    ld de,families
    call ui.choice
    ATXY 9,7
    ld a,(model.types+1)
    ld de,families
    call ui.choice
.hardware:
    ld a,(ay.detected)
    ld b,a
    ld a,(ay.shared)
    or a
    ld a,b
    jr z,.name
    ld a,4
.name:
    ld hl,last_hardware
    cp (hl)
    jr z,.phase
    ld (hl),a
    ld de,hardware
    ATXY 4,13
    INK theme.current.value
    call ui.choice
.phase:
    ld a,(check.phase)
    ld hl,last_phase
    cp (hl)
    jr z,.cells
    ld (hl),a
    ld de,stages
    ATXY 5,13
    INK theme.current.value
    call ui.choice
.cells:
    ld ix,cells
    ld de,check.results
    ATXY 8,17
    call row
    ATXY 9,17
    call row
; Shared by the register and bus reports. Paint the first failure only once.
progress:
    ld hl,(check.passes)
    ld de,(last_passes)
    or a
    sbc hl,de
    call nz,passes
    ld hl,(check.errors)
    ld de,(last_errors)
    or a
    sbc hl,de
    jr z,.status
    call errors
    ld a,d
    or e
    ret nz
    jp failure
.status:
    ld a,(check.badchip)
    or a
    ret nz
    ld a,(core.finished)
    or a
    ret z
    ld a,(core.kind)
    cp 1
    call z,signature
    ld a,(core.repeat)
    or a
    ret nz
    ld a,(ay.detected)
    or a
    ret z
    cp 3
    jr z,passed
    ld a,(ay.scope)
    cp 1
    jr z,passed
    ld a,(ay.shared)
    or a
    jr nz,passed
    INK theme.current.warning
    TEXT 17,2,"Only one selector responds"
passed:
    INK theme.current.success
    TEXT 15,2,"PASS"
    ret
counters:
    INK theme.current.text
    TEXT 13,2,"Passes         Errors"
    call passes
errors:
    push de
    ld de,(check.errors)
    ld (last_errors),de
    ld a,d
    or e
    jr z,.good
    INK theme.current.error
.good:
    ATXY 13,24
    call ui.decimal
    pop de
    ret
passes:
    INK theme.current.text
    ld de,(check.passes)
    ld (last_passes),de
    ATXY 13,9
    jp ui.decimal
failure:
    ld a,(core.kind)
    cp 1
    call z,erase
    INK theme.current.error
    TEXT 15,2,"FIRST ERROR"
    INK theme.current.text
    TEXT 15,16,"Pass"
    ld de,(check.badpass)
    ATXY 15,21
    call ui.number
    TEXT 16,2,"PSG"
    ld a,(check.badchip)
    call ui.nibble
    TEXT 16,16,"Register #"
    ld a,(check.badreg)
    call ui.hex
    TEXT 18,2,"EXP    READ    XOR"
    INK theme.current.value
    ATXY 19,2
    ld a,(check.expected)
    call ui.hex
    ATXY 19,9
    ld a,(check.actual)
    call ui.hex
    ATXY 19,17
    ld a,(check.delta)
    call ui.hex
    ld a,(check.badphase)
    cp check.bus_fixed
    jr c,.digital
    ATXY 16,8
    ld de,stages
    jp ui.choice
.digital:
    ld a,(ay.detected)
    or a
    ret nz
    INK theme.current.warning
    TEXT 20,2,"Try Data bus test"
    ret
row:
    ld b,14
.loop:
    ld a,(de)
    inc de
    cp (ix)
    jr z,.skip
    ld (ix),a
    or a
    jr z,.blank
    dec a
    jr nz,.bad
    INK theme.current.success
    ld a,'+'
    jr .print
.bad:
    INK theme.current.error
    ld a,'!'
    jr .print
.blank:
    INK theme.current.text
    ld a,'-'
.print:
    call ui.char
    dec l
.skip:
    inc l
    inc ix
    djnz .loop
    ret
; Configuration shows raw evidence for both selectors. The second byte
; in each R1 pair follows a change of address.
signature:
    INK theme.current.title
    TEXT 18,2,"  RA R1=1F R1=FF #15 Hint"
    ld ix,model.first
    ATXY 19,2
    ld a,'1'
    call sample
    ld ix,model.second
    ATXY 20,2
    ld a,'2'
sample:
    INK theme.current.value
    call ui.char
    inc l
    ld a,(ix+model.sample_t.family)
    or a
    jr z,.none
    cp 3
    jr z,.none
    ld a,(ix+model.sample_t.level)
    call ui.hex
    inc l
    ld a,(ix+model.sample_t.coarse)
    call ui.hex
    ld a,'/'
    call ui.char
    ld a,(ix+model.sample_t.coarse+1)
    call ui.hex
    inc l
    ld a,(ix+model.sample_t.ones)
    call ui.hex
    ld a,'/'
    call ui.char
    ld a,(ix+model.sample_t.ones+1)
    call ui.hex
    inc l
    ld a,(ix+model.sample_t.outside)
    call ui.hex
    inc l
    ld de,hints
    ld a,(ix+model.sample_t.hint)
    jp ui.choice
.none:
    call ui.literal
    db "-- --/-- --/-- --         ",0
    ret
hints: dw blank,kc,avr
blank: db "        ",0
kc: db "KC89C72?",0
avr: db "AVR-AY? ",0
families: dw absent,gi,ym,unknown,enhanced
absent: db "-        ",0
gi: db "AY-3-891x",0
ym: db "YM2149   ",0
unknown: db "UNKNOWN  ",0
enhanced: db "AY8930   ",0
hardware: dw none,first,second,both,single
none: db "NO READBACK     ",0
first: db "PSG 1 ONLY      ",0
second: db "PSG 2 ONLY      ",0
both: db "TWO SELECTORS   ",0
single: db "SINGLE / SHARED ",0
stages: dw cfg,cfg,read,address,pair,fixed,random
fixed: db "FIXED ",0
random: db "RANDOM",0
cfg: db "CONFIGURATION",0
read: db "REGISTER BITS",0
address: db "ADDRESSES    ",0
pair: db "TURBOSOUND   ",0
    endmodule

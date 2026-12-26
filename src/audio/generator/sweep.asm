; A nested page of the active signal generator. All frequencies are in
; Hz. The sweep owns no generator settings. It borrows the current route.
    module sweep
; HL points at the selected generator's sweep_t descriptor.
open:
    ld (driver),hl
    ld a,(fields.index)
    ld (parent_row),a
    push hl : pop ix
    ld a,(ix+sweep_t.minimum)
    ld (low_hz),a
    ld l,(ix+sweep_t.maximum)
    ld h,(ix+sweep_t.maximum+1)
    ld (params+field_t.max),hl
    ld (params+field_t+field_t.max),hl
    ld l,(ix+sweep_t.first)
    ld h,(ix+sweep_t.first+1)
    ld (from),hl
    ld l,(ix+sweep_t.last)
    ld h,(ix+sweep_t.last+1)
    ld (to),hl
    xor a
    ld (running),a
    ld (painted),a
    ld hl,panel
    jp core.child

init:
    ld a,(running)
    or a
    jp nz,start
    ld hl,params
    ld a,6
    jp fields.init

step:
    ld a,(running)
    or a
    jp nz,advance
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,start
    call fields.key
    ret nc
    call core.refresh
    ld a,(fields.index)
    cp 2
    jr z,.variant
    ld l,(ix+field_t.addr)
    ld h,(ix+field_t.addr+1)
    cp 5
    ret z
    cp 2
    ld a,1
    jr nc,.min
    ld a,(low_hz)
.min:
    inc hl
    ld b,a
    ld a,(hl)
    or a
    ret nz
    dec hl
    ld a,(hl)
    cp b
    ret nc
    ld (hl),b
    ret
.variant:
    ld a,(spacing)
    ld hl,variants
    ld de,field_t
    or a
    jr z,.copy
    add hl,de
    dec a
    jr z,.copy
    add hl,de
.copy:
    ld de,amount
    ld bc,field_t
    ldir
    ld a,#ff
    ld (fields.previous),a
    ret

; A transport-backed driver can report an error during shutdown.
failure: dw 0
finish:
    call core.stop
    ld hl,(failure)
    ld a,h
    or l
    jp nz,core.failed
    jp core.completed

start:
    ld hl,0
    ld (failure),hl
    call core.suppress
    ld a,1
    ld (running),a
    xor a
    ld (hold),a
    ld hl,(from)
    ld (nominal),hl
    ld de,(to)
    or a
    ex de,hl
    sbc hl,de
    adc a,0
    ld (reverse),a
    ld ix,(driver)
    ld l,(ix+sweep_t.prepare)
    ld h,(ix+sweep_t.prepare+1)
    call core.invoke
    ld a,(core.finished)
    or a
    ret nz
    jp apply

advance:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jr z,.toggle
    cp INPUT_KEY_LEFT
    jr z,.manual
    cp INPUT_KEY_RIGHT
    jr z,.manual
    ld a,(hold)
    or a
    ret nz
    ld ix,(driver)
    bit 0,(ix+sweep_t.soft)
    jr z,.hardware
    ld a,(synth.elapsed)
    or a
    ret z
    jr .auto
.hardware:
    ld hl,left
    dec (hl)
    ret nz
.auto:
    ld hl,(nominal)
    ld de,(to)
    or a
    sbc hl,de
    jp z,finish
    ld a,INPUT_KEY_RIGHT
.manual:
    dec a
    ld de,(to)
    jr z,.move
    ld de,(from)
.move:
    ld hl,reverse
    xor (hl)
    ld (go_down),a
    push de
    call next
    pop de
    push hl
    or a
    sbc hl,de
    pop hl
    ld a,(go_down)
    adc a,0
    cp 1
    jr z,.save
    ex de,hl
.save:
    ld (nominal),hl
    jp apply
.toggle:
    call core.suppress
    xor a
    ld (painted),a
    ld a,(hold)
    xor 1
    ld (hold),a
    jp apply

; Return the next frequency in HL. The caller clips to the chosen end.
next:
    ld a,(spacing)
    or a
    jr z,standard_step
    ld de,(increment)
    dec a
    jr z,.add
    ; Geometric progression by (100+p)/100 or its reciprocal.
    ld de,(nominal)
    ld a,(percent)
    call multiply
    ld de,100
    ld a,(go_down)
    or a
    jr z,.divide
    ld a,(percent)
    add a,e
    ld e,a
.divide:
    call math.divide
    ld a,h
    or l
    jr nz,.nonzero
    inc l
.nonzero:
    ex de,hl
.add:
    ld hl,(nominal)
    ld a,(go_down)
    or a
    jr nz,.sub
    add hl,de
    ret
.sub:
    sbc hl,de
    ret nc
    ld hl,0
    ret

standard_step:
    ld hl,freq
    ld de,2
    ld a,(go_down)
    or a
    jr z,.up
    ld hl,freq+54
    ld de,-2
.up:
    ld a,(skip)
    ld c,a : ld b,28
.loop:
    push hl
    push de
    ld e,(hl) : inc hl : ld d,(hl)
    ld hl,(nominal)
    ld a,(go_down)
    or a
    jr nz,.compare
    ex de,hl
.compare:
    or a
    sbc hl,de
    pop de
    pop hl
    jr c,.more
    jr z,.more
    dec c
    jr z,.load
.more:
    add hl,de
    djnz .loop
    ld a,(go_down)
    dec a
    ld h,a : ld l,a
    ret
.load:
    ld a,(hl) : inc hl : ld h,(hl) : ld l,a
    ret

; Return unsigned DE * A in HL:BC. A is nonzero.
multiply:
    ld b,a : ld c,0
    ld hl,0
.mul:
    add hl,de
    jr nc,.skip
    inc c
.skip:
    djnz .mul
    push hl
    ld h,b : ld l,c
    pop bc
    ret

apply:
    call core.refresh
    ld a,(dwell)
    ld (left),a
    ld ix,(driver)
    ld l,(ix+sweep_t.play)
    ld h,(ix+sweep_t.play+1)
    jp (hl)

dds:
    ld hl,(nominal)
    call synth.tune
    ld hl,(synth.actual)
    ld (actual),hl
    ld hl,0
    ld a,(hold)
    or a
    jr nz,.save
    ld de,(synth.rate)
    ld a,(dwell)
    call multiply
    ld de,50
    call math.divide
.save:
    ld (synth.duration),hl
    jp synth.start

stop:
    ld a,(parent_row)
    ld (fields.resume_index),a
    ld ix,(driver)
    ld hl,(from)
    ld (ix+sweep_t.first),l
    ld (ix+sweep_t.first+1),h
    ld hl,(to)
    ld (ix+sweep_t.last),l
    ld (ix+sweep_t.last+1),h
    ld a,(running)
    or a
    ret z
    ld l,(ix+sweep_t.stop)
    ld h,(ix+sweep_t.stop+1)
    jp (hl)
draw:
    ld a,(core.finished)
    cp core.blocked
    jr nz,.normal
    xor a
    call fields.status
    INK theme.current.text
    TEXT 23,1,"                            "
    INK theme.current.error
    ATXY 19,2
    ld de,(failure)
    jp ui.print
.normal:
    ld a,(running)
    or a
    jr nz,.active
    call fields.draw
    INK theme.current.text
    TEXT 13,2,"Dwell ms"
    ATXY 15,2
    ld a,(spacing)
    ld de,help
    call ui.choice
    ld hl,(dwell)
    add hl,hl
    add hl,hl
    ld d,h : ld e,l
    add hl,hl
    add hl,hl
    add hl,de
    ex de,hl
    INK theme.current.value
    ATXY 13,18
    call ui.number
    INK theme.current.cursor
    TEXT 22,1,"ENTER Start         SPACE Back"
    xor a
    jp fields.status
.active:
    ld a,(core.finished)
    or a
    jp nz,.done
    ld a,(painted)
    or a
    jp nz,.values
    inc a
    ld (painted),a
    INK theme.current.text
    TEXT 17,2,"Nominal Hz"
    TEXT 18,2,"Calculated Hz"
    INK theme.current.cursor
    TEXT 22,1,"ENTER Hold/Run      SPACE Back"
    INK theme.current.text
    TEXT 23,1,"O/P Step                 "
    ld a,(hold)
    or a
    jr nz,.held
    inc a
    call fields.status
    jr .values
.held:
    INK theme.current.warning
    TEXT 20,2," HOLD    "
.values:
    INK theme.current.value
    ATXY 17,18
    ld de,(nominal)
    call ui.number
    ATXY 18,18
    ld de,(actual)
    jp ui.number
.done:
    xor a
    ld (painted),a
    INK theme.current.text
    TEXT 23,1,"        "
    INK theme.current.success
    TEXT 20,2," DONE    "
    ret
    endmodule

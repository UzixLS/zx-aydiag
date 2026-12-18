    module mid_song
previous: db 0
fraction: db 0
seconds: db 0
minutes: dw 0
init:
    xor a
    ld (midi_port.error),a
    ld (smf.exclusive),a
    ld (fraction),a
    ld (seconds),a
    ld hl,0
    ld (minutes),hl
    ld a,(disk_mode)
    or a
    jr z,.embedded
    call midi_io.load
    ld a,(playlist.valid)
    or a
    jp z,core.unavailable
    ld hl,(playlist.size)
    jr .prepare
.embedded:
    ld a,1
    ld (playlist.valid),a
    ld hl,midi_size
.prepare:
    ld de,midi_tx.message
    ld bc,midi_port.put
    call smf.init
    jr c,invalid
    call midi_tx.open
    jp c,core.unavailable
    call midi_tx.reset
    jp midi.check

stop:
    ld a,(smf.exclusive)
    or a
    jr z,.release
    xor a
    ld (smf.exclusive),a
    ld a,#f7
    call midi_port.put
.release:
    jp midi.stop
invalid:
    xor a
    ld (playlist.valid),a
    jp core.unavailable

step:
    ; playlist.key advances its cursor before the current song is stopped.
    ; If release fails, keep the displayed track selected for manual retry.
    ld a,(midi_io.track)
    push af
    call playlist.key
    jr z,.play
    call stop
    jr nz,.failed
    pop af
    jp init
.failed:
    pop af
    ld (midi_io.track),a
    jp core.failed
.play:
    pop af
    ld a,(frames)
    ld hl,previous
    ld b,a
    sub (hl)
    ld (hl),b
    push af
    call smf.step
    jr c,.bad
    pop af
    call clock
    ld a,(midi_port.error)
    or a
    jp nz,core.unavailable
    ld a,(smf.done)
    or a
    jp nz,midi.finish
    ld a,(smf.tempo_changed)
    or a
    call nz,show_bpm
    ld a,(smf.title_changed)
    or a
    call nz,show_title
    ld a,(smf.due+6)
    or a
    ret m
    ld a,(fraction)
    and 1
    ret nz
    jp midi_view.update
.bad:
    pop af
    jr invalid

show_title:
    xor a
    ld (smf.title_changed),a
    INK theme.current.title
    ATXY 8,2
    ld de,smf.title
    jp ui.print

clock:
    ld hl,fraction
    add a,(hl)
    ld (hl),a
    cp 50
    ret c
    sub 50
    ld (hl),a
    ld hl,seconds
    inc (hl)
    ld a,(hl)
    cp 60
    jr nz,show_time
    ld (hl),0
    ld hl,(minutes)
    inc hl
    ld (minutes),hl
show_time:
    INK theme.current.value
    ATXY 6,2
    ld de,(minutes)
    ld a,d
    or a
    jr nz,.long
    ld a,e
    cp 100
    jr nc,.long
    call two_digits
    jr .colon
.long:
    call ui.decimal
.colon:
    ld a,':'
    call ui.char
    ld a,(seconds)
two_digits:
    ld b,'0'
.tens:
    cp 10
    jr c,.units
    sub 10
    inc b
    jr .tens
.units:
    push af
    ld a,b
    call ui.char
    pop af
    add a,'0'
    jp ui.char

; Round 60,000,000 / microseconds per quarter note. Cap the readout
; only. The sequencer still uses the entire 24-bit tempo range.
show_bpm:
    xor a
    ld (smf.tempo_changed),a
    ld hl,60000000 & #ffff
    ld bc,60000000 >> 16
    ld de,(smf.tempo)
    ld a,(smf.tempo+2)
    ld (.divisor+1),a
    ld ix,0
.loop:
    or a
    sbc hl,de
    ld a,c
.divisor:
    sbc a,0
    ld c,a
    ld a,b
    sbc a,0
    jr c,.round
    ld b,a
    inc ix
    ld a,ixh
    cp high 999
    jr c,.loop
    ld a,ixl
    cp low 999
    jr c,.loop
    jr .display
.round:
    ; Remainder is now negative. Add half the period.
    ld a,(smf.tempo+2)
    srl a : rr d : rr e
    add hl,de
    adc a,c
    jr nc,.display
    inc ix
.display:
    push ix : pop de
    INK theme.current.value
    ATXY 6,18
    jp ui.number

draw:
    ld a,(midi_port.error)
    or a
    jp nz,midi_view.error
    ld a,(playlist.valid)
    or a
    jp z,.error
    call playlist.draw
    INK theme.current.title
    ld a,(disk_mode)
    or a
    jr nz,.caption
    TEXT 3,2,"Blues2"
.caption:
    INK theme.current.text
    TEXT 8,2,"                            "
    TEXT 6,2,"          "
    TEXT 5,2,"Time            Tempo (BPM)"
    call show_time
    call show_bpm
    ld a,(core.finished)
    or a
    jr nz,.end
    call midi_view.meters
    ld a,(frames)
    ld (previous),a
    ret
.end:
    INK theme.current.success
    TEXT 8,2,"End of track"
    jp midi_view.silent
.error:
    call ui.clear
    ATXY 2,2
    ld de,generator.song
    call ui.print
    call playlist.draw
    INK theme.current.error
    TEXT 5,2,"Need SMF 0, PPQN, <= 32 KB"
    INK theme.current.text
    TEXT 23,1,"O/P Track"
    ret
    endmodule

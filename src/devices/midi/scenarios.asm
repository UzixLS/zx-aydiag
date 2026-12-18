    module scenario
; Each channel gets a different GM program. Channel ten uses percussion.
programs: db 0,8,12,16,24,32,40,46,48,0,56,60,65,73,80,104
instruments:
    dw piano_name,celesta,marimba,organ,guitar,bass,violin,harp
    dw strings,kit,trumpet,horn,sax,flute,lead,sitar
piano_name: db "Acoustic grand piano",0
celesta: db "Celesta",0
marimba: db "Marimba",0
organ: db "Drawbar organ",0
guitar: db "Nylon guitar",0
bass: db "Acoustic bass",0
violin: db "Violin",0
harp: db "Orchestral harp",0
strings: db "String ensemble 1",0
kit: db "Standard drum kit",0
trumpet: db "Trumpet",0
horn: db "French horn",0
sax: db "Alto sax",0
flute: db "Flute",0
lead: db "Square lead",0
sitar: db "Sitar",0
phrase: db 60,64,67,72
drums: db 36,38,42,49
scale: db 60,62,64,65,67,69,71,72,71,69,67,65,64,62,60
velocities: db 16,32,64,96,127
positions: db 0,127,64
bends: db 64,96,127,96,64,32,0,32,64
channel_mode: db 0
index: db 0
timer: db 0
channel: db 0
program: db 0
note: db 0
velocity: db 0
stage: db 0
value: db 0
sound:
    xor a
    jr start
channels:
    ld a,1
start:
    ld (channel_mode),a
    xor a
    ld (index),a
    ld (channel),a
    ld (stage),a
    call midi_tx.open
    jp c,core.unavailable
    ld a,(channel_mode)
    or a
    jr nz,phrase_note
    call instrument
    jr sound_note
tick:
    ld a,(channel_mode)
    or a
    call nz,midi_view.update
    ld hl,timer
    dec (hl)
    ret nz
    ld a,(index)
    inc a
    ld (index),a
    ld a,(channel_mode)
    or a
    jr z,sound_note
    call off
    ld a,(index)
    cp 64
    jp z,midi.finish
phrase_note:
    ld a,(index)
    srl a : srl a
    ld (channel),a
    ld a,(index)
    and 3
    call z,instrument
    ld a,(channel)
    cp 9
    ld hl,phrase
    jr nz,.melody
    ld hl,drums
.melody:
    ld a,(index)
    and 3
    call lookup
    ld d,a : ld e,100
    jp play
instrument:
    ld a,(channel)
    ld hl,programs
    call lookup
    ld (program),a
    ld d,a
    ld a,(channel)
    or #c0
    jp midi_tx.message
lookup:
    ld e,a : ld d,0
    add hl,de
    ld a,(hl)
    ret
sound_note:
    ld a,(index)
    or a
    jr z,.scale
    cp 24
    jr c,.next
    cp 32
    jr c,.bend
    call off
    jp midi.finish
.next:
    call off
    ld a,(index)
    cp 15
    jr c,.scale
    cp 20
    jr c,.velocity
    cp 23
    jr z,.bend
    sub 20
    ld hl,positions
    call lookup
    ld (value),a
    call pan
    ld a,2
    ld (stage),a
    ld de,60*256+100
    jr play
.bend:
    sub 23
    ld hl,bends
    call lookup
    ld (value),a
    ld e,a : ld d,0
    ld a,#e0
    call midi_tx.message
    ld a,3
    ld (stage),a
    ld a,(index)
    cp 23
    jr nz,wait
    ld de,60*256+100
    jr play
.velocity:
    sub 15
    ld hl,velocities
    call lookup
    ld e,a : ld d,60
    ld a,1
    ld (stage),a
    jr play
.scale:
    ld hl,scale
    call lookup
    ld d,a : ld e,100
play:
    ld a,d
    ld (note),a
    ld a,e
    ld (velocity),a
    ld a,(channel)
    or #90
    call midi_tx.message
wait:
    ld a,(stage)
    cp 2
    ld a,10
    jr nz,.save
    ld a,28
.save:
    ld (timer),a
    call core.refresh
    jp midi.check
off:
    ld a,(note)
    ld d,a : ld e,0
    ld a,(channel)
    or #80
    jp midi_tx.message

; Only Sound test owns the scripted channel-1 pan change. Stop the
; note before centring it, and leave manually chosen CC10 values alone.
stop:
    ld a,(midi_port.active)
    or a
    jp z,midi.stop
    ld a,(stage)
    cp 2
    jp nz,midi.stop
    ld a,(value)
    cp 64
    jp z,midi.stop
    call off
    ld a,64
    call pan
    jp midi.stop
pan:
    ld e,a : ld d,10
    ld a,#b0
    jp midi_tx.message

titles: dw tscale,tvelocity,tpan,tbend
tscale: db "Scale       ",0
tvelocity: db "Velocity    ",0
tpan: db "Pan         ",0
tbend: db "Pitch bend  ",0
draw:
    ld a,(midi_port.error)
    or a
    jp nz,midi_view.error
    ld a,(index)
    or a
    jr z,.instrument
    ld a,(channel_mode)
    or a
    jr z,.values
    ld a,(index)
    and 3
    jr nz,.values
.instrument:
    INK theme.current.title
    TEXT 4,2,"                    "
    ATXY 4,2
    ld de,instruments
    ld a,(channel)
    call ui.choice
.values:
    INK theme.current.text
    TEXT 5,2,"Channel"
    TEXT 6,2,"Program"
    TEXT 7,2,"Note"
    TEXT 8,2,"Velocity"
    INK theme.current.value
    ATXY 5,18
    ld a,(channel)
    inc a
    call midi_view.number
    ATXY 6,18
    ld a,(channel)
    cp 9
    jr nz,.program
    TEXT 6,18,"GM drums"
    jr .note
.program:
    ld a,(program)
    call midi_view.number
    call ui.literal
    db "   ",0
.note:
    ATXY 7,18
    ld a,(note)
    call midi_view.note
    ATXY 8,18
    ld a,(velocity)
    call midi_view.number
    ld a,(channel_mode)
    or a
    jr z,.stage
    ld a,(index)
    or a
    jp z,midi_view.meters
    ld a,(core.finished)
    or a
    jp nz,midi_view.silent
    jp midi_view.update
.stage:
    INK theme.current.title
    ATXY 11,2
    ld de,titles
    ld a,(stage)
    call ui.choice
    INK theme.current.value
    TEXT 11,18,"      "
    ld a,(stage)
    cp 2
    ret c
    jr nz,.bend
    ld a,(value)
    or a
    jr z,.left
    cp 64
    jr z,.center
    TEXT 11,18,"RIGHT "
    ret
.left:
    TEXT 11,18,"LEFT  "
    ret
.center:
    TEXT 11,18,"CENTER"
    ret
.bend:
    ATXY 11,18
    ld a,(value)
    ld d,a : ld e,0
    srl d : rr e
    jp ui.number
    endmodule

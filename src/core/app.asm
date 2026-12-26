    module core
; Callbacks may clobber all registers. Only the dispatcher owns navigation.
; init prepares state, step advances it, draw paints it, stop silences it.
; request redraw with refresh. finish marks the end of one pass.
state:       db 0                 ; root, device menu, active test
device:      dw 0
parent:      dw 0                 ; one nested control panel
test:        dw 0
kind:        db 0                 ; device-local operation
selected:    db 0
root_row:    db 0
repeat:      db 0
finished:    db 0             ; 0 running, 1 complete, 2 unable to start
blocked equ 2
dirty:       db 0
lock:        db 0
again:       db 0
on_done:     dw 0              ; optional navigation after one pass
one_row:     db 0
count:       db 0
split:       db 0

start:
    call menu_ui.show
loop:
    ld hl,(pump)
    call invoke
    ld a,(idle)
    or a
    jr nz,loop
    call input_process
    call dispatch
    jr loop

; A timed test can supply a sample loop in place of the frame wait.
pump: dw wait_frame
idle: db 0                    ; audio pump already checked for key changes
wait_frame:
    ei : halt
    ret

; A held action must not accidentally activate the screen it just opened.
dispatch:
    ld a,(var_input_key_last)
    or a
    jr nz,.held
    ld (lock),a
.held:
    ld a,(lock)
    or a
    jr z,.ready
    xor a
    ld (var_input_key),a
.ready:
    ld a,(state)
    cp 2
    jp nz,menu_key
    ld a,(var_input_key)
    cp INPUT_KEY_BACK
    jp z,back
    ld a,(finished)
    or a
    jr z,.running
    cp blocked
    jr z,.manual
    ld a,(repeat)
    or a
    jr nz,.repeat
.manual:
    ld a,(var_input_key)
    cp INPUT_KEY_ACT
    jp z,restart
    ld hl,(on_done)
    ld a,h
    or l
    ret z
    call invoke
    ret z
    jp restart
.repeat:
    ld (again),a
    jp init_test
.running:
    ld ix,(test)
    ld l,(ix+test_t.step)
    ld h,(ix+test_t.step+1)
    call invoke
    ld a,(dirty)
    or a
    ret z
draw:
    xor a
    ld (dirty),a
    ld ix,(test)
    ld l,(ix+test_t.draw)
    ld h,(ix+test_t.draw+1)
    call invoke
    ld a,(finished)
    or a
    ret z
    cp blocked
    jp z,ui.done
    ld a,(repeat)
    or a
    ret nz
    ld hl,(on_done)
    ld a,h
    or l
    jp z,ui.done
    INK theme.current.cursor
    TEXT 22,1,"ENTER Again O/P Track   SPACE "
    ret

refresh:
    ld a,1
    ld (dirty),a
    ret
finish:
    call stop
; A test whose final I/O can fail may run stop first and then choose
; one of these two transitions without calling its stop handler twice.
completed:
    ld a,1
    jr finish_state
unavailable:
    call stop
failed:
    ld a,blocked
finish_state:
    ld (finished),a
    jp refresh
stop:
    ld hl,wait_frame
    ld (pump),hl
    ld ix,(test)
    ld l,(ix+test_t.stop)
    ld h,(ix+test_t.stop+1)
invoke:
    jp (hl)
noop:
    ret

suppress:
    ld a,1
    ld (lock),a
    ret
back:
    call suppress
    ld a,(state)
    cp 2
    jr z,.test
    or a
    ret z
    ld ix,(device)
    ld l,(ix+device_t.leave)
    ld h,(ix+device_t.leave+1)
    call invoke
    xor a
    ld (state),a
    ld a,(root_row)
    ld (selected),a
    jp menu_ui.show
.test:
    call stop
    ld hl,(parent)
    ld a,h
    or l
    jr z,.device
    ld (test),hl
    ld hl,0
    ld (parent),hl
    jp begin_test
.device:
    ld a,1
    ld (state),a
    jp menu_ui.show

; Open a device's nested test with the normal lifecycle.
child:
    push hl
    call stop
    ld hl,(test)
    ld (parent),hl
    pop hl
    ld (test),hl
    jp begin_test
menu_key:
    ld a,(var_input_key)
    or a
    ret z
    cp INPUT_KEY_BACK
    jr z,back
    cp INPUT_KEY_ACT
    jr z,activate
    ld b,a
    ld a,(selected)
    ld c,a
    ld a,b
    cp INPUT_KEY_RIGHT
    jr z,.page_down
    cp INPUT_KEY_LEFT
    jr z,.page_up
    ld a,(count)
    ld b,a
    ld a,c
    call ui.navigate
    jr .move
.page_down:
    ld a,c
    add a,16
    ld hl,count
    cp (hl)
    jr c,.move
    ld a,(hl)
    dec a
    jr .move
.page_up:
    ld a,c
    sub 16
    jr nc,.move
    xor a
.move:
    cp c
    ret z
    ld (selected),a
    xor c
    and #f0
    jp nz,menu_ui.show
    ld a,1
    ld (one_row),a
    call menu_ui.highlight.row
    ld a,(selected)
    ld c,a
    jp menu_ui.highlight.row

activate:
    call suppress
    ld a,(selected)
    ld de,entries
    call ui.lookup
    push de : pop ix
    ld hl,split
    cp (hl)
    jp nc,option
    ld hl,state
    inc (hl)
    ld a,(hl)
    cp 2
    jr z,.test
    ld (device),ix
    ld a,(selected)
    ld (root_row),a
    xor a
    ld (selected),a
    ld l,(ix+device_t.enter)
    ld h,(ix+device_t.enter+1)
    call invoke
    jp menu_ui.show
.test:
    ld (test),ix
    ld a,(ix+test_t.kind)
    ld (kind),a
    jr begin_test
restart:
    ld a,(finished)
    cp blocked
    jr z,begin_test
    call suppress
    call ui.back
    xor a
    ld (again),a
    ld (finished),a
    jp init_test.resume
begin_test:
    ld hl,0
    ld (on_done),hl
    call suppress
    xor a
    ld (again),a
init_test:
    xor a
    ld (finished),a
    ld a,(again)
    or a
    jr nz,.resume
    call ui.clear
    ld ix,(test)
    ld e,(ix+test_t.name)
    ld d,(ix+test_t.name+1)
    ATXY 2,2
    call ui.print
    call ui.back
.resume:
    ld ix,(test)
    ld l,(ix+test_t.init)
    ld h,(ix+test_t.init+1)
    call invoke
    jp draw

option:
    ld b,(ix+option_t.count)
    ld a,b
    or a
    jp z,exit
    ld l,(ix+option_t.addr)
    ld h,(ix+option_t.addr+1)
    ld a,(hl)
    inc a
    cp b
    jr c,.save
    xor a
.save:
    ld (hl),a
    ld a,(state)
    or a
    jr z,.theme
    call menu_ui.ports
    ld a,1
    ld (one_row),a
    ld a,(selected)
    ld c,a
    jp menu_ui.highlight.row
.theme:
    call theme.apply
    jp menu_ui.show

; Descriptors are packed in tables and terminated by a zero name.
append:
    ld a,(count)
    add a,a
    ld e,a : ld d,0
    ld hl,entries
    add hl,de
.loop:
    ld a,(count)
    cp max_entries
    ret nc
    ld a,(ix+0)
    or (ix+1)
    ret z
    push ix : pop de
    ld (hl),e : inc hl
    ld (hl),d : inc hl
    add ix,bc
    ld a,(count)
    inc a
    ld (count),a
    jr .loop

root_options:
    option_t theme_name,theme.index,2,themes
    option_t exit_name,0,0,0
    dw 0
theme_name: db "Theme",0
themes: dw day,night
day: db "DAY",0
night: db "NIGHT",0
exit_name: db "Exit",0
device_name: db "Device",0
repeat_name: db "Repeat",0
boolean: dw off,on
off: db "OFF",0
on: db "ON",0
clock_names: dw base,pal,pentagon,x2,x4,x8
base: db "CPU 3.50 MHz",0
pentagon: db "CPU 3.58 MHz",0
pal:  db "CPU 3.55 MHz",0
x2:   db "CPU 7 MHz",0
x4:   db "CPU 14 MHz",0
x8:   db "CPU 28 MHz",0
    endmodule

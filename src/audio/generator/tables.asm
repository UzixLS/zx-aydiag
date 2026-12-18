    module sweep
freq:
    lua allpass
        dofile("lua/sweep.lua")
    endlua
    assert $-freq == 28*2

label: db "Sweep",0
zero: dw 0
setup_choice: dw setup
setup: db "SETUP >",0
title: db "Signal generator / Sweep",0
panel: test_t title,init,step,draw,stop
driver: dw 0
parent_row: db 0
painted: db 0
low_hz: db 1
running: db 0
hold: db 0
left: db 0
from: dw 31
to: dw 5000
spacing: dw 0
skip: dw 1
increment: dw 100
percent: dw 12
dwell: dw 50
nominal: dw 0
actual: dw 0
reverse: db 0
go_down: db 0
params:
    field_t first,from,5000,0
    field_t last,to,5000,0
    field_t type_name,spacing,2,types
amount:
    field_t points,skip,12,0
    field_t time,dwell,200,0
    field_t fields.step_name,fields.step_size,3,fields.steps
variants:
    field_t points,skip,12,0
    field_t hz,increment,16000,0
    field_t ratio,percent,100,0
first: db "From Hz",0
last: db "To Hz",0
type_name: db "Spacing",0
points: db "Step points",0
hz: db "Step Hz    ",0
ratio: db "Step %     ",0
time: db "Dwell frames",0
types: dw standard,linear,log
standard: db "STANDARD",0
linear: db "LINEAR",0
log: db "LOG",0
help: dw grid,constant,factor
grid: db "1/3 octave grid          ",0
constant: db "Fixed increment in Hz    ",0
factor: db "Ratio = 1 + Step % / 100 ",0

    endmodule

    module response
freq:
    lua allpass
        dofile("lua/sweep.lua")
    endlua
periods equ freq+56
ay_actual equ periods+56
codes equ ay_actual+56
saa_actual equ codes+48
    assert $ == saa_actual+48
    endmodule

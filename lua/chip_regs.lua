-- One function index per register. Unassigned addresses are zero.
local fm, low, high = {}, {}, {}
for i=0x24,0x26 do fm[i] = 1 end
fm[0x27], fm[0x28] = 2, 3
for i=0x30,0xb2 do
    if i%4 ~= 3 then fm[i] = 1 + math.floor(i/16) end
end
low[1],low[2],low[3],low[4],low[8],low[0xbd] = 2,1,1,2,2,13
high[4],high[5] = 14,2
for _,t in ipairs({low,high}) do
    for ch=0,8 do
        t[0xa0+ch],t[0xb0+ch],t[0xc0+ch] = 11,15,16
    end
    for op=0,21 do
        if op%8 < 6 then
            t[0x20+op],t[0x40+op],t[0x60+op],t[0x80+op],t[0xe0+op] = 4,5,6,9,17
        end
    end
end
local sid = {}
for i=0,20 do sid[i] = ({11,11,18,18,2,22,23})[i%7+1] end
sid[21],sid[22],sid[23],sid[24] = 19,19,20,21
for _,t in ipairs({fm,sid,low,high}) do
    for i=0,255 do sj.add_byte(t[i] or 0) end
end

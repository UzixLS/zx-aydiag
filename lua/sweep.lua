-- Nominal third-octave frequencies shared with the host analyzer.
local f = assert(io.open("res/sweep.txt","r"))
for value in f:read("*a"):gmatch("%d+") do
    local n = tonumber(value)
    sj.add_byte(n%256)
    sj.add_byte(math.floor(n/256))
end
f:close()

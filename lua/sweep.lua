-- Build parallel tuning tables. Inputs are nominal third-octave centres.
local f = assert(io.open("res/sweep.txt","r"))
local freq = {}
for value in f:read("*a"):gmatch("%d+") do
    freq[#freq+1] = tonumber(value)
end
f:close()
assert(#freq == 28 and freq[23] == 5000 and freq[24] == 6300)
local function word(n)
    n = math.floor(n+0.5)
    sj.add_byte(n%256)
    sj.add_byte(math.floor(n/256))
end
for _,v in ipairs(freq) do word(v) end
for _,v in ipairs(freq) do word(1773450/(16*v)) end
for _,v in ipairs(freq) do
    local period = math.floor(1773450/(16*v)+0.5)
    word(1773450/(16*period))
end
local actual = {}
for i=1,24 do
    local v = freq[i]
    local o = 0
    while o < 7 and 15625 * 2^o / 256 < v do o=o+1 end
    local n = math.max(0,math.min(255,math.floor(511 - 15625*2^o/v + 0.5)))
    word(o*256+n)
    actual[i] = 15625*2^o/(511-n)
end
for _,v in ipairs(actual) do word(v) end

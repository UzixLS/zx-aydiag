-- Emit occupied vertical ranges. The shared graticule is drawn on the ZX.
local pixels = {}
for x=0,223 do pixels[x]=0 end
local function trace(first, fn)
    for i=0,71 do
        local y=math.floor(20-13*fn(i)+0.5)
        pixels[first+i]=y
    end
end
trace(0, function(x) return math.sin(x*math.pi/18) end)
trace(76, function(x)
    if x==0 or x==71 then return 0 end
    return (x%36<18) and 1 or -1
end)
trace(152, function(x) return math.asin(math.sin(x*math.pi/18))*2/math.pi end)
for x=0,223 do sj.add_byte(pixels[x]) end

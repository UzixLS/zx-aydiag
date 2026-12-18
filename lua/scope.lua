-- Draw a 224 x 40 graticule with three traces. Bytes are in scanline
-- order. Only the pixel pattern is stored, the current theme supplies ink.
local pixels = {}
for y=0,39 do pixels[y]={} end
for x=0,223 do
    for y=0,39 do
        if (x%8==0 and y%8==4) or (y==20 and x%4==0) then
            pixels[y][x]=true
        end
    end
end
local function trace(first, fn)
    local last=20
    for i=0,71 do
        local y=math.floor(20-13*fn(i)+0.5)
        for k=math.min(y,last),math.max(y,last) do
            pixels[k][first+i]=true
            pixels[k+1][first+i]=true
        end
        last=y
    end
end
trace(0, function(x) return math.sin(x*math.pi/18) end)
trace(76, function(x)
    if x==0 or x==71 then return 0 end
    return (x%36<18) and 1 or -1
end)
trace(152, function(x) return math.asin(math.sin(x*math.pi/18))*2/math.pi end)
for y=0,39 do
    for x=0,223,8 do
        local b=0
        for i=0,7 do b=b*2+(pixels[y][x+i] and 1 or 0) end
        sj.add_byte(b)
    end
end

-- Unsigned sources for the run-time amplitude/offset conversion.
for shape=1,3 do
    for i=0,255 do
        local v
        if shape==1 then
            v=math.floor(127.5 + 127.5*math.sin(2*math.pi*i/256) + 0.5)
        elseif shape==2 then
            v=2*math.min(i,255-i)
        else
            v=i
        end
        sj.add_byte(v)
    end
end

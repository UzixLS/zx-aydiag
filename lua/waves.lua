-- Sine source for the run-time amplitude/offset conversion.
for i=0,255 do
    sj.add_byte(math.floor(128 + 127.5*math.sin(2*math.pi*i/256)))
end

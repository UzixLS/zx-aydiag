-- Disk text viewers use 42 columns and CRLF line endings.
return function(path)
    local file = assert(io.open(path, "rb"))
    for line in file:lines() do
        line = line:gsub("\r$", "")
        assert(#line <= 42, path .. ": long line: " .. line)
        assert(not line:find("[^ -~]"), path .. ": expected printable ASCII: " .. line)
        for i = 1, #line do
            sj.add_byte(line:byte(i))
        end
        sj.add_byte(13)
        sj.add_byte(10)
    end
    file:close()
end

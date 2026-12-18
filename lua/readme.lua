-- Keep the sources in UTF-8. Disk viewers expect DOS text (CP866, CRLF).
return function(path)
    local file = assert(io.open(path, "rb"))
    for line in file:lines() do
        line = line:gsub("\r$", "")
        assert(utf8.len(line) <= 42, path .. ": long line: " .. line)
        for _, c in utf8.codes(line) do
            if c >= 0x410 and c <= 0x43f then c = c - 0x410 + 0x80
            elseif c >= 0x440 and c <= 0x44f then c = c - 0x440 + 0xe0
            elseif c == 0x401 then c = 0xf0
            elseif c == 0x451 then c = 0xf1
            else assert(c >= 32 and c <= 126, path .. ": unsupported character: " .. utf8.char(c))
            end
            sj.add_byte(c)
        end
        sj.add_byte(13)
        sj.add_byte(10)
    end
    file:close()
end

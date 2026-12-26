-- Run-length encoding (RLE) stores repeated values as (value, count) runs:
-- {0, 0, 0, 1, 1} becomes (0, 3), (1, 2), avoiding a separate entry for every tile.
-- This decoder expands a non-empty encoded collision plane into 4096 tile bytes.
-- The compact format uses alphabet symbols for values and variable-length counts.
local RLE = {}
local RLE_VALUES = {}
local VALUE_BYTES = {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
for index = 1, #alphabet do
    RLE_VALUES[alphabet:byte(index)] = index - 1
    VALUE_BYTES[index - 1] = string.char(index - 1)
end

function RLE.Decode(encoded, maxValue)
    if encoded == "" then return "" end
    local parts = {}
    local total = 0
    local offset = 1
    while offset <= #encoded do
        local value = RLE_VALUES[encoded:byte(offset)]
        if value == nil or value > maxValue then return nil end
        offset = offset + 1
        local length = 0
        local shift = 0
        local chunk
        for digit = 1, 3 do
            chunk = RLE_VALUES[encoded:byte(offset)]
            if chunk == nil then return nil end
            offset = offset + 1
            length = length | ((chunk & 31) << shift)
            if chunk & 32 == 0 then
                if digit > 1 and chunk & 31 == 0 then return nil end
                break
            end
            if digit == 3 then return nil end
            shift = shift + 5
        end
        if length == 0 or total + length > 4096 then return nil end
        total = total + length
        parts[#parts + 1] = string.rep(VALUE_BYTES[value], length)
    end
    if total ~= 4096 then return nil end
    return table.concat(parts)
end

return RLE

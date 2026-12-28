package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function run(value, length)
    local digits = {}
    repeat
        local chunk = length % 32
        length = length // 32
        digits[#digits + 1] = alphabet:sub(chunk + (length > 0 and 32 or 0) + 1, chunk + (length > 0 and 32 or 0) + 1)
    until length == 0
    return alphabet:sub(value + 1, value + 1) .. table.concat(digits)
end

local function encodeFlags(flags)
    if flags == nil or next(flags) == nil then return "" end
    local parts = {}
    local previous, length = flags[0] or 0, 0
    for index = 0, 4095 do
        local value = flags[index] or 0
        if value ~= previous then
            parts[#parts + 1] = run(previous, length)
            previous, length = value, 0
        end
        length = length + 1
    end
    parts[#parts + 1] = run(previous, length)
    return table.concat(parts)
end

local function square(base, corners)
    local entry = {}
    for level = 1, 4 do
        entry[level] = encodeFlags(base and base[level])
    end
    if corners then
        for level = 1, 4 do
            entry[level + 4] = encodeFlags(corners[level])
        end
    end
    return entry
end

local function tile(x, z, value)
    return { [x * 64 + z] = value }
end

local function useSquares(entries, transports, physicalLinks, overrides, stiles, railings, doors)
    local calls = {}
    Collision._SetLoaderForTests(function(name)
        calls[name] = (calls[name] or 0) + 1
        if name == "data/generated/collision/manifest" then return { version = 4 } end
        if name == "data/generated/traversable_locs" then
            return {
                version = 1,
                featureAliases = {},
                stiles = stiles or {},
                railings = railings or {},
                doors = doors or {},
                verticals = {},
            }
        end
        if name == "data/generated/map_transports" then return transports or {} end
        if name == "data/curated/physical_links" then return physicalLinks or {} end
        if name == "data/curated/collision" then
            return overrides or { always = {}, conditional = {} }
        end
        local gx, gz = name:match("^data/generated/collision/(%d+)_(%d+)$")
        assert(gx and gz, name)
        local group = {}
        for key, entry in pairs(entries) do
            local sx, sz = key:match("^(%d+):(%d+)$")
            sx, sz = tonumber(sx), tonumber(sz)
            if sx // 4 == tonumber(gx) and sz // 4 == tonumber(gz) then
                group[(sx % 4) * 4 + sz % 4] = entry
            end
        end
        if next(group) == nil then error("missing group") end
        return group
    end)
    return calls
end

local function useSquare(entry, transports, physicalLinks, overrides, stiles, railings, doors)
    return useSquares({ ["0:0"] = entry }, transports, physicalLinks, overrides, stiles, railings, doors)
end

local directions = {
    { -1, 0 },
    { 1, 0 },
    { 0, -1 },
    { 0, 1 },
    { -1, -1 },
    { 1, -1 },
    { -1, 1 },
    { 1, 1 },
}

local function assertMaskMatches(x, z, options)
    local mask = Collision.NeighborMask(x, z, 0, options)
    for index, direction in ipairs(directions) do
        local expected = Collision.CanStep(x, z, x + direction[1], z + direction[2], 0, options)
        local actual = mask & (1 << (index - 1)) ~= 0
        assert(actual == expected, "batched neighbour collision must match CanStep")
    end
end

return {
    Run = run,
    Square = square,
    Tile = tile,
    UseSquares = useSquares,
    UseSquare = useSquare,
    Directions = directions,
    AssertMaskMatches = assertMaskMatches,
}

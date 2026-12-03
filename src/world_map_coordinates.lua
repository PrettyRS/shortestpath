local MapCoordinates = {}

-- Map 28, worldmap_pastes.json (2026-10-12-a). Full source-square coverage,
-- not the bounding rectangle: the northwest and northeast corners are absent.
-- https://maps.runescape.wiki/rs/versions/2026-10-12-a/worldmap_pastes.json
local havenhytheRows = {
    [52] = { 23, 28 }, [53] = { 21, 28 },
    [54] = { 20, 28 }, [55] = { 20, 28 },
    [56] = { 20, 28 }, [57] = { 20, 28 },
    [58] = { 20, 27 }, [59] = { 20, 27 },
    [60] = { 20, 28 }, [61] = { 20, 28 },
    [62] = { 20, 28 }, [63] = { 20, 28 },
    [64] = { 20, 27 },
}

local function inHavenhythe(x, z)
    local rows = havenhytheRows[x // 64]
    return rows ~= nil and z >= rows[1] * 64 and z < (rows[2] + 1) * 64
end

function MapCoordinates.ToSurface(x, z)
    if inHavenhythe(x, z) then return x + 704, z + 1792 end
    return x, z
end

function MapCoordinates.ToSource(x, z)
    if inHavenhythe(x - 704, z - 1792) then return x - 704, z - 1792 end
    return x, z
end

return MapCoordinates

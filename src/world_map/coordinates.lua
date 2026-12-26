local Coordinates = require("src/coordinates")

local MapCoordinates = {}

-- Map 28, worldmap_pastes.json (2026-10-12-a). Full source-square coverage,
-- not the bounding rectangle: the northwest and northeast corners are absent.
-- https://maps.runescape.wiki/rs/versions/2026-10-12-a/worldmap_pastes.json
local havenhytheRows = {
    [52] = { 23, 28 },
    [53] = { 21, 28 },
    [54] = { 20, 28 },
    [55] = { 20, 28 },
    [56] = { 20, 28 },
    [57] = { 20, 28 },
    [58] = { 20, 27 },
    [59] = { 20, 27 },
    [60] = { 20, 28 },
    [61] = { 20, 28 },
    [62] = { 20, 28 },
    [63] = { 20, 28 },
    [64] = { 20, 27 },
}

local function inHavenhythe(x, z)
    local rows = havenhytheRows[x // 64]
    return rows ~= nil and z >= rows[1] * 64 and z < (rows[2] + 1) * 64
end

function MapCoordinates.IsWorldTile(coordinate)
    if not coordinate or (type(coordinate) ~= "table" and type(coordinate) ~= "userdata") then return false end
    local x, z, level = coordinate.x, coordinate.z, coordinate.level
    return type(x) == "number"
        and type(z) == "number"
        and type(level) == "number"
        and math.tointeger(x) ~= nil
        and math.tointeger(z) ~= nil
        and math.tointeger(level) ~= nil
        and x >= Coordinates.MIN_WORLD_COORDINATE
        and x <= Coordinates.MAX_WORLD_COORDINATE
        and z >= Coordinates.MIN_WORLD_COORDINATE
        and z <= Coordinates.MAX_WORLD_COORDINATE
        and level >= 0
        and level <= 3
end

function MapCoordinates.ToSurface(x, z)
    if inHavenhythe(x, z) then return x + 704, z + 1792 end
    return x, z
end

function MapCoordinates.ToSource(x, z)
    if inHavenhythe(x - 704, z - 1792) then return x - 704, z - 1792 end
    return x, z
end

local surface = { name = "RuneScape Surface", defaultX = 3231, defaultZ = 3229, defaultZoom = 75 }
-- Opening view inferred from the supplied 100% native capture; pin calibration
-- supersedes this approximate canvas-centre anchor.
local prifddinas = { name = "Prifddinas", defaultX = 2208, defaultZ = 3360, defaultZoom = 100 }
local maps = { [surface.name] = surface, [prifddinas.name] = prifddinas }

function MapCoordinates.GetMap(name)
    return maps[name]
end

-- Map 231 uses the same x/z as the source world, but most sections start
-- on plane 1. Its northwest and southwest squares instead start on plane 0.
-- Source: worldmap_pastes.json above, squares (32..35, 51..53).
local function prifddinasLevel(x, z)
    if x < 2048 or x >= 2304 or z < 3264 or z >= 3456 then return nil end
    return x // 64 == 32 and z // 64 ~= 52 and 0 or 1
end

function MapCoordinates.ToMap(x, z, level, map)
    if map == prifddinas then
        if level == prifddinasLevel(x, z) then return x, z end
    elseif level == 0 then
        return MapCoordinates.ToSurface(x, z)
    end
end

function MapCoordinates.FromMap(x, z, map)
    if map == prifddinas then
        local level = prifddinasLevel(x, z)
        if level ~= nil then return x, z, level end
        return nil
    end
    local sourceX, sourceZ = MapCoordinates.ToSource(x, z)
    return sourceX, sourceZ, 0
end

return MapCoordinates

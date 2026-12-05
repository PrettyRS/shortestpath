local RLE = require("src/collision_rle")
local Squares = {}
local groups = {}
local squares = {}
local moduleLoader = require
local manifestValid

local function validEntry(entry)
    if type(entry) ~= "table" then return false end
    local count = 0
    for key, value in pairs(entry) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > 8 or type(value) ~= "string" then
            return false
        end
        count = count + 1
    end
    if count ~= 4 and count ~= 8 then return false end
    for index = 1, count do
        if entry[index] == nil then return false end
    end
    return true
end

local function loadSquare(mapSquareX, mapSquareZ)
    if mapSquareX < 0 or mapSquareX >= 128 or mapSquareZ < 0 or mapSquareZ >= 256 then
        return nil
    end
    if manifestValid == nil then
        local loaded, manifest = pcall(moduleLoader, "data/generated/collision/manifest")
        manifestValid = loaded and type(manifest) == "table" and manifest.version == 4
    end
    if not manifestValid then return nil end

    local groupX, groupZ = mapSquareX // 4, mapSquareZ // 4
    local groupKey = groupX * 64 + groupZ
    local group = groups[groupKey]
    if group == nil then
        local loaded, result = pcall(moduleLoader, string.format("data/generated/collision/%d_%d", groupX, groupZ))
        group = loaded and type(result) == "table" and result or false
        groups[groupKey] = group
    end
    if not group then return nil end
    local squareKey = mapSquareX * 256 + mapSquareZ
    local square = squares[squareKey]
    if square == nil then
        local entry = group[(mapSquareX % 4) * 4 + mapSquareZ % 4]
        square = validEntry(entry) and { encoded = entry } or false
        squares[squareKey] = square
    end
    return square or nil
end

local function tileData(x, z, level)
    if type(level) ~= "number" or level % 1 ~= 0 or level < 0 or level > 3 then
        return nil
    end
    local square = loadSquare(x // 64, z // 64)
    if not square then return nil end
    local plane = square[level]
    if plane == nil then
        local base = RLE.Decode(square.encoded[level + 1], 63)
        local corners
        if base then
            local encodedCorners = square.encoded[level + 5]
            corners = encodedCorners == nil and "" or RLE.Decode(encodedCorners, 15)
        end
        plane = base and corners and { base, corners } or false
        square[level] = plane
    end
    if not plane then return nil end
    local index = (x % 64) * 64 + z % 64 + 1
    local base = plane[1] == "" and 0 or plane[1]:byte(index)
    local corner = plane[2] == "" and 0 or plane[2]:byte(index)
    return base & 32 ~= 0, (base & 31) | (corner << 5)
end

function Squares.SetLoader(loader)
    moduleLoader = loader or require
    manifestValid = nil
    groups = {}
    squares = {}
end

function Squares.Has(x, z)
    return loadSquare(x // 64, z // 64) ~= nil
end

Squares.TileData = tileData
return Squares

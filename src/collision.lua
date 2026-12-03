local Collision = {}
local MapTransportData = require("src/map_transport_data")
local LinkRequirements = require("src/link_requirements")

local BLOCK_TILE = 1 << 0
local BLOCK_WEST = 1 << 1
local BLOCK_NORTH = 1 << 2
local BLOCK_EAST = 1 << 3
local BLOCK_SOUTH = 1 << 4
local BLOCK_NORTH_WEST = 1 << 5
local BLOCK_NORTH_EAST = 1 << 6
local BLOCK_SOUTH_EAST = 1 << 7
local BLOCK_SOUTH_WEST = 1 << 8

local BASE64_VALUES = {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for index = 1, #alphabet do
    BASE64_VALUES[alphabet:sub(index, index)] = index - 1
end

local decodedSquares = {}
local missingSquares = {}
local neighborMasks = {}
local openDoorEdges
local traversableOverrideEdges
local conditionalOverrideEdges
local moduleLoader = require

local function decodeBase64(encoded)
    local bytes = {}
    local accumulator = 0
    local bits = 0
    for index = 1, #encoded do
        local value = BASE64_VALUES[encoded:sub(index, index)]
        if value ~= nil then
            accumulator = (accumulator << 6) | value
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                bytes[#bytes + 1] = (accumulator >> bits) & 0xff
                accumulator = accumulator & ((1 << bits) - 1)
            end
        end
    end
    return bytes
end

local function readVarint(bytes, offset)
    local value = 0
    local shift = 0
    while offset <= #bytes do
        local byte = bytes[offset]
        offset = offset + 1
        value = value | ((byte & 0x7f) << shift)
        if (byte & 0x80) == 0 then
            return value, offset
        end
        shift = shift + 7
    end
    return nil, offset
end

local function decodeIndices(encoded)
    local bytes = decodeBase64(encoded)
    local values = {}
    local offset = 1
    local previous = -1
    while offset <= #bytes do
        local delta
        delta, offset = readVarint(bytes, offset)
        if delta == nil then break end
        previous = previous + delta
        values[previous] = true
    end
    return values
end

local function decodeObjects(encoded)
    local bytes = decodeBase64(encoded)
    local values = {}
    local offset = 1
    local previous = -1
    while offset <= #bytes do
        local delta, flags
        delta, offset = readVarint(bytes, offset)
        flags, offset = readVarint(bytes, offset)
        if delta == nil or flags == nil then break end
        previous = previous + delta
        values[previous] = flags
    end
    return values
end

local function decodeRetainedRows(encoded)
    local bytes = decodeBase64(encoded)
    local rows = {}
    local offset = 1
    local previousEnd = 0
    while offset <= #bytes do
        local delta, length
        delta, offset = readVarint(bytes, offset)
        length, offset = readVarint(bytes, offset)
        if delta == nil or length == nil then break end
        local start = previousEnd + delta
        local finish = start + length
        previousEnd = finish
        while start < finish do
            local localX = start // 64
            local localZ = start % 64
            local rowEnd = math.min(finish, (localX + 1) * 64)
            local count = rowEnd - start
            local bits = (count == 64 and -1 or ((1 << count) - 1)) << localZ
            rows[localX] = (rows[localX] or 0) | bits
            start = rowEnd
        end
    end
    return rows
end

local function squareKey(mapSquareX, mapSquareZ)
    return mapSquareX .. ":" .. mapSquareZ
end

local function loadSquare(mapSquareX, mapSquareZ)
    local key = squareKey(mapSquareX, mapSquareZ)
    if decodedSquares[key] then return decodedSquares[key] end
    if missingSquares[key] then return nil end

    local loaded, shard = pcall(
        moduleLoader, string.format("data/generated/collision/%d", mapSquareX))
    local encoded = loaded and type(shard) == "table" and shard[mapSquareZ] or nil
    if type(encoded) ~= "table" then
        missingSquares[key] = true
        return nil
    end

    local square = { encoded = encoded }
    decodedSquares[key] = square
    return square
end

local function tileData(x, z, level)
    local square = loadSquare(x // 64, z // 64)
    if not square then return nil end
    local plane = square[level]
    if not plane then
        local encoded = square.encoded[level] or { "", "" }
        plane = {
            nomove = decodeIndices(encoded[1]),
            object = decodeObjects(encoded[2]),
            retainedRows = encoded[3] ~= nil and decodeRetainedRows(encoded[3]) or nil,
        }
        square[level] = plane
    end
    local localX, localZ = x % 64, z % 64
    local rows = plane.retainedRows
    if rows ~= nil and ((rows[localX] or 0) & (1 << localZ)) == 0 then return nil end
    local index = localX * 64 + localZ
    return plane.nomove[index] == true, plane.object[index] or 0
end

local function blocked(flags, mask)
    return flags & mask ~= 0
end

local function doorDirectionBit(dx, dz)
    if dx == -1 then return 1 end
    if dx == 1 then return 2 end
    if dz == -1 then return 4 end
    if dz == 1 then return 8 end
    return 0
end

local function isOrdinaryOpenBarrier(kind)
    local name = string.lower(tostring(kind or ""))
    local ordinaryBarrier = name:match("^door %(")
        or name:match("^large door %(")
        or name:match("^gate %(")
    if not ordinaryBarrier or not name:find("open", 1, true) then return false end
    local genericBarrier = name:match(": door$")
        or name:match(": large door$")
        or name:match(": gate$")
    return genericBarrier ~= nil
        and not name:find("require", 1, true)
        and not name:find("key", 1, true)
        and not name:find("locked", 1, true)
end

local function ensureOpenDoorEdges()
    if openDoorEdges then return end
    openDoorEdges = {}
    for _, row in ipairs(MapTransportData.Load(moduleLoader)) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel
            and math.abs(toX - fromX) + math.abs(toZ - fromZ) == 1
            and isOrdinaryOpenBarrier(row[7]) then
            local levelEdges = openDoorEdges[fromLevel]
            if not levelEdges then
                levelEdges = {}
                openDoorEdges[fromLevel] = levelEdges
            end
            local tileKey = fromX * 16384 + fromZ
            levelEdges[tileKey] = (levelEdges[tileKey] or 0)
                | doorDirectionBit(toX - fromX, toZ - fromZ)
        end
    end
end

local function isOpenDoorEdge(fromX, fromZ, toX, toZ, level)
    ensureOpenDoorEdges()
    local levelEdges = openDoorEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function ensureTraversableOverrideEdges()
    if traversableOverrideEdges then return end
    traversableOverrideEdges = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table"
        and configured.always or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel
            and (fromX == toX or fromZ == toZ) then
            local dx = toX == fromX and 0 or (toX > fromX and 1 or -1)
            local dz = toZ == fromZ and 0 or (toZ > fromZ and 1 or -1)
            local x, z = fromX, fromZ
            local levelEdges = traversableOverrideEdges[fromLevel] or {}
            traversableOverrideEdges[fromLevel] = levelEdges
            while x ~= toX or z ~= toZ do
                local nextX, nextZ = x + dx, z + dz
                local key = x * 16384 + z
                local reverseKey = nextX * 16384 + nextZ
                levelEdges[key] = (levelEdges[key] or 0)
                    | doorDirectionBit(dx, dz)
                levelEdges[reverseKey] = (levelEdges[reverseKey] or 0)
                    | doorDirectionBit(-dx, -dz)
                x, z = nextX, nextZ
            end
        end
    end
end

local function isTraversableOverrideEdge(fromX, fromZ, toX, toZ, level)
    ensureTraversableOverrideEdges()
    local levelEdges = traversableOverrideEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function ensureConditionalOverrideEdges()
    if conditionalOverrideEdges then return end
    conditionalOverrideEdges = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table"
        and configured.conditional or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        local requirement = row.requirement or row[8]
        if fromLevel == toLevel
            and type(requirement) == "string"
            and (fromX == toX or fromZ == toZ) then
            local dx = toX == fromX and 0 or (toX > fromX and 1 or -1)
            local dz = toZ == fromZ and 0 or (toZ > fromZ and 1 or -1)
            local x, z = fromX, fromZ
            local levelEdges = conditionalOverrideEdges[fromLevel] or {}
            conditionalOverrideEdges[fromLevel] = levelEdges
            while x ~= toX or z ~= toZ do
                local nextX, nextZ = x + dx, z + dz
                local key = x * 16384 + z
                local reverseKey = nextX * 16384 + nextZ
                local bit = doorDirectionBit(dx, dz)
                local reverseBit = doorDirectionBit(-dx, -dz)
                levelEdges[key] = levelEdges[key] or {}
                levelEdges[reverseKey] = levelEdges[reverseKey] or {}
                levelEdges[key][bit] = levelEdges[key][bit] or {}
                levelEdges[reverseKey][reverseBit]
                    = levelEdges[reverseKey][reverseBit] or {}
                levelEdges[key][bit][requirement] = true
                levelEdges[reverseKey][reverseBit][requirement] = true
                x, z = nextX, nextZ
            end
        end
    end
end

local function isConditionalOverrideEdge(
    fromX, fromZ, toX, toZ, level, options)
    ensureConditionalOverrideEdges()
    local levelEdges = conditionalOverrideEdges[level]
    local byDirection = levelEdges
        and levelEdges[fromX * 16384 + fromZ]
    local requirements = byDirection
        and byDirection[doorDirectionBit(toX - fromX, toZ - fromZ)]
    for requirement in pairs(requirements or {}) do
        if LinkRequirements.IsAvailable(options, requirement) then return true end
    end
    return false
end

local function cardinalStep(fromX, fromZ, toX, toZ, level, options)
    local _, fromFlags = tileData(fromX, fromZ, level)
    local targetNomove, targetFlags = tileData(toX, toZ, level)
    if fromFlags == nil or targetNomove == nil then return false end
    if isTraversableOverrideEdge(fromX, fromZ, toX, toZ, level) then return true end
    if isConditionalOverrideEdge(
        fromX, fromZ, toX, toZ, level, options) then return true end
    if targetNomove then return false end
    if isOpenDoorEdge(fromX, fromZ, toX, toZ, level) then return true end
    if blocked(targetFlags, BLOCK_TILE) then return false end

    local dx = toX - fromX
    local dz = toZ - fromZ
    if dx == -1 then return not blocked(fromFlags, BLOCK_WEST) and not blocked(targetFlags, BLOCK_EAST) end
    if dx == 1 then return not blocked(fromFlags, BLOCK_EAST) and not blocked(targetFlags, BLOCK_WEST) end
    if dz == 1 then return not blocked(fromFlags, BLOCK_NORTH) and not blocked(targetFlags, BLOCK_SOUTH) end
    if dz == -1 then return not blocked(fromFlags, BLOCK_SOUTH) and not blocked(targetFlags, BLOCK_NORTH) end
    return false
end

function Collision.HasMapSquare(x, z)
    return loadSquare(x // 64, z // 64) ~= nil
end

function Collision.CanStep(fromX, fromZ, toX, toZ, level, options)
    local dx = toX - fromX
    local dz = toZ - fromZ
    if math.abs(dx) > 1 or math.abs(dz) > 1 or (dx == 0 and dz == 0) then return false end
    if dx == 0 or dz == 0 then
        return cardinalStep(fromX, fromZ, toX, toZ, level, options)
    end

    local _, fromFlags = tileData(fromX, fromZ, level)
    local targetNomove, targetFlags = tileData(toX, toZ, level)
    if fromFlags == nil or targetNomove == nil or targetNomove or blocked(targetFlags, BLOCK_TILE) then return false end

    local fromCorner
    local targetCorner
    if dx == -1 and dz == 1 then
        fromCorner, targetCorner = BLOCK_NORTH_WEST, BLOCK_SOUTH_EAST
    elseif dx == 1 and dz == 1 then
        fromCorner, targetCorner = BLOCK_NORTH_EAST, BLOCK_SOUTH_WEST
    elseif dx == 1 and dz == -1 then
        fromCorner, targetCorner = BLOCK_SOUTH_EAST, BLOCK_NORTH_WEST
    else
        fromCorner, targetCorner = BLOCK_SOUTH_WEST, BLOCK_NORTH_EAST
    end
    if blocked(fromFlags, fromCorner) or blocked(targetFlags, targetCorner) then return false end

    -- Require both orthogonal corridors to be open so the route cannot cut
    -- diagonally through a wall or between two blocked tiles.
    return cardinalStep(fromX, fromZ, fromX + dx, fromZ, level, options)
        and cardinalStep(fromX, fromZ, fromX, fromZ + dz, level, options)
        and cardinalStep(fromX + dx, fromZ, toX, toZ, level, options)
        and cardinalStep(fromX, fromZ + dz, toX, toZ, level, options)
end

-- Keep the mask bits in shortest-path's OrdinalDirection order. The walking
-- pathfinder consumes these bits directly while expanding its FIFO boundary.
local NEIGHBOR_X = { -1, 1, 0, 0, -1, 1, -1, 1 }
local NEIGHBOR_Z = { 0, 0, -1, 1, -1, -1, 1, 1 }
local TILE_NOMOVE = 1 << 9

local function localIndex(dx, dz)
    return (dx + 1) * 3 + (dz + 1) + 1
end

local function cardinalInfo(from, target, dx, dz, fromX, fromZ, level, options)
    if from == nil or target == nil then return false end
    if isTraversableOverrideEdge(
        fromX, fromZ, fromX + dx, fromZ + dz, level) then return true end
    if isConditionalOverrideEdge(
        fromX, fromZ, fromX + dx, fromZ + dz, level, options) then return true end
    if blocked(target, TILE_NOMOVE) then return false end
    if isOpenDoorEdge(fromX, fromZ, fromX + dx, fromZ + dz, level) then return true end
    if blocked(target, BLOCK_TILE) then return false end
    if dx == -1 then
        return not blocked(from, BLOCK_WEST) and not blocked(target, BLOCK_EAST)
    end
    if dx == 1 then
        return not blocked(from, BLOCK_EAST) and not blocked(target, BLOCK_WEST)
    end
    if dz == 1 then
        return not blocked(from, BLOCK_NORTH) and not blocked(target, BLOCK_SOUTH)
    end
    return not blocked(from, BLOCK_SOUTH) and not blocked(target, BLOCK_NORTH)
end

function Collision.NeighborMask(x, z, level, options)
    local requirementKey = LinkRequirements.CacheKey(options)
    local requirementCache = neighborMasks[requirementKey]
    if requirementCache == nil then
        requirementCache = {}
        neighborMasks[requirementKey] = requirementCache
    end
    local levelCache = requirementCache[level]
    if levelCache == nil then
        levelCache = {}
        requirementCache[level] = levelCache
    end
    local cacheKey = x * 16384 + z
    local cached = levelCache[cacheKey]
    if cached ~= nil then return cached end

    local tiles = {}
    for dx = -1, 1 do
        for dz = -1, 1 do
            local nomove, flags = tileData(x + dx, z + dz, level)
            if nomove ~= nil then
                -- Collision flags use bits 0..8, leaving bit 9 available to
                -- pack nomove into the same number. This avoids allocating a
                -- record table for every tile in every cold 3x3 lookup.
                tiles[localIndex(dx, dz)] = flags | (nomove and TILE_NOMOVE or 0)
            end
        end
    end

    local centre = tiles[localIndex(0, 0)]
    if centre == nil then
        levelCache[cacheKey] = 0
        return 0
    end
    local mask = 0
    for directionIndex = 1, 8 do
        local dx, dz = NEIGHBOR_X[directionIndex], NEIGHBOR_Z[directionIndex]
        local target = tiles[localIndex(dx, dz)]
        local allowed
        if dx == 0 or dz == 0 then
            allowed = cardinalInfo(centre, target, dx, dz, x, z, level, options)
        elseif target ~= nil and not blocked(target, TILE_NOMOVE)
            and not blocked(target, BLOCK_TILE) then
            local fromCorner
            local targetCorner
            if dx == -1 and dz == 1 then
                fromCorner, targetCorner = BLOCK_NORTH_WEST, BLOCK_SOUTH_EAST
            elseif dx == 1 and dz == 1 then
                fromCorner, targetCorner = BLOCK_NORTH_EAST, BLOCK_SOUTH_WEST
            elseif dx == 1 and dz == -1 then
                fromCorner, targetCorner = BLOCK_SOUTH_EAST, BLOCK_NORTH_WEST
            else
                fromCorner, targetCorner = BLOCK_SOUTH_WEST, BLOCK_NORTH_EAST
            end
            allowed = not blocked(centre, fromCorner)
                and not blocked(target, targetCorner)
                and cardinalInfo(centre, tiles[localIndex(dx, 0)], dx, 0, x, z, level, options)
                and cardinalInfo(centre, tiles[localIndex(0, dz)], 0, dz, x, z, level, options)
                and cardinalInfo(
                    tiles[localIndex(dx, 0)], target, 0, dz, x + dx, z, level, options)
                and cardinalInfo(
                    tiles[localIndex(0, dz)], target, dx, 0, x, z + dz, level, options)
        end
        if allowed then mask = mask | (1 << (directionIndex - 1)) end
    end
    levelCache[cacheKey] = mask
    return mask
end

function Collision._SetLoaderForTests(loader)
    moduleLoader = loader
    decodedSquares = {}
    missingSquares = {}
    neighborMasks = {}
    openDoorEdges = nil
    traversableOverrideEdges = nil
    conditionalOverrideEdges = nil
end

Collision.Flags = {
    TILE = BLOCK_TILE,
    WEST = BLOCK_WEST,
    NORTH = BLOCK_NORTH,
    EAST = BLOCK_EAST,
    SOUTH = BLOCK_SOUTH,
    NORTH_WEST = BLOCK_NORTH_WEST,
    NORTH_EAST = BLOCK_NORTH_EAST,
    SOUTH_EAST = BLOCK_SOUTH_EAST,
    SOUTH_WEST = BLOCK_SOUTH_WEST,
}

return Collision

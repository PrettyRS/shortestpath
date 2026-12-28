local Collision = {}
local Squares = require("src/collision/squares")
local Edges = require("src/collision/edges")
local LinkRequirements = require("src/map_links/requirements")

local BLOCK_TILE = 1 << 0
local BLOCK_WEST = 1 << 1
local BLOCK_NORTH = 1 << 2
local BLOCK_EAST = 1 << 3
local BLOCK_SOUTH = 1 << 4
local BLOCK_NORTH_WEST = 1 << 5
local BLOCK_NORTH_EAST = 1 << 6
local BLOCK_SOUTH_EAST = 1 << 7
local BLOCK_SOUTH_WEST = 1 << 8
local TILE_NOMOVE = 1 << 9

local neighborMasks = {}
local scratchTiles = {}
local STATIC_OPTIONS = { movementMode = "static" }

local function blocked(flags, mask)
    return flags & mask ~= 0
end

local function packedTile(x, z, level)
    local nomove, flags = Squares.TileData(x, z, level)
    if nomove == nil then return nil end
    return flags | (nomove and TILE_NOMOVE or 0)
end

local function cardinalAllowed(from, target, dx, dz, fromX, fromZ, level, options)
    if from == nil or target == nil then return false end
    local toX, toZ = fromX + dx, fromZ + dz
    local static = options and options.movementMode == "static"
    if not static and Edges.IsTraversable(fromX, fromZ, toX, toZ, level) then return true end
    if not static and Edges.IsConditional(fromX, fromZ, toX, toZ, level, options) then return true end
    if blocked(target, TILE_NOMOVE) then return false end
    if not static and Edges.IsOpenDoor(fromX, fromZ, toX, toZ, level) then return true end
    if not static and Edges.IsStile(fromX, fromZ, toX, toZ, level) then return true end
    if not static and Edges.IsRailing(fromX, fromZ, toX, toZ, level) then return true end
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

local function diagonalAllowed(from, target, dx, dz, fromX, fromZ, level, options, horizontal, vertical)
    if from == nil or target == nil or blocked(target, TILE_NOMOVE | BLOCK_TILE) then return false end
    if options and options.movementMode == "player" then options = STATIC_OPTIONS end
    local fromCorner, targetCorner
    if dx == -1 and dz == 1 then
        fromCorner, targetCorner = BLOCK_NORTH_WEST, BLOCK_SOUTH_EAST
    elseif dx == 1 and dz == 1 then
        fromCorner, targetCorner = BLOCK_NORTH_EAST, BLOCK_SOUTH_WEST
    elseif dx == 1 and dz == -1 then
        fromCorner, targetCorner = BLOCK_SOUTH_EAST, BLOCK_NORTH_WEST
    else
        fromCorner, targetCorner = BLOCK_SOUTH_WEST, BLOCK_NORTH_EAST
    end
    return not blocked(from, fromCorner)
        and not blocked(target, targetCorner)
        and cardinalAllowed(from, horizontal, dx, 0, fromX, fromZ, level, options)
        and cardinalAllowed(from, vertical, 0, dz, fromX, fromZ, level, options)
        and cardinalAllowed(horizontal, target, 0, dz, fromX + dx, fromZ, level, options)
        and cardinalAllowed(vertical, target, dx, 0, fromX, fromZ + dz, level, options)
end

function Collision.HasMapSquare(x, z)
    return Squares.Has(x, z)
end

function Collision.TileData(x, z, level)
    return Squares.TileData(x, z, level)
end

function Collision.NewContext(mode, linkRequirements)
    return { movementMode = mode, linkRequirements = linkRequirements, neighborMasks = {} }
end

function Collision.StepTransition(fromX, fromZ, toX, toZ, level, context)
    if
        Collision.CanStep(fromX, fromZ, toX, toZ, level, STATIC_OPTIONS)
        or not Collision.CanStep(fromX, fromZ, toX, toZ, level, context)
    then
        return nil
    end
    return Edges.DescribeTraversal(fromX, fromZ, toX, toZ, level, context)
end

function Collision.CanStep(fromX, fromZ, toX, toZ, level, options)
    local dx, dz = toX - fromX, toZ - fromZ
    if math.abs(dx) > 1 or math.abs(dz) > 1 or (dx == 0 and dz == 0) then return false end
    local from = packedTile(fromX, fromZ, level)
    local target = packedTile(toX, toZ, level)
    if dx == 0 or dz == 0 then
        return cardinalAllowed(from, target, dx, dz, fromX, fromZ, level, options)
    end
    if from == nil or target == nil or blocked(target, TILE_NOMOVE | BLOCK_TILE) then return false end
    return diagonalAllowed(
        from,
        target,
        dx,
        dz,
        fromX,
        fromZ,
        level,
        options,
        packedTile(fromX + dx, fromZ, level),
        packedTile(fromX, fromZ + dz, level)
    )
end

-- Keep bits in the pathfinder's OrdinalDirection order.
local NEIGHBOR_X = { -1, 1, 0, 0, -1, 1, -1, 1 }
local NEIGHBOR_Z = { 0, 0, -1, 1, -1, -1, 1, 1 }

local function localIndex(dx, dz)
    return (dx + 1) * 3 + dz + 2
end

function Collision.NeighborMask(x, z, level, options)
    local requirementCache
    if options and options.movementMode then
        requirementCache = options.neighborMasks
    else
        local requirementKey = options and options.requirementKey or LinkRequirements.CacheKey(options)
        requirementCache = neighborMasks[requirementKey]
        if requirementCache == nil then
            requirementCache = {}
            neighborMasks[requirementKey] = requirementCache
        end
    end
    local levelCache = requirementCache and requirementCache[level]
    if requirementCache and levelCache == nil then
        levelCache = {}
        requirementCache[level] = levelCache
    end
    local cacheKey = x * 16384 + z
    local cached = levelCache and levelCache[cacheKey]
    if cached ~= nil then return cached end

    for dx = -1, 1 do
        for dz = -1, 1 do
            scratchTiles[localIndex(dx, dz)] = packedTile(x + dx, z + dz, level)
        end
    end
    local centre = scratchTiles[localIndex(0, 0)]
    if centre == nil then
        if levelCache then levelCache[cacheKey] = 0 end
        return 0
    end
    local mask = 0
    for directionIndex = 1, 8 do
        local dx, dz = NEIGHBOR_X[directionIndex], NEIGHBOR_Z[directionIndex]
        local target = scratchTiles[localIndex(dx, dz)]
        local allowed
        if dx == 0 or dz == 0 then
            allowed = cardinalAllowed(centre, target, dx, dz, x, z, level, options)
        elseif target ~= nil and not blocked(target, TILE_NOMOVE | BLOCK_TILE) then
            allowed = diagonalAllowed(
                centre,
                target,
                dx,
                dz,
                x,
                z,
                level,
                options,
                scratchTiles[localIndex(dx, 0)],
                scratchTiles[localIndex(0, dz)]
            )
        end
        if allowed then mask = mask | (1 << (directionIndex - 1)) end
    end
    if levelCache then levelCache[cacheKey] = mask end
    return mask
end

function Collision.ClearCache()
    neighborMasks = {}
end

function Collision._SetLoaderForTests(loader)
    Squares.SetLoader(loader)
    Edges.SetLoader(loader)
    neighborMasks = {}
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

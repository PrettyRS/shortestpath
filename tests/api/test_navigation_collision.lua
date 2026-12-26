package.path = "./?.lua;./?/init.lua;" .. package.path

local Engine = require("src/collision/grid")
local F = require("tests/collision/collision_fixture")
local service = require("src/api/navigation").new({ values = {} })
local Collision = service.Collision
local square, tile = F.Square, F.Tile
local useSquare, useSquares = F.UseSquare, F.UseSquares
local unavailable = "Collision data is unavailable."
local invalid = "Invalid coordinate."

local function coord(x, z, level)
    return { x = x, z = z, level = level or 0 }
end

local function errorIs(expected, fn)
    local value, err = fn()
    assert(value == nil and err == expected, tostring(value) .. ": " .. tostring(err))
end

local function canStep(x, z, toX, toZ, level)
    return Collision.CanStep(coord(x, z, level), coord(toX, toZ, level))
end

local function maskMatches(x, z, level)
    local from = coord(x, z, level)
    local mask = assert(Collision.GetNeighborMask(from))
    for index, direction in ipairs(F.Directions) do
        local nextTile = coord(x + direction[1], z + direction[2], level)
        local step, err = Collision.CanStep(from, nextTile)
        if step == nil then
            assert(err == unavailable, tostring(err))
            step = false -- masks close unknown neighboring data
        end
        assert((mask & (1 << (index - 1)) ~= 0) == step, "static mask/step disagreement at " .. index)
    end
    return mask
end

local flags, directions = Collision.Flags, Collision.Directions
assert(flags.TILE == 1 and flags.EAST == 8 and flags.NORTH_EAST == 64)
assert(directions.WEST == 1 and directions.EAST == 2 and directions.SOUTH == 4 and directions.NORTH == 8)
assert(directions.SOUTH_WEST == 16 and directions.SOUTH_EAST == 32)
assert(directions.NORTH_WEST == 64 and directions.NORTH_EAST == 128)
assert(flags.EAST ~= directions.EAST and flags.NORTH_EAST ~= directions.NORTH_EAST)
assert(flags ~= Engine.Flags, "published constants must not expose the engine's mutable table")

useSquare(square())
local empty = assert(Collision.GetTile(coord(1, 1)))
assert(empty.nomove == false and empty.flags == 0)
empty.flags = 123
assert(Collision.GetTile(coord(1, 1)).flags == 0, "GetTile must return detached records")
flags.EAST = 987
assert(Engine.Flags.EAST == 8, "public flags must not mutate collision internals")
flags.EAST = 8
directions.EAST = 987
assert(maskMatches(1, 1) & 2 ~= 0, "public directions must not drive collision internals")
directions.EAST = 2
assert(Collision.CanWalkStraight(coord(1, 1), coord(1, 1)) == true)
assert(canStep(1, 1, 1, 1) == false)
assert(canStep(1, 1, 3, 1) == false)
assert(Collision.CanStep(coord(1, 1), coord(1, 1, 1)) == false)

-- A metatable-backed coordinate is not necessarily a plain Lua table; when Lua's
-- debug facilities are available, exercise the same reads through actual userdata.
local proxy = setmetatable({}, { __index = { x = 1, z = 1, level = 0 } })
assert(Collision.GetTile(proxy).flags == 0)
assert(Collision.CanStep(proxy, coord(2, 1)) == true)
if debug and debug.setmetatable and debug.getmetatable then
    local file = io.tmpfile()
    if file then
        local original = debug.getmetatable(file)
        debug.setmetatable(file, { __index = { x = 1, z = 1, level = 0 } })
        local ok, err = pcall(function()
            assert(Collision.GetTile(file).flags == 0)
            assert(Collision.CanWalkStraight(file, coord(2, 1)) == true)
        end)
        debug.setmetatable(file, original)
        file:close()
        assert(ok, err)
    end
end

useSquare({ "?", "", "", "" })
errorIs(unavailable, function() return Collision.GetTile(coord(1, 1)) end)
errorIs(unavailable, function() return Collision.GetNeighborMask(coord(1, 1)) end)
errorIs(unavailable, function() return Collision.CanStep(coord(1, 1), coord(2, 1)) end)
errorIs(unavailable, function() return Collision.CanWalkStraight(coord(1, 1), coord(1, 1)) end)
assert(Collision.GetTile(coord(1, 1, 1)).flags == 0, "a malformed plane must not poison another plane")
useSquare({ "", "", "", "", "?", "", "", "" })
errorIs(unavailable, function() return Collision.GetTile(coord(1, 1)) end)
assert(Collision.GetTile(coord(1, 1, 1)).flags == 0)
useSquare(square())
errorIs(unavailable, function() return Collision.GetTile(coord(64, 1)) end)
errorIs(unavailable, function() return Collision.CanStep(coord(63, 1), coord(64, 1)) end)
assert(maskMatches(63, 1) & directions.EAST == 0, "missing adjacent square must close the mask")

useSquare(square({ { [65] = 8, [129] = 2 } }))
assert(Collision.GetTile(coord(1, 1)).flags & flags.EAST ~= 0)
assert(Collision.GetTile(coord(2, 1)).flags & flags.WEST ~= 0)
assert(canStep(1, 1, 2, 1) == false and canStep(2, 1, 1, 1) == false, "both sides of a wall must block")
maskMatches(1, 1)
useSquare(square({ tile(2, 1, 1) }))
assert(Collision.GetTile(coord(2, 1)).flags == flags.TILE)
assert(canStep(1, 1, 2, 1) == false, "an object-blocked target is not a wall bit")
useSquare(square({ tile(1, 1, 33) }))
local source = assert(Collision.GetTile(coord(1, 1)))
assert(source.nomove == true and source.flags & flags.TILE ~= 0)
assert(canStep(1, 1, 2, 1) == true, "a readable blocked source can escape")
assert(canStep(2, 1, 1, 1) == false)
useSquare(square(nil, { tile(1, 1, 2) }))
assert(Collision.GetTile(coord(1, 1)).flags & flags.NORTH_EAST ~= 0)
assert(Collision.GetTile(coord(1, 1)).nomove == false)
assert(canStep(1, 1, 2, 2) == false and canStep(1, 1, 2, 1) == true)
maskMatches(1, 1)
useSquare(square(nil, { tile(2, 2, 8) }))
assert(canStep(1, 1, 2, 2) == false, "target reciprocal corner must block diagonal entry")
useSquares({ ["0:0"] = square(), ["1:1"] = square() })
errorIs(unavailable, function() return Collision.CanStep(coord(63, 63), coord(64, 64)) end)
assert(maskMatches(63, 63) & directions.NORTH_EAST == 0, "an unreadable side tile must close a diagonal")

-- Populate the old requirement-sensitive cache and a player cache before the
-- public static mask: none may leak interaction shortcuts into public queries.
local blocked = square({ { [65] = 10, [129] = 2, [66] = 16 } })
local doors = {
    { 1, 1, 0, 2, 1, 0, 'Door (actions = ["Open"]): Door' },
    { 2, 1, 0, 1, 1, 0, 'Door (actions = ["Open"]): Door' },
}
local overrides = {
    always = {},
    conditional = { { 1, 1, 0, 1, 2, 0, "Cross passage", requirement = "ghostsAhoyCompleted" } },
}
useSquare(blocked, doors, nil, overrides)
local locked = { linkRequirements = { ghostsAhoyCompleted = false } }
local unlocked = { linkRequirements = { ghostsAhoyCompleted = true } }
local legacyLocked = Engine.NeighborMask(1, 1, 0, locked)
local legacyUnlocked = Engine.NeighborMask(1, 1, 0, unlocked)
local player = Engine.NewContext("player", unlocked.linkRequirements)
local playerMask = Engine.NeighborMask(1, 1, 0, player)
assert(legacyLocked ~= legacyUnlocked and playerMask & (directions.EAST | directions.NORTH) == 10)
assert(Engine.CanStep(1, 1, 2, 1, 0, player) and Engine.CanStep(1, 1, 1, 2, 0, player))
assert(canStep(1, 1, 2, 1) == false and canStep(1, 1, 1, 2) == false)
assert(canStep(2, 1, 1, 1) == false, "directed door rows still cannot bypass static walls")
local staticMask = maskMatches(1, 1)
assert(staticMask & (directions.EAST | directions.NORTH | directions.NORTH_EAST) == 0)
assert(Engine.NeighborMask(1, 1, 0, unlocked) == legacyUnlocked)
assert(Engine.NeighborMask(1, 1, 0, player) == playerMask)
assert(Engine.CanStep(1, 1, 2, 2, 0, unlocked), "legacy diagonal may use openable edges")
assert(not Engine.CanStep(1, 1, 2, 2, 0, player), "player diagonal cannot use interaction-dependent legs")

-- Both shallow and steep raster walks (and their reversals) obey the same
-- nearest-rounded route convention, including every intervening tile.
useSquare(square())
local shallowStart, shallowEnd = coord(1, 1), coord(7, 3)
local steepStart, steepEnd = coord(1, 1), coord(3, 7)
for _, pair in ipairs({ { shallowStart, shallowEnd }, { steepStart, steepEnd } }) do
    assert(Collision.CanWalkStraight(pair[1], pair[2]) == true)
    assert(Collision.CanWalkStraight(pair[2], pair[1]) == true)
end
useSquare(square({ tile(4, 2, 1) }))
assert(Collision.CanWalkStraight(shallowStart, shallowEnd) == false)
assert(Collision.CanWalkStraight(shallowEnd, shallowStart) == false)
assert(Collision.CanWalkStraight(steepStart, steepEnd) == true)
useSquare(square({ tile(2, 4, 1) }))
assert(Collision.CanWalkStraight(steepStart, steepEnd) == false)
assert(Collision.CanWalkStraight(steepEnd, steepStart) == false)
useSquare(square(nil, { tile(1, 1, 2) }))
assert(Collision.CanWalkStraight(coord(1, 1), coord(2, 2)) == false)
assert(Collision.CanWalkStraight(coord(1, 1), coord(1, 1)) == true)
useSquare(square({ tile(1, 1, 33) }))
assert(Collision.CanWalkStraight(coord(1, 1), coord(1, 1)) == true, "zero-length readable blocked tile is valid")
errorIs(
    "Straight walking requires coordinates on the same level.",
    function()
        return Collision.CanWalkStraight(coord(1, 1), coord(1, 1, 1))
    end
)

useSquares({ ["0:0"] = square(), ["1:0"] = square() })
assert(Collision.CanWalkStraight(coord(62, 10), coord(66, 11)) == true)
assert(Collision.CanWalkStraight(coord(66, 11), coord(62, 10)) == true)
useSquares({ ["0:0"] = square(), ["2:0"] = square() })
errorIs(unavailable, function() return Collision.CanWalkStraight(coord(63, 10), coord(128, 10)) end)
local longRow = {}
for x = 0, 4 do
    longRow[x .. ":0"] = square()
end
useSquares(longRow)
assert(Collision.CanWalkStraight(coord(1, 1), coord(257, 1)) == true)
assert(Collision.CanWalkStraight(coord(257, 1), coord(1, 1)) == true)
errorIs(
    "Straight walk exceeds 256 tiles.",
    function()
        return Collision.CanWalkStraight(coord(1, 1), coord(258, 1))
    end
)

local upperSquare = square({ nil, nil, nil, tile(63, 63, 1) })
useSquares({ ["127:255"] = upperSquare })
local maximum = coord(8191, 16383, 3)
local boundaryMask = assert(Collision.GetNeighborMask(maximum))
assert(
    boundaryMask
            & (directions.EAST | directions.NORTH | directions.SOUTH_EAST | directions.NORTH_WEST | directions.NORTH_EAST)
        == 0
)
assert(Collision.GetTile(maximum).flags == flags.TILE, "full-domain coordinate must be readable")
assert(Collision.CanWalkStraight(maximum, maximum) == true)

for _, bad in ipairs({
    { x = 1, z = 1.5, level = 0 },
    { x = 1, z = "1", level = 0 },
    { x = 1, z = 0 / 0, level = 0 },
    { x = 1, z = math.huge, level = 0 },
    { x = 1, z = -1, level = 0 },
    { x = 1, z = 1 },
    { x = 1.5, z = 1, level = 0 },
    { x = "1", z = 1, level = 0 },
    { x = 0 / 0, z = 1, level = 0 },
    { x = math.huge, z = 1, level = 0 },
    { x = -1, z = 1, level = 0 },
    { x = 8192, z = 1, level = 0 },
    { x = 1, z = 16384, level = 0 },
    { x = 1, z = 1, level = -1 },
    { x = 1, z = 1, level = 4 },
    { x = 1, z = 1, level = "0" },
    { x = 1, z = 1, level = math.huge },
    { x = 1, z = 1, level = 0 / 0 },
    { x = 1, level = 0 },
}) do
    errorIs(invalid, function() return Collision.GetTile(bad) end)
    errorIs(invalid, function() return Collision.GetNeighborMask(bad) end)
    errorIs(invalid, function() return Collision.CanStep(bad, maximum) end)
    errorIs(invalid, function() return Collision.CanStep(maximum, bad) end)
    errorIs(invalid, function() return Collision.CanWalkStraight(bad, maximum) end)
end
errorIs(invalid, function() return Collision.GetTile(nil) end)
errorIs(invalid, function() return Collision.CanStep(maximum, nil) end)

-- Effective metadata follows movement precedence, preserving conditional row
-- order and directed doors while expanding override corridors both ways.
local wall = square({ { [65] = 8, [129] = 2 } })
local forwardDoor = { 1, 1, 0, 2, 1, 0, 'Door (actions = ["Open"]): Door' }
local first = { 1, 1, 0, 2, 1, 0, "First passage", requirement = "first" }
local second = { 1, 1, 0, 2, 1, 0, "Second passage", requirement = "second" }
useSquare(wall, { forwardDoor }, {}, { always = {}, conditional = { first, second } })
local context = Engine.NewContext("player", { first = false, second = true })
assert(Engine.StepTransition(1, 1, 2, 1, 0, context).name == "Second passage")
assert(Engine.StepTransition(2, 1, 1, 1, 0, context).name == "Second passage")
context = Engine.NewContext("player", { first = true, second = true })
assert(Engine.StepTransition(1, 1, 2, 1, 0, context).name == "First passage")
context = Engine.NewContext("player", {})
assert(Engine.StepTransition(1, 1, 2, 1, 0, context).kind == "door")
assert(Engine.StepTransition(2, 1, 1, 1, 0, context) == nil)
useSquare(wall, { forwardDoor }, {}, {
    always = { { 1, 1, 0, 2, 1, 0 } },
    conditional = { first, second },
})
local correction = assert(Engine.StepTransition(1, 1, 2, 1, 0, context))
assert(correction.kind == "collision_override" and correction.name == "Collision override")
assert(correction.instruction == "Cross collision override")
assert(correction.originX == 1 and correction.originZ == 1 and correction.originLevel == 0)
assert(correction.destinationX == 2 and correction.destinationZ == 1 and correction.destinationLevel == 0)
assert(Engine.StepTransition(2, 1, 1, 1, 0, context).kind == "collision_override")
assert(Engine.StepTransition(1, 1, 1, 2, 0, context) == nil, "ordinary static walking needs no transition")

print("navigation collision tests passed")

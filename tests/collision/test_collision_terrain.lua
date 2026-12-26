package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local F = require("tests/collision/collision_fixture")
local square = F.Square
local tile = F.Tile
local useSquare = F.UseSquare
local assertMaskMatches = F.AssertMaskMatches
local directions = F.Directions

useSquare(square({ tile(1, 1, 1) }))
assert(Collision.CanStep(1, 1, 1, 2, 0), "movement may escape a blocked source tile")
for corner = 0, 3 do
    local steps = {
        { -1, 1 },
        { 1, 1 },
        { 1, -1 },
        { -1, -1 },
    }
    local step = steps[corner + 1]
    useSquare(square(nil, { tile(1, 1, 1 << corner) }))
    assert(
        not Collision.CanStep(1, 1, 1 + step[1], 1 + step[2], 0),
        "each corner flag must block its matching diagonal"
    )
    assertMaskMatches(1, 1)
end
useSquare(square(nil, { tile(2, 2, 8) }))
assert(not Collision.CanStep(1, 1, 2, 2, 0), "the reciprocal corner flag on the target must block diagonal entry")

useSquare(square(nil, { tile(1, 1, 15) }))
for _, direction in ipairs({ 5, 6, 7, 8 }) do
    local step = directions[direction]
    assert(
        not Collision.CanStep(1, 1, 1 + step[1], 1 + step[2], 0),
        "the highest corner value preserves every diagonal flag"
    )
end
assertMaskMatches(1, 1)

print("collision terrain tests passed")

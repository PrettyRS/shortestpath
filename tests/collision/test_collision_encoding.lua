package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local F = require("tests/collision/collision_fixture")
local square = F.Square
local tile = F.Tile
local useSquare = F.UseSquare
local useSquares = F.UseSquares
local assertMaskMatches = F.AssertMaskMatches
local run = F.Run

local highest = square({ nil, nil, nil, tile(63, 63, 1) })
useSquare(highest)
assert(
    Collision.CanStep(62, 62, 62, 63, 3)
        and not Collision.CanStep(63, 62, 63, 63, 3)
        and Collision.CanStep(63, 62, 63, 63, 0),
    "upper planes and the final tile index must be independently decoded"
)

for _, count in ipairs({ 1, 31, 32, 1023, 1024, 4096 }) do
    local encoded = run(1, count)
    if count < 4096 then encoded = encoded .. run(0, 4096 - count) end
    useSquare({ encoded, "", "", "" })
    assert(
        not Collision.CanStep(0, 1, 0, 0, 0),
        "a positive run of any supported length must preserve the blocked first tile"
    )
    if count < 4096 then
        local x, z = count // 64, count % 64
        local nextX, nextZ = x, z + 1
        if z == 63 then
            nextX, nextZ = x + 1, z
        end
        assert(Collision.CanStep(x, z, nextX, nextZ, 0), "the tile after a blocked run must remain open")
    end
end
useSquare({ run(0, 4096), "", "", "" })
assert(Collision.CanStep(1, 1, 1, 2, 0), "an explicit all-zero run must also be valid open terrain")

local groupCalls = useSquares({
    ["3:3"] = square(),
    ["4:3"] = square(),
    ["4:4"] = square(),
    ["127:254"] = square(),
    ["127:255"] = square(),
})
assert(
    Collision.CanStep(255, 255, 256, 255, 0) and Collision.CanStep(256, 255, 256, 256, 0),
    "adjacent present squares must cross both 4x4 group boundaries"
)
assert(
    Collision.CanStep(8191, 16319, 8191, 16320, 0)
        and not Collision.CanStep(8191, 16383, 8191, 16384, 0)
        and not Collision.HasMapSquare(8192, 16383),
    "the highest addressed map square must be present without wrapping its boundary"
)
assert(
    groupCalls["data/generated/collision/1_0"] == 1 and groupCalls["data/generated/collision/31_63"] == 1,
    "loaded groups must be cached across tiles"
)
assertMaskMatches(256, 255)
assertMaskMatches(8191, 16383)
local missingGroup = useSquares({ ["0:0"] = square() })
assert(
    not Collision.HasMapSquare(64, 64)
        and not Collision.HasMapSquare(65, 65)
        and missingGroup["data/generated/collision/0_0"] == 1,
    "an absent square inside a loaded group remains absent"
)
assert(
    not Collision.HasMapSquare(256, 256)
        and not Collision.HasMapSquare(257, 257)
        and missingGroup["data/generated/collision/1_1"] == 1,
    "failed group loads must also be cached"
)
for _, malformed in ipairs({ "?", "A?", "AA", "Ag", "Aggg", "AhA", "AhgE", "AB", "AggEAB", "AgAgAgA" }) do
    local entry = { malformed, "", "", "" }
    useSquare(entry)
    assert(
        Collision.HasMapSquare(1, 1)
            and not Collision.CanStep(1, 1, 1, 2, 0)
            and Collision.NeighborMask(1, 1, 0) == 0
            and Collision.CanStep(1, 1, 1, 2, 1),
        "invalid RLE must fail its plane closed without poisoning other planes"
    )
    entry[1] = ""
    assert(not Collision.CanStep(1, 1, 1, 2, 0), "a failed plane must remain failed until the loader is reset")
    useSquare(entry)
    assert(Collision.CanStep(1, 1, 1, 2, 0), "resetting the loader must discard cached failed planes and masks")
end
for _, malformed in ipairs({ "QggE", "PggF" }) do
    useSquare({ "", "", "", "", malformed, "", "", "" })
    assert(not Collision.CanStep(1, 1, 1, 2, 0), "invalid corner values or lengths must fail the affected plane closed")
    assert(Collision.CanStep(1, 1, 1, 2, 1))
end
for _, entry in ipairs({
    { "", "", "" },
    { "", "", "", "", "" },
    { "", "", "", "", "", "", "" },
    { "", "", "", "", "", "", "", "", "" },
    { [1] = "", [2] = "", [4] = "", [5] = "" },
    { "", "", "", false },
}) do
    useSquare(entry)
    assert(
        not Collision.HasMapSquare(1, 1) and Collision.NeighborMask(1, 1, 0) == 0,
        "wrong entry arity, gaps and nonstrings must invalidate the square"
    )
end
local invalidSquare = { "", "", "" }
useSquare(invalidSquare)
assert(not Collision.HasMapSquare(1, 1))
invalidSquare[4] = ""
assert(not Collision.HasMapSquare(1, 1), "malformed square structure must stay cached until loader reset")
useSquare(invalidSquare)
assert(Collision.HasMapSquare(1, 1))

local manifestCalls = {}
Collision._SetLoaderForTests(function(name)
    manifestCalls[name] = (manifestCalls[name] or 0) + 1
    if name == "data/generated/collision/manifest" then return { version = 3 } end
    error("v3 collision shards must not be loaded")
end)
assert(
    not Collision.HasMapSquare(1, 1)
        and not Collision.HasMapSquare(2, 2)
        and manifestCalls["data/generated/collision/manifest"] == 1,
    "a non-v4 manifest must fail closed without loading old shards"
)
Collision._SetLoaderForTests(function() error("missing") end)
assert(
    not Collision.HasMapSquare(1, 1) and not Collision.CanStep(1, 1, 2, 1, 0),
    "missing manifest or collision data must not be treated as open terrain"
)

print("collision encoding tests passed")

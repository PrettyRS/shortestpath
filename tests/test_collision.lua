package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision")
local Pathfinder = require("src/pathfinder")

local ghostsAhoyLocked = { linkRequirements = { ghostsAhoyCompleted = false } }
local ghostsAhoyComplete = { linkRequirements = { ghostsAhoyCompleted = true } }
-- The generated map is replaced as a unit; fixtures can run before regeneration.
if os.getenv("COLLISION_FIXTURES_ONLY") ~= "1" then
local bridgeRoute = assert(Pathfinder.Find(3661, 1589, 3652, 1589, {
    neighborMask = function(x, z)
        return Collision.NeighborMask(x, z, 0)
    end,
}))
assert(#bridgeRoute == 10,
    "the Amberfell bridge override must provide the direct nine-tile crossing")
for index, tile in ipairs(bridgeRoute) do
    assert(tile.x == 3662 - index and tile.z == 1589,
        "the Amberfell bridge route must remain on its narrow deck")
end

assert(Collision.CanStep(3480, 9836, 3480, 9837, 0)
    and Collision.CanStep(3480, 9837, 3480, 9836, 0),
    "the Canifis tunnel fake wall must be traversable north and south")
local canifisTunnelRoute = assert(Pathfinder.Find(3477, 9845, 3500, 9811, {
    neighborMask = function(x, z)
        return Collision.NeighborMask(x, z, 0)
    end,
}))
local crossedFakeWall = false
for index = 2, #canifisTunnelRoute do
    local previous = canifisTunnelRoute[index - 1]
    local tile = canifisTunnelRoute[index]
    if previous.x == 3480 and previous.z == 9837
        and tile.x == 3480 and tile.z == 9836 then
        crossedFakeWall = true
        break
    end
end
assert(crossedFakeWall,
    "the Canifis tunnel route must walk south through its fake wall")

assert(Collision.CanStep(2120, 5098, 2120, 5099, 0)
    and Collision.CanStep(2120, 5099, 2120, 5098, 0),
    "the Braindeath Island gate must be traversable north and south")

assert(Collision.CanStep(2840, 10361, 2841, 10361, 0)
    and Collision.CanStep(2841, 10361, 2840, 10361, 0),
    "Jhallan's cave entrance must be traversable east and west")

assert(not Collision.CanStep(3659, 3509, 3659, 3508, 0, ghostsAhoyLocked),
    "the north Port Phasmatys barrier must remain blocked before Ghosts Ahoy")
assert(Collision.CanStep(3659, 3509, 3659, 3508, 0, ghostsAhoyComplete)
    and Collision.CanStep(3659, 3508, 3659, 3509, 0, ghostsAhoyComplete),
    "the north Port Phasmatys barrier must open in both directions after Ghosts Ahoy")
assert(Collision.CanStep(3651, 3486, 3652, 3486, 0, ghostsAhoyComplete)
    and Collision.CanStep(3652, 3486, 3651, 3486, 0, ghostsAhoyComplete),
    "the west Port Phasmatys barrier must open in both directions after Ghosts Ahoy")
local lockedNorthMask = Collision.NeighborMask(
    3659, 3509, 0, ghostsAhoyLocked)
local openNorthMask = Collision.NeighborMask(
    3659, 3509, 0, ghostsAhoyComplete)
assert(lockedNorthMask ~= openNorthMask,
    "collision masks must be cached separately for runtime requirements")
end

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function run(value, length)
    local digits = {}
    repeat
        local chunk = length % 32
        length = length // 32
        digits[#digits + 1] = alphabet:sub(chunk + (length > 0 and 32 or 0) + 1,
            chunk + (length > 0 and 32 or 0) + 1)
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
    for level = 1, 4 do entry[level] = encodeFlags(base and base[level]) end
    if corners then
        for level = 1, 4 do entry[level + 4] = encodeFlags(corners[level]) end
    end
    return entry
end

local function tile(x, z, value)
    return { [x * 64 + z] = value }
end

local function useSquares(entries, transports, physicalLinks, overrides)
    local calls = {}
    Collision._SetLoaderForTests(function(name)
        calls[name] = (calls[name] or 0) + 1
        if name == "data/generated/collision/manifest" then return { version = 4 } end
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

local function useSquare(entry, transports, physicalLinks, overrides)
    return useSquares({ ["0:0"] = entry }, transports, physicalLinks, overrides)
end

local directions = {
    { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 },
    { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 },
}

local function assertMaskMatches(x, z, options)
    local mask = Collision.NeighborMask(x, z, 0, options)
    for index, direction in ipairs(directions) do
        local expected = Collision.CanStep(
            x, z, x + direction[1], z + direction[2], 0, options)
        local actual = mask & (1 << (index - 1)) ~= 0
        assert(actual == expected, "batched neighbour collision must match CanStep")
    end
end

useSquare(square({ tile(1, 2, 32) }))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "nomove must block entry into terrain")
assert(Collision.CanStep(1, 1, 2, 1, 0), "other cardinal directions remain open")
assertMaskMatches(1, 1)

local walls = square({ { [65] = 8, [129] = 2 } })
useSquare(walls)
assert(not Collision.CanStep(1, 1, 2, 1, 0), "reciprocal wall flags must block")
assert(not Collision.CanStep(2, 1, 1, 1, 0), "wall flags must block from both sides")
assertMaskMatches(1, 1)

local ordinaryDoor = {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door" },
    { 2, 1, 0, 1, 1, 0, "Door (actions = [\"Open\"]): Door" },
}
useSquare(walls, ordinaryDoor)
assert(Collision.CanStep(1, 1, 2, 1, 0)
    and Collision.CanStep(2, 1, 1, 1, 0),
    "ordinary openable doors should override their object wall flags")
assertMaskMatches(1, 1)
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, "Gate (action = Open): Gate" },
    { 2, 1, 0, 1, 1, 0, "Gate (action = Open): Gate" },
})
assert(Collision.CanStep(1, 1, 2, 1, 0)
    and Collision.CanStep(2, 1, 1, 1, 0),
    "ordinary gates should also be traversable in both directions")
assertMaskMatches(1, 1)
useSquare(walls, {}, ordinaryDoor)
assert(Collision.CanStep(1, 1, 2, 1, 0),
    "curated physical links must also feed collision traversal")
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door (requires key)" },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "a requirement-gated door must remain blocked")
assertMaskMatches(1, 1)
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door (as penguin)" },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "a special-state door must remain blocked")

useSquare(square({ tile(1, 2, 1) }))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "solid objects block entry")
assertMaskMatches(1, 1)
useSquare(square())
assert(Collision.HasMapSquare(1, 1) and Collision.CanStep(1, 1, 2, 2, 0),
    "an all-open present square must allow diagonal walking")
assertMaskMatches(1, 1)
local unseededRoute = assert(Pathfinder.Find(5, 5, 12, 12, {
    neighborMask = function(x, z) return Collision.NeighborMask(x, z, 0) end,
}))
assert(#unseededRoute == 8 and unseededRoute[#unseededRoute].x == 12,
    "an all-open area without configured entry seeds must be traversable")

local terrainDoor = square({ tile(2, 1, 33) })
useSquare(terrainDoor, ordinaryDoor)
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "ordinary doors must not override terrain nomove even with an object flag")
assertMaskMatches(1, 1)
local overrideEdge = { 1, 1, 0, 2, 1, 0 }
useSquare(terrainDoor, {}, nil, { always = { overrideEdge }, conditional = {} })
assert(Collision.CanStep(1, 1, 2, 1, 0),
    "explicit traversal overrides can bypass terrain and object flags")
assertMaskMatches(1, 1)
useSquare(terrainDoor, {}, nil, {
    always = {},
    conditional = { { 1, 1, 0, 2, 1, 0,
        requirement = "ghostsAhoyCompleted" } },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0, ghostsAhoyLocked)
    and Collision.CanStep(1, 1, 2, 1, 0, ghostsAhoyComplete),
    "conditional overrides must depend on live requirements")
assertMaskMatches(1, 1, ghostsAhoyLocked)
assertMaskMatches(1, 1, ghostsAhoyComplete)
assert(Collision.NeighborMask(1, 1, 0, ghostsAhoyLocked)
    ~= Collision.NeighborMask(1, 1, 0, ghostsAhoyComplete),
    "requirement-sensitive masks must have separate cache entries")

useSquare(square({ tile(1, 1, 1) }))
assert(Collision.CanStep(1, 1, 1, 2, 0),
    "movement may escape a blocked source tile")
for corner = 0, 3 do
    local steps = {
        { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 },
    }
    local step = steps[corner + 1]
    useSquare(square(nil, { tile(1, 1, 1 << corner) }))
    assert(not Collision.CanStep(1, 1, 1 + step[1], 1 + step[2], 0),
        "each corner flag must block its matching diagonal")
    assertMaskMatches(1, 1)
end
useSquare(square(nil, { tile(2, 2, 8) }))
assert(not Collision.CanStep(1, 1, 2, 2, 0),
    "the reciprocal corner flag on the target must block diagonal entry")

local highest = square({ nil, nil, nil, tile(63, 63, 1) })
useSquare(highest)
assert(Collision.CanStep(62, 62, 62, 63, 3)
    and not Collision.CanStep(63, 62, 63, 63, 3)
    and Collision.CanStep(63, 62, 63, 63, 0),
    "upper planes and the final tile index must be independently decoded")

for _, count in ipairs({ 1, 31, 32, 1023, 1024, 4096 }) do
    local encoded = run(1, count)
    if count < 4096 then encoded = encoded .. run(0, 4096 - count) end
    useSquare({ encoded, "", "", "" })
    assert(not Collision.CanStep(0, 1, 0, 0, 0),
        "a positive run of any supported length must preserve the blocked first tile")
    if count < 4096 then
        local x, z = count // 64, count % 64
        local nextX, nextZ = x, z + 1
        if z == 63 then nextX, nextZ = x + 1, z end
        assert(Collision.CanStep(x, z, nextX, nextZ, 0),
            "the tile after a blocked run must remain open")
    end
end
useSquare({ run(0, 4096), "", "", "" })
assert(Collision.CanStep(1, 1, 1, 2, 0),
    "an explicit all-zero run must also be valid open terrain")

local groupCalls = useSquares({
    ["3:3"] = square(), ["4:3"] = square(), ["4:4"] = square(),
    ["127:254"] = square(), ["127:255"] = square(),
})
assert(Collision.CanStep(255, 255, 256, 255, 0)
    and Collision.CanStep(256, 255, 256, 256, 0),
    "adjacent present squares must cross both 4x4 group boundaries")
assert(Collision.CanStep(8191, 16319, 8191, 16320, 0)
    and not Collision.CanStep(8191, 16383, 8191, 16384, 0)
    and not Collision.HasMapSquare(8192, 16383),
    "the highest addressed map square must be present without wrapping its boundary")
assert(groupCalls["data/generated/collision/1_0"] == 1
    and groupCalls["data/generated/collision/31_63"] == 1,
    "loaded groups must be cached across tiles")
assertMaskMatches(256, 255)
assertMaskMatches(8191, 16383)
local missingGroup = useSquares({ ["0:0"] = square() })
assert(not Collision.HasMapSquare(64, 64)
    and not Collision.HasMapSquare(65, 65)
    and missingGroup["data/generated/collision/0_0"] == 1,
    "an absent square inside a loaded group remains absent")
assert(not Collision.HasMapSquare(256, 256)
    and not Collision.HasMapSquare(257, 257)
    and missingGroup["data/generated/collision/1_1"] == 1,
    "failed group loads must also be cached")
useSquare(square({ tile(1, 1, 63) }))
assert(not Collision.CanStep(1, 1, 2, 1, 0)
    and not Collision.CanStep(2, 1, 1, 1, 0),
    "the highest base value preserves terrain and all object flags")
useSquare(square({ tile(1, 1, 63) }), {}, nil, {
    always = { { 1, 1, 0, 2, 1, 0 } }, conditional = {},
})
assert(Collision.CanStep(1, 1, 2, 1, 0)
    and Collision.CanStep(2, 1, 1, 1, 0),
    "explicit overrides can bypass every flag in either direction")
useSquare(square(nil, { tile(1, 1, 15) }))
for _, direction in ipairs({ 5, 6, 7, 8 }) do
    local step = directions[direction]
    assert(not Collision.CanStep(1, 1, 1 + step[1], 1 + step[2], 0),
        "the highest corner value preserves every diagonal flag")
end
assertMaskMatches(1, 1)

useSquare(square(), ordinaryDoor)
assert(not Collision.CanStep(1, 1, 64, 1, 0)
    and not Collision.CanStep(63, 1, 64, 1, 0),
    "ordinary doors cannot open an absent neighboring square")
useSquare(square(), {}, nil, {
    always = { { 63, 1, 0, 64, 1, 0 } }, conditional = {},
})
assert(not Collision.CanStep(63, 1, 64, 1, 0),
    "explicit overrides cannot make an absent square traversable")
useSquare(square(), {}, nil, {
    always = {},
    conditional = { { 63, 1, 0, 64, 1, 0,
        requirement = "ghostsAhoyCompleted" } },
})
assert(not Collision.CanStep(63, 1, 64, 1, 0, ghostsAhoyComplete),
    "a satisfied conditional override cannot open absent coverage")
assertMaskMatches(63, 1, ghostsAhoyComplete)

for _, malformed in ipairs({ "?", "A?", "AA", "Ag", "Aggg", "AhA",
    "AhgE", "AB", "AggEAB", "AgAgAgA" }) do
    local entry = { malformed, "", "", "" }
    useSquare(entry)
    assert(Collision.HasMapSquare(1, 1)
        and not Collision.CanStep(1, 1, 1, 2, 0)
        and Collision.NeighborMask(1, 1, 0) == 0
        and Collision.CanStep(1, 1, 1, 2, 1),
        "invalid RLE must fail its plane closed without poisoning other planes")
    entry[1] = ""
    assert(not Collision.CanStep(1, 1, 1, 2, 0),
        "a failed plane must remain failed until the loader is reset")
    useSquare(entry)
    assert(Collision.CanStep(1, 1, 1, 2, 0),
        "resetting the loader must discard cached failed planes and masks")
end
for _, malformed in ipairs({ "QggE", "PggF" }) do
    useSquare({ "", "", "", "", malformed, "", "", "" })
    assert(not Collision.CanStep(1, 1, 1, 2, 0),
        "invalid corner values or lengths must fail the affected plane closed")
    assert(Collision.CanStep(1, 1, 1, 2, 1))
end
for _, entry in ipairs({
    { "", "", "" }, { "", "", "", "", "" },
    { "", "", "", "", "", "", "" },
    { "", "", "", "", "", "", "", "", "" },
    { [1] = "", [2] = "", [4] = "", [5] = "" },
    { "", "", "", false },
}) do
    useSquare(entry)
    assert(not Collision.HasMapSquare(1, 1)
        and Collision.NeighborMask(1, 1, 0) == 0,
        "wrong entry arity, gaps and nonstrings must invalidate the square")
end
local invalidSquare = { "", "", "" }
useSquare(invalidSquare)
assert(not Collision.HasMapSquare(1, 1))
invalidSquare[4] = ""
assert(not Collision.HasMapSquare(1, 1),
    "malformed square structure must stay cached until loader reset")
useSquare(invalidSquare)
assert(Collision.HasMapSquare(1, 1))

local manifestCalls = {}
Collision._SetLoaderForTests(function(name)
    manifestCalls[name] = (manifestCalls[name] or 0) + 1
    if name == "data/generated/collision/manifest" then return { version = 3 } end
    error("v3 collision shards must not be loaded")
end)
assert(not Collision.HasMapSquare(1, 1)
    and not Collision.HasMapSquare(2, 2)
    and manifestCalls["data/generated/collision/manifest"] == 1,
    "a non-v4 manifest must fail closed without loading old shards")
Collision._SetLoaderForTests(function() error("missing") end)
assert(not Collision.HasMapSquare(1, 1)
    and not Collision.CanStep(1, 1, 2, 1, 0),
    "missing manifest or collision data must not be treated as open terrain")

print("collision tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision")
local Pathfinder = require("src/pathfinder")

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

local ghostsAhoyLocked = { linkRequirements = {
    ghostsAhoyCompleted = false,
} }
local ghostsAhoyComplete = { linkRequirements = {
    ghostsAhoyCompleted = true,
} }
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

local function encodedPlane(nomove, object, retained)
    local plane = { nomove or "", object or "" }
    if retained ~= nil then plane[3] = retained end
    return plane
end

local function useSquare(plane, transports, transportOverrides, collisionOverrides)
    Collision._SetLoaderForTests(function(name)
        if name == "data/generated/map_transports" then return transports or {} end
        if name == "data/curated/physical_links" then
            return transportOverrides or {}
        end
        if name == "data/curated/collision" then
            return collisionOverrides or { always = {}, conditional = {} }
        end
        assert(name == "data/generated/collision/0")
        return { [0] = {
                [0] = plane,
                [1] = encodedPlane(),
                [2] = encodedPlane(),
                [3] = encodedPlane(),
            } }
    end)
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

-- Tile index 66 encoded as a delta from -1: varint 67 => base64 "Qw==".
useSquare(encodedPlane("Qw=="))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "nomove must block entry into a terrain tile")
assert(Collision.CanStep(1, 1, 2, 1, 0), "unblocked cardinal movement should remain available")
assertMaskMatches(1, 1)

-- Tile 65 has EAST and tile 129 has WEST: [66,8,64,2].
useSquare(encodedPlane("", "QghAAg=="))
assert(not Collision.CanStep(1, 1, 2, 1, 0), "directional wall flags must block from both sides")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "QghAAg=="), {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door" },
    { 2, 1, 0, 1, 1, 0, "Door (actions = [\"Open\"]): Door" },
})
assert(Collision.CanStep(1, 1, 2, 1, 0),
    "an ordinary openable door should override its blocking wall flags")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "QghAAg=="), {
    { 1, 1, 0, 2, 1, 0, "Gate (action = Open): Gate" },
    { 2, 1, 0, 1, 1, 0, "Gate (action = Open): Gate" },
})
assert(Collision.CanStep(1, 1, 2, 1, 0)
    and Collision.CanStep(2, 1, 1, 1, 0),
    "an ordinary openable gate should be traversable in both directions")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "QghAAg=="), {}, {
    { 1, 1, 0, 2, 1, 0, "Gate (action = Open): Gate" },
    { 2, 1, 0, 1, 1, 0, "Gate (action = Open): Gate" },
})
assert(Collision.CanStep(1, 1, 2, 1, 0),
    "curated transport overrides must also feed collision traversal")

useSquare(encodedPlane("", "QghAAg=="), {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door (requires key)" },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "a requirement-gated door must remain blocked")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "QghAAg=="), {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door (as penguin)" },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "a special-state door must remain blocked")
assertMaskMatches(1, 1)

-- Tile 66 has the whole-tile object flag: [67,1].
useSquare(encodedPlane("", "QwE="))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "solid object tiles must block entry")
assertMaskMatches(1, 1)

useSquare(encodedPlane())
assert(Collision.CanStep(1, 1, 2, 2, 0), "open diagonal movement should be available")
assertMaskMatches(1, 1)

-- Retained runs are varint pairs (start - previousEnd, length).
useSquare(encodedPlane("", "", ""))
assert(Collision.HasMapSquare(1, 1), "an empty retained plane still has a mapsquare")
assert(not Collision.CanStep(1, 1, 1, 2, 0),
    "an empty retained plane must make every tile unavailable")
assert(Collision.NeighborMask(1, 1, 0) == 0,
    "an unavailable source must have no walking neighbours")
assertMaskMatches(1, 1)

-- [65, 67) and [129, 131) retain a walkable 2x2 square.
useSquare(encodedPlane("", "", "QQI+Ag=="))
assert(Collision.CanStep(1, 1, 1, 2, 0)
    and Collision.CanStep(1, 1, 2, 1, 0)
    and Collision.CanStep(1, 1, 2, 2, 0),
    "retained open tiles must permit cardinal and diagonal movement")
assert(not Collision.CanStep(1, 1, 1, 0, 0),
    "an adjacent omitted tile must remain unavailable")
assertMaskMatches(1, 1)
assertMaskMatches(2, 2)

-- A run can fill all 64 bits of a row, including its sign bit.
useSquare(encodedPlane("", "", "AEA="))
assert(Collision.CanStep(0, 62, 0, 63, 0)
    and Collision.CanStep(0, 63, 0, 62, 0),
    "a fully retained row must include its last tile")
assert(not Collision.CanStep(0, 63, 1, 63, 0),
    "a full row must not retain the adjacent row")
assertMaskMatches(0, 63)

-- [65, 67) and [130, 131) omit the eastern orthogonal corridor.
useSquare(encodedPlane("", "", "QQI/AQ=="))
assert(Collision.CanStep(1, 1, 1, 2, 0),
    "a retained corridor must remain traversable beside a hole")
assert(not Collision.CanStep(1, 1, 2, 1, 0)
    and not Collision.CanStep(1, 1, 2, 2, 0),
    "an omitted orthogonal tile must block both entry and diagonal escape")
assertMaskMatches(1, 1)
assertMaskMatches(1, 2)

useSquare(encodedPlane("", "QghAAg==", "QQI+Ag=="))
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "retaining tiles must not discard their directional wall flags")
assert(Collision.CanStep(1, 1, 1, 2, 0),
    "unwalled retained tiles must remain walkable")
assertMaskMatches(1, 1)

local missingEdge = { 1, 1, 0, 2, 1, 0 }
useSquare(encodedPlane("", "", "QQI/AQ=="), {
    { 1, 1, 0, 2, 1, 0, "Door (actions = [\"Open\"]): Door" },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0),
    "an ordinary open door cannot reopen an omitted tile")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "", "QQI/AQ=="), {}, nil, {
    always = { missingEdge }, conditional = {},
})
assert(not Collision.CanStep(1, 1, 2, 1, 0)
    and not Collision.CanStep(2, 1, 1, 1, 0),
    "a curated override cannot reopen an omitted source or target")
assertMaskMatches(1, 1)

useSquare(encodedPlane("", "", "QQI/AQ=="), {}, nil, {
    always = {},
    conditional = { { 1, 1, 0, 2, 1, 0,
        requirement = "ghostsAhoyCompleted" } },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0, ghostsAhoyComplete),
    "a satisfied conditional override cannot reopen an omitted tile")
assertMaskMatches(1, 1, ghostsAhoyComplete)

Collision._SetLoaderForTests(function() error("missing") end)
assert(not Collision.HasMapSquare(1, 1), "missing mapsquares must be reported")
assert(not Collision.CanStep(1, 1, 2, 1, 0), "missing collision data must not be treated as open terrain")

print("collision tests passed")

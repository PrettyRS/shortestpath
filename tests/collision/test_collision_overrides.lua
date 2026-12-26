package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local Pathfinder = require("src/routing/pathfinder")

local ghostsAhoyLocked = { linkRequirements = { ghostsAhoyCompleted = false } }
local ghostsAhoyComplete = { linkRequirements = { ghostsAhoyCompleted = true } }
-- The generated map is replaced as a unit; fixtures can run before regeneration.
if os.getenv("COLLISION_FIXTURES_ONLY") ~= "1" then
    local bridgeRoute = assert(Pathfinder.Find(3661, 1589, 3652, 1589, {
        neighborMask = function(x, z)
            return Collision.NeighborMask(x, z, 0)
        end,
    }))
    assert(#bridgeRoute == 10, "the Amberfell bridge override must provide the direct nine-tile crossing")
    for index, tile in ipairs(bridgeRoute) do
        assert(tile.x == 3662 - index and tile.z == 1589, "the Amberfell bridge route must remain on its narrow deck")
    end

    assert(
        Collision.CanStep(3480, 9836, 3480, 9837, 0) and Collision.CanStep(3480, 9837, 3480, 9836, 0),
        "the Canifis tunnel fake wall must be traversable north and south"
    )
    local canifisTunnelRoute = assert(Pathfinder.Find(3477, 9845, 3500, 9811, {
        neighborMask = function(x, z)
            return Collision.NeighborMask(x, z, 0)
        end,
    }))
    local crossedFakeWall = false
    for index = 2, #canifisTunnelRoute do
        local previous = canifisTunnelRoute[index - 1]
        local tile = canifisTunnelRoute[index]
        if previous.x == 3480 and previous.z == 9837 and tile.x == 3480 and tile.z == 9836 then
            crossedFakeWall = true
            break
        end
    end
    assert(crossedFakeWall, "the Canifis tunnel route must walk south through its fake wall")

    assert(
        Collision.CanStep(2120, 5098, 2120, 5099, 0) and Collision.CanStep(2120, 5099, 2120, 5098, 0),
        "the Braindeath Island gate must be traversable north and south"
    )

    assert(
        Collision.CanStep(2840, 10361, 2841, 10361, 0) and Collision.CanStep(2841, 10361, 2840, 10361, 0),
        "Jhallan's cave entrance must be traversable east and west"
    )

    assert(
        not Collision.CanStep(3659, 3509, 3659, 3508, 0, ghostsAhoyLocked),
        "the north Port Phasmatys barrier must remain blocked before Ghosts Ahoy"
    )
    assert(
        Collision.CanStep(3659, 3509, 3659, 3508, 0, ghostsAhoyComplete)
            and Collision.CanStep(3659, 3508, 3659, 3509, 0, ghostsAhoyComplete),
        "the north Port Phasmatys barrier must open in both directions after Ghosts Ahoy"
    )
    assert(
        Collision.CanStep(3651, 3486, 3652, 3486, 0, ghostsAhoyComplete)
            and Collision.CanStep(3652, 3486, 3651, 3486, 0, ghostsAhoyComplete),
        "the west Port Phasmatys barrier must open in both directions after Ghosts Ahoy"
    )
    local lockedNorthMask = Collision.NeighborMask(3659, 3509, 0, ghostsAhoyLocked)
    local openNorthMask = Collision.NeighborMask(3659, 3509, 0, ghostsAhoyComplete)
    assert(lockedNorthMask ~= openNorthMask, "collision masks must be cached separately for runtime requirements")
end

print("collision overrides tests passed")

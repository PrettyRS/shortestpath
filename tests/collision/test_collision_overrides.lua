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

    -- Cache-extracted Lumbridge, Draynor, and Falador stiles must cross directly without static leakage.
    for _, stile in ipairs({
        { 3199, 3286, 3199, 3287, "Fred the Farmer's sheep field stile" },
        { 3181, 3299, 3182, 3299, "Lumbridge northwest farm west stile" },
        { 3194, 3307, 3194, 3308, "Lumbridge northwest farm north stile" },
        { 3240, 3303, 3241, 3303, "Lumbridge northeast cow field stile" },
        { 3241, 3293, 3242, 3293, "Lumbridge east cow field west stile" },
        { 3246, 3277, 3246, 3278, "Lumbridge east cow field south stile" },
        { 3255, 3298, 3255, 3299, "Lumbridge east-to-northeast cow field stile" },
    }) do
        assert(
            Collision.CanStep(stile[1], stile[2], stile[3], stile[4], 0)
                and Collision.CanStep(stile[3], stile[4], stile[1], stile[2], 0),
            stile[5] .. " must be traversable in both directions"
        )
        assert(
            not Collision.CanStep(stile[1], stile[2], stile[3], stile[4], 0, { movementMode = "static" }),
            stile[5] .. " must remain blocked in static movement mode"
        )
    end
    assert(
        not Collision.CanStep(3198, 3286, 3198, 3287, 0),
        "the plain fence west of Fred the Farmer's stile must remain blocked"
    )
    local faladorCabbageRoute = assert(Pathfinder.Find(3063, 3281, 3063, 3284, {
        neighborMask = function(x, z)
            return Collision.NeighborMask(x, z, 0)
        end,
    }))
    assert(#faladorCabbageRoute == 4, "the Falador cabbage patch stile must cross directly in three steps")

    -- Cache-extracted named doors, Havenhythe doors/gates, and loose railings must open while guild doors stay locked.
    for _, passage in ipairs({
        { 3239, 3209, 3240, 3209, "Lumbridge Church door" },
        { 3000, 3177, 3001, 3177, "Port Sarim Church door" },
        { 2964, 3338, 2965, 3338, "Falador White Knights' Castle door" },
        { 2661, 3500, 2662, 3500, "McGrubor's Wood loose railing" },
        { 3488, 1469, 3488, 1470, "Havenhythe house door" },
        { 3523, 1486, 3524, 1486, "Havenhythe farm gate" },
    }) do
        assert(
            Collision.CanStep(passage[1], passage[2], passage[3], passage[4], 0)
                and Collision.CanStep(passage[3], passage[4], passage[1], passage[2], 0),
            passage[5] .. " must be traversable in both directions"
        )
        assert(
            not Collision.CanStep(passage[1], passage[2], passage[3], passage[4], 0, { movementMode = "static" }),
            passage[5] .. " must remain blocked in static movement mode"
        )
    end
    assert(
        not Collision.CanStep(3191, 3362, 3191, 3363, 0),
        "quest-gated guild doors like the Champions' Guild must remain blocked"
    )

    -- Conditional guild doors, quest gates/fences, and the 61-Agility Gnome river stile.
    for _, gated in ipairs({
        { 3191, 3362, 3191, 3363, "championsGuild", "Champions' Guild door" },
        { 2935, 3291, 2935, 3292, "craftingGuild", "Crafting Guild north door" },
        { 2937, 3272, 2938, 3272, "craftingGuild", "Crafting Guild east door" },
        { 2584, 3087, 2585, 3087, "magicGuild", "Magic Guild west door" },
        { 2596, 3088, 2597, 3088, "magicGuild", "Magic Guild east door" },
        { 2613, 3386, 2613, 3387, "fishingGuild", "Fishing Guild gate" },
        { 2613, 3395, 2613, 3396, "fishingGuild", "Fishing Guild door" },
        { 2876, 3542, 2877, 3542, "warriorsGuild", "Warriors' Guild door" },
        { 2728, 3349, 2728, 3350, "legendsQuestStarted", "Legends' Guild outer gate" },
        { 2728, 3373, 2728, 3374, "legendsGuild", "Legends' Guild main door" },
        { 2867, 2952, 2868, 2952, "shiloVillageCompleted", "Shilo Village wooden gate" },
        { 2874, 2952, 2875, 2952, "shiloVillageCompleted", "Shilo Village metal gate" },
        { 2876, 2952, 2877, 2952, "shiloVillageCompleted", "Shilo Village broken cart" },
        { 2343, 3662, 2343, 3663, "swanSongCompleted", "Piscatoris colony gate" },
        { 2549, 3027, 2549, 3028, "watchtowerStarted", "Gu'Tanoth city gate" },
        { 2522, 3375, 2523, 3375, "biohazardStarted", "Combat Training Camp loose railing" },
        { 2541, 3331, 2542, 3331, "biohazardStarted", "Ardougne Biohazard fence" },
        { 3622, 3364, 3623, 3364, "branchesOfDarkmeyerStarted", "Darkmeyer Arboretum door" },
        { 3606, 3341, 3607, 3341, "branchesOfDarkmeyerStarted", "Darkmeyer metal door" },
        { 2379, 3467, 2380, 3467, "agility61", "Tree Gnome Stronghold river stile" },
    }) do
        local locked = { linkRequirements = { [gated[5]] = false } }
        local unlocked = { linkRequirements = { [gated[5]] = true } }
        assert(
            not Collision.CanStep(gated[1], gated[2], gated[3], gated[4], 0, locked),
            gated[6] .. " must remain blocked when requirement is unmet"
        )
        assert(
            Collision.CanStep(gated[1], gated[2], gated[3], gated[4], 0, unlocked)
                and Collision.CanStep(gated[3], gated[4], gated[1], gated[2], 0, unlocked),
            gated[6] .. " must open in both directions when requirement is met"
        )
        assert(
            not Collision.CanStep(gated[1], gated[2], gated[3], gated[4], 0, {
                movementMode = "static",
                linkRequirements = { [gated[5]] = true },
            }),
            gated[6] .. " must remain blocked in static movement mode"
        )
    end
end

print("collision overrides tests passed")

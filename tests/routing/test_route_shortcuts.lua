package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")

do
    for _, endpoints in ipairs({ { 3429, 3436 }, { 3436, 3429 } }) do
        local job = assert(RoutePlanner.Start(2474, endpoints[1], 0, 2474, endpoints[2], 0, {
            useLodestones = false,
            neighborMask = function(x, z, level)
                return Collision.NeighborMask(x, z, level)
            end,
        }))
        assert(
            job.linkCount == 0 and job.transport == nil,
            "walking around the Stronghold log must not use an agility-course shortcut"
        )
        local route
        for _ = 1, 32 do
            local routeError, done
            route, routeError, done = RoutePlanner.Step(job, 1024)
            assert(not routeError, routeError)
            if done then break end
        end
        assert(
            route and route[#route].x == 2474 and route[#route].z == endpoints[2],
            "both sides of the Stronghold log must remain reachable by walking"
        )
        for index = 2, #route do
            local before, after = route[index - 1], route[index]
            assert(
                not after.transition and Collision.CanStep(before.x, before.z, after.x, after.z, 0),
                "the Stronghold detour must walk around the log using real collision"
            )
        end
    end
end
local meiyerditchJob = assert(RoutePlanner.Start(3605, 3161, 1, 3588, 3173, 0, {
    useBoatTransports = false,
    useLodestones = false,
    maxVisitedTiles = 4096,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(meiyerditchJob.linkCount == 3, "the Meiyerditch dock route should schedule all three required obstacles")
local meiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    meiyerditchRoute, routeError, done = RoutePlanner.Step(meiyerditchJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
assert(
    meiyerditchRoute
        and meiyerditchRoute[#meiyerditchRoute].x == 3588
        and meiyerditchRoute[#meiyerditchRoute].z == 3173
        and meiyerditchRoute[#meiyerditchRoute].level == 0,
    "the assembled Meiyerditch route should reach the city side of the floor"
)
local expectedMeiyerditchTransitions = {
    "Jump-onto Rock",
    "Climb-up Rock",
    "Climb-down Floor",
}
local meiyerditchTransitionIndex = 1
for _, tile in ipairs(meiyerditchRoute) do
    if tile.transition then
        assert(
            tile.transition.kind == expectedMeiyerditchTransitions[meiyerditchTransitionIndex],
            "the Meiyerditch dock transitions should retain their action order"
        )
        meiyerditchTransitionIndex = meiyerditchTransitionIndex + 1
    end
end
assert(meiyerditchTransitionIndex == 4, "the Meiyerditch dock route should retain each anchored transition")

local icyeneToMeiyerditchJob = assert(RoutePlanner.Start(3683, 3180, 0, 3611, 3191, 0, {
    completedQuests = {
        ["The Darkness of Hallowvale"] = true,
    },
    startedQuests = {
        ["The Lord of Vampyrium"] = true,
    },
    useBoatTransports = true,
    useLodestones = false,
    maxVisitedTiles = 4096,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(
    icyeneToMeiyerditchJob.transport
        and icyeneToMeiyerditchJob.transport.name == "Icyene Graveyard to Meiyerditch via Burgh de Rott",
    "Icyene Graveyard should route to Meiyerditch through both boat rides"
)
local icyeneToMeiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    icyeneToMeiyerditchRoute, routeError, done = RoutePlanner.Step(icyeneToMeiyerditchJob, 128)
    assert(not routeError, routeError)
    if done then break end
end
assert(
    icyeneToMeiyerditchRoute
        and icyeneToMeiyerditchRoute[#icyeneToMeiyerditchRoute].x == 3611
        and icyeneToMeiyerditchRoute[#icyeneToMeiyerditchRoute].z == 3191,
    "the Icyene boat chain should resolve the requested Meiyerditch destination"
)
local boatTransitionNames = {}
for _, tile in ipairs(icyeneToMeiyerditchRoute) do
    if tile.transition and tile.transition.transportID == "boats" then
        boatTransitionNames[#boatTransitionNames + 1] = tile.transition.name
    end
end
assert(
    #boatTransitionNames == 2
        and boatTransitionNames[1] == "Icyene Graveyard to Burgh de Rott"
        and boatTransitionNames[2] == "Burgh de Rott to Meiyerditch",
    "the resolved route should anchor both required Myreque boat interactions"
)

local burghToNorthernMeiyerditchJob = assert(RoutePlanner.Start(3531, 3177, 0, 3617, 3249, 0, {
    completedQuests = {
        ["The Darkness of Hallowvale"] = true,
    },
    startedQuests = {
        ["The Lord of Vampyrium"] = true,
    },
    useBoatTransports = true,
    useLodestones = false,
    maxVisitedTiles = 10000,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(
    burghToNorthernMeiyerditchJob.transport
        and burghToNorthernMeiyerditchJob.transport.name == "Burgh de Rott to Meiyerditch",
    "a northern Meiyerditch target must not misuse the featureless Icyene landing"
)
local burghToNorthernMeiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    burghToNorthernMeiyerditchRoute, routeError, done = RoutePlanner.Step(burghToNorthernMeiyerditchJob, 256)
    assert(not routeError, routeError)
    if done then break end
end
assert(
    burghToNorthernMeiyerditchRoute
        and burghToNorthernMeiyerditchRoute[#burghToNorthernMeiyerditchRoute].x == 3617
        and burghToNorthernMeiyerditchRoute[#burghToNorthernMeiyerditchRoute].z == 3249,
    "the full Burgh-to-northern-Meiyerditch obstacle route should resolve"
)

local meiyerditchEscapeJob = assert(RoutePlanner.Start(3590, 3331, 0, 3545, 3309, 0, {
    minimumTeleportDistance = 0,
    unlockedLodestones = { Canifis = true },
    useSpellbookTeleports = false,
    useBoatTransports = false,
    linkRequirements = {
        templeTrekkingRewardShortcut = true,
    },
    maxVisitedTiles = 20000,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(
    meiyerditchEscapeJob.transport
        and meiyerditchEscapeJob.transport.id == "lodestones"
        and meiyerditchEscapeJob.transport.name == "Canifis",
    "an unreachable nearby target should be routable via the Canifis lodestone"
)
local meiyerditchEscapeRoute
for _ = 1, 300 do
    local routeError, done
    meiyerditchEscapeRoute, routeError, done = RoutePlanner.Step(meiyerditchEscapeJob, 256)
    assert(not routeError, routeError)
    if done then break end
end
assert(
    meiyerditchEscapeRoute
        and meiyerditchEscapeRoute[#meiyerditchEscapeRoute].x == 3545
        and meiyerditchEscapeRoute[#meiyerditchEscapeRoute].z == 3309,
    "the Canifis and Temple Trekking shortcut route should reach lower Morytania"
)

for _, case in ipairs({
    { "Lumbridge east cow pen west stile", 3240, 3293, 0, 3245, 3293, 0, 6 },
    { "Lumbridge east-to-northeast cow pen stile", 3255, 3295, 0, 3255, 3302, 0, 8 },
    { "Fred the Farmer's sheep field stile", 3199, 3285, 0, 3199, 3289, 0, 5 },
    { "Falador cabbage patch stile", 3063, 3281, 0, 3063, 3284, 0, 4 },
    { "Falador south farm stile", 3042, 3305, 0, 3045, 3305, 0, 4 },
    { "Shantay Pass direct walking", 3304, 3118, 0, 3304, 3114, 0, 6 },
    { "Lumbridge Church door", 3238, 3209, 0, 3241, 3209, 0, 4 },
    { "McGrubor's Wood loose railing", 2660, 3500, 0, 2663, 3500, 0, 4 },
    { "Havenhythe house door", 3488, 1468, 0, 3488, 1472, 0, 5 },
    { "Havenhythe ladder up", 3437, 1541, 0, 3436, 1541, 1, 3 },
    { "Havenhythe ladder down", 3436, 1541, 1, 3437, 1542, 0, 4 },
}) do
    local stileJob = assert(RoutePlanner.Start(case[2], case[3], case[4], case[5], case[6], case[7], {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        maxVisitedTiles = 256,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }))
    local stileRoute
    for _ = 1, 32 do
        local routeError, done
        stileRoute, routeError, done = RoutePlanner.Step(stileJob, 128)
        assert(not routeError, routeError)
        if done then break end
    end
    assert(
        stileRoute
            and #stileRoute == case[8]
            and stileRoute[#stileRoute].x == case[5]
            and stileRoute[#stileRoute].z == case[6]
            and stileRoute[#stileRoute].level == case[7],
        case[1] .. " should route directly without detouring"
    )
end

print("route shortcuts tests passed")

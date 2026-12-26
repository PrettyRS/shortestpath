package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")

for _, provider in ipairs({ AncientSpellbook, LunarSpellbook }) do
    for _, destination in ipairs(provider.destinations) do
        assert(
            MapLinks.FeatureAt(destination.x, destination.z, destination.level) ~= nil,
            destination.name .. " must land in routable map feature data"
        )
    end
end

local ancientSources = AncientSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = { ["Kharyrll Teleport"] = true },
    },
})
assert(
    #ancientSources == 1
        and ancientSources[1].transport.id == "ancient_spellbook"
        and ancientSources[1].transport.instruction == "Cast Kharyrll Teleport",
    "Ancient Magicks teleports must be exposed by their own provider"
)
local lunarSources = LunarSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = { ["Catherby Teleport"] = true },
    },
})
assert(
    #lunarSources == 1
        and lunarSources[1].transport.id == "lunar_spellbook"
        and lunarSources[1].transport.instruction == "Cast Catherby Teleport",
    "Lunar teleports must be exposed by their own provider"
)

for _, provider in ipairs({
    StandardSpellbook,
    AncientSpellbook,
    LunarSpellbook,
}) do
    local options = {
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {},
    }
    assert(not provider.IsEnabled({
        directDistance = 100,
        minimumTransportDistance = 100,
        options = options,
    }), provider.id .. " should respect the teleport-radius boundary")
    assert(
        provider.IsEnabled({
            directDistance = 101,
            minimumTransportDistance = 100,
            options = options,
        }),
        provider.id .. " should remain available beyond the teleport radius"
    )
end

local kharyrllJob = assert(RoutePlanner.Start(3000, 3000, 0, 3490, 3470, 0, {
    useLodestones = false,
    useSpellbookTeleports = true,
    availableSpellbookTeleports = { ["Kharyrll Teleport"] = true },
    neighborMask = function() return 0xFF end,
}))
assert(
    kharyrllJob.transport and kharyrllJob.transport.id == "ancient_spellbook",
    "the route planner catalog must include castable Ancient Magicks teleports"
)
local moonclanJob = assert(RoutePlanner.Start(3000, 3000, 0, 2115, 3915, 0, {
    useLodestones = false,
    useSpellbookTeleports = true,
    availableSpellbookTeleports = { ["Moonclan Teleport"] = true },
    neighborMask = function() return 0xFF end,
}))
assert(
    moonclanJob.transport and moonclanJob.transport.id == "lunar_spellbook",
    "the route planner catalog must include castable Lunar teleports"
)

local unlabeledTargetX, unlabeledTargetZ = 2605, 3220
assert(
    MapLinks.FeatureAt(unlabeledTargetX, unlabeledTargetZ, 0) == nil,
    "the regression target must not have map-link feature metadata"
)
local unlabeledTargetJob = assert(RoutePlanner.Start(3000, 3000, 0, unlabeledTargetX, unlabeledTargetZ, 0, {
    useLodestones = false,
    useSpellbookTeleports = true,
    availableSpellbookTeleports = {
        ["Kandarin Monastery Teleport"] = true,
    },
    neighborMask = function() return 0xFF end,
}))
assert(
    unlabeledTargetJob.transport and unlabeledTargetJob.transport.name == "Kandarin Monastery Teleport",
    "an unlabeled target should still select its useful transport"
)
local sourceRegionWalkingJob = assert(RoutePlanner.Start(3000, 3000, 0, unlabeledTargetX, unlabeledTargetZ, 0, {
    useLodestones = false,
    useSpellbookTeleports = true,
    availableSpellbookTeleports = {
        ["Kandarin Monastery Teleport"] = true,
    },
    preferDirectWalking = true,
    neighborMask = function() return 0xFF end,
}))
assert(
    sourceRegionWalkingJob.transport == nil and sourceRegionWalkingJob.linkCount == 0,
    "a destination present in the current source region should walk directly"
)
local unlabeledTargetRoute
for _ = 1, 100 do
    local routeError, done
    unlabeledTargetRoute, routeError, done = RoutePlanner.Step(unlabeledTargetJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
assert(
    unlabeledTargetRoute
        and unlabeledTargetRoute[#unlabeledTargetRoute].x == unlabeledTargetX
        and unlabeledTargetRoute[#unlabeledTargetRoute].z == unlabeledTargetZ,
    "a transport route must draw from its landing to an unlabeled final target"
)
assert(
    unlabeledTargetRoute[#unlabeledTargetRoute - 1].transition,
    "the final target must be appended after the transport transition"
)

local camelotOverCatherbyJob = assert(RoutePlanner.Start(3200, 3200, 0, 2760, 3480, 0, {
    unlockedLodestones = { Catherby = true },
    useSpellbookTeleports = true,
    availableSpellbookTeleports = {
        ["Camelot Teleport"] = true,
    },
    neighborMask = function() return 0xFF end,
}))
assert(
    camelotOverCatherbyJob.transport and camelotOverCatherbyJob.transport.name == "Camelot Teleport",
    "an available Camelot Teleport must beat the farther Catherby lodestone"
)

local job = assert(RoutePlanner.Start(2925, 3259, 0, 2926, 3258, 1, {
    maxRouteTiles = 64,
    maxVisitedTiles = 4096,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(job.linkCount == 1)

local route
for _ = 1, 100 do
    local routeError, done
    route, routeError, done = RoutePlanner.Step(job, 16)
    assert(not routeError, routeError)
    if done then break end
end

assert(route and #route >= 3)
assert(route[1].level == 0 and route[#route].level == 1)
local transitionCount = 0
for _, tile in ipairs(route) do
    if tile.transition then transitionCount = transitionCount + 1 end
end
assert(transitionCount == 1, "the assembled route should retain one map-link boundary")

local lodestoneJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    neighborMask = function() return 0xFF end,
}))
assert(
    lodestoneJob.transport and lodestoneJob.transport.id == "lodestones" and lodestoneJob.transport.name == "Lumbridge",
    "a long route should select the closest useful lodestone"
)

local lodestoneRoute
for _ = 1, 100 do
    local routeError, done
    lodestoneRoute, routeError, done = RoutePlanner.Step(lodestoneJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
assert(lodestoneRoute and lodestoneRoute[2].transition)
assert(lodestoneRoute[2].transition.kind == "Lodestone teleport")
assert(lodestoneRoute[2].transition.name == "Lumbridge")

local radiusLimitedJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    minimumTeleportDistance = 156,
    neighborMask = function() return 0xFF end,
}))
assert(not radiusLimitedJob.transport, "a destination on the configured radius boundary should remain walking-only")

local outsideRadiusJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    minimumTeleportDistance = 155,
    neighborMask = function() return 0xFF end,
}))
assert(
    outsideRadiusJob.transport and outsideRadiusJob.transport.name == "Lumbridge",
    "lodestones should remain eligible just beyond the configured walking radius"
)

local walkingJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    useLodestones = false,
    neighborMask = function() return 0xFF end,
}))
assert(not walkingJob.transport, "the UI toggle must disable lodestone routing")

local lockedLodestoneJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    unlockedLodestones = {},
    neighborMask = function() return 0xFF end,
}))
assert(not lockedLodestoneJob.transport, "a lodestone absent from the character's unlock set must not be suggested")

local expensiveTeleportJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    transportTimes = { lodestones = 1000 },
    neighborMask = function() return 0xFF end,
}))
assert(not expensiveTeleportJob.transport, "configured transport times should participate in route selection")

print("route catalog tests passed")

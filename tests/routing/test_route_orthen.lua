package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local Lodestones = require("src/transports/lodestones")
local OrthenDevices = require("src/transports/orthen_devices")

local orthenUnlocks, orthenUnlockState = OrthenDevices.ReadUnlocks({
    VarPlayer = {
        arch_research_orthen_portals_1_completed = { value = 1 },
        arch_research_orthen_portals_2_completed = { value = 1 },
        arch_research_orthen_portals_3_completed = { value = 0 },
    },
})
assert(
    orthenUnlockState == "variables"
        and orthenUnlocks["Base Camp"]
        and orthenUnlocks.Crypt
        and orthenUnlocks.Outpost
        and orthenUnlocks["Ritual Site"]
        and not orthenUnlocks["Xolo City"],
    "Orthen research varbits should progressively unlock the device network"
)
local baselineOrthenUnlocks, baselineOrthenState = OrthenDevices.ReadUnlocks({ VarPlayer = {} })
assert(
    baselineOrthenState == "partial" and baselineOrthenUnlocks["Base Camp"] and baselineOrthenUnlocks.Crypt,
    "temporarily unavailable research varbits must not hide baseline devices"
)
local orthenSources = OrthenDevices.GetSources({
    options = { availableOrthenDevices = orthenUnlocks },
})
assert(#orthenSources == 12, "four unlocked Orthen devices should expose every directed connection")
local baseToRitual
for _, source in ipairs(orthenSources) do
    if source.transport.name == "Base Camp to Ritual Site" then
        baseToRitual = source
        break
    end
end
assert(
    baseToRitual
        and OrthenDevices.destinations[1].x == 5444
        and OrthenDevices.destinations[1].z == 2338
        and baseToRitual.originX == 5446
        and baseToRitual.originZ == 2337
        and baseToRitual.x == 1126
        and baseToRitual.z == 204
        and baseToRitual.level == 1
        and baseToRitual.transport.instruction == "Use the Orthen teleportation device to travel to Ritual Site",
    "Orthen sources should preserve their interaction and destination coordinates"
)
local orthenJob = assert(RoutePlanner.Start(5431, 2338, 0, 5318, 2405, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = true,
    availableOrthenDevices = baselineOrthenUnlocks,
    minimumTeleportDistance = 0,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
local orthenRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(orthenJob, 256)
    assert(not routeError, routeError)
    if done then
        orthenRoute = route
        break
    end
end
assert(
    orthenRoute and orthenJob.transport.id == "orthen_devices" and orthenJob.transport.name == "Base Camp to Crypt",
    "a route from beside Base Camp to beside Crypt should use the devices"
)
local nearbyOrthenJob = assert(RoutePlanner.Start(5445, 2334, 0, 5314, 2405, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = true,
    availableOrthenDevices = baselineOrthenUnlocks,
    minimumTeleportDistance = 0,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
local nearbyOrthenRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(nearbyOrthenJob, 256)
    assert(not routeError, routeError)
    if done then
        nearbyOrthenRoute = route
        break
    end
end
assert(
    nearbyOrthenRoute
        and nearbyOrthenJob.transport.id == "orthen_devices"
        and nearbyOrthenJob.transport.name == "Base Camp to Crypt",
    "the live Base Camp-to-Crypt coordinates should use the devices"
)
local outpostJob = assert(RoutePlanner.Start(5314, 2405, 0, 5617, 2494, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = true,
    availableOrthenDevices = orthenUnlocks,
    minimumTeleportDistance = 0,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(
    outpostJob.transport.id == "orthen_devices" and outpostJob.transport.name == "Crypt to Outpost",
    "a route near the Outpost should select its device"
)
local outpostTransition = outpostJob.legs[1].transition
assert(
    outpostTransition
        and outpostTransition.destinationX == 5584
        and outpostTransition.destinationZ == 2529
        and outpostTransition.walkDestinationX == 5585
        and outpostTransition.walkDestinationZ == 2529,
    "Outpost routing should score from a labelled anchor and resume at the observed landing tile"
)
local outpostRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(outpostJob, 256)
    assert(not routeError, routeError)
    if done then
        outpostRoute = route
        break
    end
end
assert(
    outpostRoute and outpostRoute[#outpostRoute].x == 5617 and outpostRoute[#outpostRoute].z == 2494,
    "the Outpost route should remain walkable after teleporting"
)
local ritualSiteJob = assert(RoutePlanner.Start(5518, 2206, 0, 5445, 2334, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = true,
    availableOrthenDevices = orthenUnlocks,
    minimumTeleportDistance = 0,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}))
assert(
    ritualSiteJob.transport.id == "orthen_devices"
        and ritualSiteJob.transport.name == "Ritual Site to Base Camp"
        and ritualSiteJob.legs[1].transition.kind == "Climb-down Moksha ritual site stairs",
    "the missing Moksha entrance link should make its device usable from Anachronia"
)
local ritualSiteRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(ritualSiteJob, 256)
    assert(not routeError, routeError)
    if done then
        ritualSiteRoute = route
        break
    end
end
assert(
    ritualSiteRoute and ritualSiteRoute[#ritualSiteRoute].x == 5445 and ritualSiteRoute[#ritualSiteRoute].z == 2334,
    "the Ritual Site device route should remain walkable across both levels"
)

do
    local anachroniaLodestone
    for _, destination in ipairs(Lodestones.destinations) do
        if destination.name == "Anachronia" then
            anachroniaLodestone = destination
            break
        end
    end
    assert(
        anachroniaLodestone
            and anachroniaLodestone.x == 5431
            and anachroniaLodestone.z == 2338
            and anachroniaLodestone.level == 0
            and MapLinks.FeatureAt(anachroniaLodestone.x, anachroniaLodestone.z, anachroniaLodestone.level)
                == "0_27537",
        "the Anachronia lodestone must use its routable arrival CoordGrid"
    )

    local lodestoneToRitualSiteJob = assert(RoutePlanner.Start(3055, 3310, 0, 5484, 2190, 0, {
        useLodestones = true,
        unlockedLodestones = { Anachronia = true },
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        useOrthenDevices = true,
        availableOrthenDevices = orthenUnlocks,
        useMagicCarpets = false,
        minimumTeleportDistance = 0,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }))
    assert(
        lodestoneToRitualSiteJob.transport
            and lodestoneToRitualSiteJob.transport.id == "orthen_devices"
            and lodestoneToRitualSiteJob.transport.name == "Base Camp to Ritual Site"
            and #lodestoneToRitualSiteJob.legs == 4
            and lodestoneToRitualSiteJob.legs[1].transition.kind == "Lodestone teleport"
            and lodestoneToRitualSiteJob.legs[2].transition.kind == "Orthen teleportation device"
            and lodestoneToRitualSiteJob.legs[3].transition.kind == "Climb-up Moksha ritual site stairs",
        "Anachronia lodestone routing should chain through the Ritual Site device and exit"
    )
end

print("route orthen tests passed")

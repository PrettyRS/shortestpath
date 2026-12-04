package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision")
local MapLinks = require("src/map_links")
local RoutePlanner = require("src/route_planner")
local Lodestones = require("src/transports/lodestones")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")
local Boats = require("src/transports/boats")
local SpiritTrees = require("src/transports/spirit_trees")
local FairyRings = require("src/transports/fairy_rings")
local OrthenDevices = require("src/transports/orthen_devices")
local MagicCarpets = require("src/transports/magic_carpets")
local SpellbookScanner = require("src/transports/spellbook_scanner")

do
    for _, endpoints in ipairs({ { 3429, 3436 }, { 3436, 3429 } }) do
        local job = assert(RoutePlanner.Start(
            2474, endpoints[1], 0, 2474, endpoints[2], 0, {
                useLodestones = false,
                neighborMask = function(x, z, level)
                    return Collision.NeighborMask(x, z, level)
                end,
            }))
        assert(job.linkCount == 0 and job.transport == nil,
            "walking around the Stronghold log must not use an agility-course shortcut")
        local route
        for _ = 1, 32 do
            local routeError, done
            route, routeError, done = RoutePlanner.Step(job, 1024)
            assert(not routeError, routeError)
            if done then break end
        end
        assert(route and route[#route].x == 2474
            and route[#route].z == endpoints[2],
            "both sides of the Stronghold log must remain reachable by walking")
        for index = 2, #route do
            local before, after = route[index - 1], route[index]
            assert(not after.transition
                and Collision.CanStep(before.x, before.z, after.x, after.z, 0),
                "the Stronghold detour must walk around the log using real collision")
        end
    end
end

local orthenUnlocks, orthenUnlockState = OrthenDevices.ReadUnlocks({ VarPlayer = {
    arch_research_orthen_portals_1_completed = { value = 1 },
    arch_research_orthen_portals_2_completed = { value = 1 },
    arch_research_orthen_portals_3_completed = { value = 0 },
} })
assert(orthenUnlockState == "variables"
    and orthenUnlocks["Base Camp"] and orthenUnlocks.Crypt
    and orthenUnlocks.Outpost and orthenUnlocks["Ritual Site"]
    and not orthenUnlocks["Xolo City"],
    "Orthen research varbits should progressively unlock the device network")
local baselineOrthenUnlocks, baselineOrthenState =
    OrthenDevices.ReadUnlocks({ VarPlayer = {} })
assert(baselineOrthenState == "partial"
    and baselineOrthenUnlocks["Base Camp"]
    and baselineOrthenUnlocks.Crypt,
    "temporarily unavailable research varbits must not hide baseline devices")
local orthenSources = OrthenDevices.GetSources({
    options = { availableOrthenDevices = orthenUnlocks },
})
assert(#orthenSources == 12,
    "four unlocked Orthen devices should expose every directed connection")
local baseToRitual
for _, source in ipairs(orthenSources) do
    if source.transport.name == "Base Camp to Ritual Site" then
        baseToRitual = source
        break
    end
end
assert(baseToRitual
    and OrthenDevices.destinations[1].x == 5444
    and OrthenDevices.destinations[1].z == 2338
    and baseToRitual.originX == 5446 and baseToRitual.originZ == 2337
    and baseToRitual.x == 1126 and baseToRitual.z == 204
    and baseToRitual.level == 1
    and baseToRitual.transport.instruction
        == "Use the Orthen teleportation device to travel to Ritual Site",
    "Orthen sources should preserve their interaction and destination coordinates")
local orthenJob = assert(RoutePlanner.Start(
    5431, 2338, 0, 5318, 2405, 0, {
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
assert(orthenRoute and orthenJob.transport.id == "orthen_devices"
    and orthenJob.transport.name == "Base Camp to Crypt",
    "a route from beside Base Camp to beside Crypt should use the devices")
local nearbyOrthenJob = assert(RoutePlanner.Start(
    5445, 2334, 0, 5314, 2405, 0, {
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
assert(nearbyOrthenRoute
    and nearbyOrthenJob.transport.id == "orthen_devices"
    and nearbyOrthenJob.transport.name == "Base Camp to Crypt",
    "the live Base Camp-to-Crypt coordinates should use the devices")
local outpostJob = assert(RoutePlanner.Start(
    5314, 2405, 0, 5617, 2494, 0, {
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
assert(outpostJob.transport.id == "orthen_devices"
    and outpostJob.transport.name == "Crypt to Outpost",
    "a route near the Outpost should select its device")
local outpostTransition = outpostJob.legs[1].transition
assert(outpostTransition
    and outpostTransition.destinationX == 5584
    and outpostTransition.destinationZ == 2529
    and outpostTransition.walkDestinationX == 5585
    and outpostTransition.walkDestinationZ == 2529,
    "Outpost routing should score from a labelled anchor and resume at the observed landing tile")
local outpostRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(outpostJob, 256)
    assert(not routeError, routeError)
    if done then
        outpostRoute = route
        break
    end
end
assert(outpostRoute and outpostRoute[#outpostRoute].x == 5617
    and outpostRoute[#outpostRoute].z == 2494,
    "the Outpost route should remain walkable after teleporting")
local ritualSiteJob = assert(RoutePlanner.Start(
    5518, 2206, 0, 5445, 2334, 0, {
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
assert(ritualSiteJob.transport.id == "orthen_devices"
    and ritualSiteJob.transport.name == "Ritual Site to Base Camp"
    and ritualSiteJob.legs[1].transition.kind
        == "Climb-down Moksha ritual site stairs",
    "the missing Moksha entrance link should make its device usable from Anachronia")
local ritualSiteRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(ritualSiteJob, 256)
    assert(not routeError, routeError)
    if done then
        ritualSiteRoute = route
        break
    end
end
assert(ritualSiteRoute and ritualSiteRoute[#ritualSiteRoute].x == 5445
    and ritualSiteRoute[#ritualSiteRoute].z == 2334,
    "the Ritual Site device route should remain walkable across both levels")

do
    local anachroniaLodestone
    for _, destination in ipairs(Lodestones.destinations) do
        if destination.name == "Anachronia" then
            anachroniaLodestone = destination
            break
        end
    end
    assert(anachroniaLodestone
        and anachroniaLodestone.x == 5431
        and anachroniaLodestone.z == 2338
        and anachroniaLodestone.level == 0
        and MapLinks.FeatureAt(
            anachroniaLodestone.x,
            anachroniaLodestone.z,
            anachroniaLodestone.level) == "0_27537",
        "the Anachronia lodestone must use its routable arrival CoordGrid")

    local lodestoneToRitualSiteJob = assert(RoutePlanner.Start(
        3055, 3310, 0, 5484, 2190, 0, {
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
    assert(lodestoneToRitualSiteJob.transport
        and lodestoneToRitualSiteJob.transport.id == "orthen_devices"
        and lodestoneToRitualSiteJob.transport.name
            == "Base Camp to Ritual Site"
        and #lodestoneToRitualSiteJob.legs == 4
        and lodestoneToRitualSiteJob.legs[1].transition.kind
            == "Lodestone teleport"
        and lodestoneToRitualSiteJob.legs[2].transition.kind
            == "Orthen teleportation device"
        and lodestoneToRitualSiteJob.legs[3].transition.kind
            == "Climb-up Moksha ritual site stairs",
        "Anachronia lodestone routing should chain through the Ritual Site device and exit")
end

local baselineCarpets = MagicCarpets.GetSources({ options = {} })
assert(#baselineCarpets == 20,
    "five quest-free carpet stations should form a directed network")
local allCarpets = MagicCarpets.GetSources({ options = {
    completedQuests = {
        ["The Golem"] = true,
        ["Do No Evil"] = true,
        ["Icthlarin's Little Helper"] = true,
    },
} })
assert(#allCarpets == 72,
    "all carpet stations should expose direct and transferable journeys")
local monkeyDepartures = {}
local monkeyToNardah
for _, source in ipairs(allCarpets) do
    if source.transport.name:find("^Monkey Colony to ") then
        monkeyDepartures[#monkeyDepartures + 1] = source
        if source.transport.name
            == "Monkey Colony to Nardah via South Pollnivneach" then
            monkeyToNardah = source
        end
    end
end
assert(#monkeyDepartures == 8 and monkeyToNardah
    and monkeyToNardah.originX == 3227
    and monkeyToNardah.originZ == 2988
    and monkeyToNardah.cost == 2
    and #monkeyToNardah.transportTransitions == 2
    and monkeyToNardah.transportTransitions[1].destinationX == 3349
    and monkeyToNardah.transportTransitions[1].destinationZ == 2942
    and monkeyToNardah.transportTransitions[2].originX == 3349
    and monkeyToNardah.transportTransitions[2].originZ == 2942
    and monkeyToNardah.transportTransitions[2].destinationX == 3401
    and monkeyToNardah.transportTransitions[2].destinationZ == 2918,
    "Monkey Colony routes should transfer at the South Pollnivneach merchant")

local carpetJob = assert(RoutePlanner.Start(
    3312, 3109, 0, 3400, 2918, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        useOrthenDevices = false,
        useMagicCarpets = true,
        minimumTeleportDistance = 0,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }))
assert(carpetJob.transport.id == "magic_carpets"
    and carpetJob.transport.name == "Al Kharid to Nardah",
    "desert routes should select the nearest available magic-carpet journey")
local carpetRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(carpetJob, 256)
    assert(not routeError, routeError)
    if done then
        carpetRoute = route
        break
    end
end
assert(carpetRoute and carpetRoute[#carpetRoute].x == 3400
    and carpetRoute[#carpetRoute].z == 2918,
    "magic-carpet routes should remain walkable after arrival")

do
local wizardTowerFairyOptions = {
    useLodestones = true,
    unlockedLodestones = { Yanille = true, ["Port Sarim"] = true },
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = true,
    fairyRingAccess = true,
    useOrthenDevices = false,
    useMagicCarpets = false,
    minimumTeleportDistance = 0,
    neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level)
    end,
}
local nearbyWizardTowerJob = assert(RoutePlanner.Start(
    3308, 3121, 0, 3087, 3144, 0, wizardTowerFairyOptions))
local fartherWizardTowerJob = assert(RoutePlanner.Start(
    3308, 3121, 0, 3102, 3164, 0, wizardTowerFairyOptions))
assert(nearbyWizardTowerJob.transport.name == "CIQ to DIS"
    and fartherWizardTowerJob.transport.name == "CIQ to DIS"
    and fartherWizardTowerJob.estimatedCost
        < math.max(math.abs(3102 - 3010), math.abs(3164 - 3215)),
    "a featureless fairy-ring tile should connect to its adjacent walkable surface")
end

local southPollTransferJob = assert(RoutePlanner.Start(
    3214, 2954, 0, 3416, 2885, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        useOrthenDevices = false,
        useMagicCarpets = true,
        completedQuests = {
            ["The Golem"] = true,
            ["Do No Evil"] = true,
            ["Icthlarin's Little Helper"] = true,
        },
        minimumTeleportDistance = 0,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }))
assert(southPollTransferJob.transport.id == "magic_carpets"
    and southPollTransferJob.transport.name
        == "Monkey Colony to Nardah via South Pollnivneach"
    and southPollTransferJob.linkCount == 2
    and southPollTransferJob.legs[1].transition.kind == "Magic carpet"
    and southPollTransferJob.legs[1].transition.destinationX == 3349
    and southPollTransferJob.legs[1].transition.destinationZ == 2942
    and southPollTransferJob.legs[2].transition.kind == "Magic carpet"
    and southPollTransferJob.legs[2].transition.originX == 3349
    and southPollTransferJob.legs[2].transition.originZ == 2942,
    "Monkey Colony routes to Nardah should change carpets at South Pollnivneach")

local function unlockVariables(primary, secondary, fort)
    return { VarPlayer = {
        THAS_TELEPORT_HUBS_VAR1 = { value = primary },
        THAS_TELEPORT_HUBS_VAR2 = { value = secondary },
        PLAYER_FORT_LODESTONE = { value = fort },
    } }
end

local capturedUnlocks, scanMode = Lodestones.ReadUnlocks(
    unlockVariables(-1409286145, 3, 0))
assert(scanMode == "variables" and capturedUnlocks.Lumbridge
    and capturedUnlocks.Wendlewick
    and not capturedUnlocks.Prifddinas
    and not capturedUnlocks["Fort Forinthry"],
    "the captured player variables must identify Prifddinas and Fort Forinthry as locked")

local allPrimaryBits = (1 << 28) - 1
local allUnlocks = Lodestones.ReadUnlocks(
    unlockVariables(allPrimaryBits, 1, 1))
assert(allUnlocks.Prifddinas and allUnlocks["Fort Forinthry"],
    "the dedicated Fort flag and primary bit must both permit unlocked destinations")
local fortLocked = Lodestones.ReadUnlocks(
    unlockVariables(allPrimaryBits, 1, 0))
assert(not fortLocked["Fort Forinthry"],
    "the dedicated Fort unlock flag must override its set primary bit")

local pendingUnlocks, pendingState = Lodestones.ReadUnlocks({ VarPlayer = {} })
assert(pendingUnlocks == nil and pendingState == "not_ready",
    "missing player variables must not become an empty unlock set")
local unavailableUnlocks, unavailableState = Lodestones.ReadUnlocks({})
assert(unavailableUnlocks == nil and unavailableState == "unavailable",
    "an unavailable VarPlayer namespace must not become an empty unlock set")

local spellbookSources = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = {
            ["Varrock Teleport"] = true,
        },
    },
})
assert(#spellbookSources == 1
    and spellbookSources[1].transport.id == "standard_spellbook"
    and spellbookSources[1].transport.instruction == "Cast Varrock Teleport",
    "standard spellbook teleports must be exposed by their own provider")
assert(StandardSpellbook.IsEnabled({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {},
    },
}), "the standard spellbook provider should accept an explicit availability set")
assert(not StandardSpellbook.IsEnabled({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {},
}), "the standard spellbook provider must fail closed when availability is unknown")

local expectedSpellbookDestinations = {
    ["South Feldip Hills Teleport"] = { 2413, 2847, 0 },
    ["Taverley Teleport"] = { 2912, 3423, 0 },
    ["Varrock Teleport"] = { 3211, 3434, 0 },
    ["Wendlewick Teleport"] = { 3482, 1554, 0 },
    ["Wendlewick Teleport (Marigold Farm)"] = { 3562, 1488, 0 },
    ["Lumbridge Teleport"] = { 3219, 3248, 0 },
    ["Falador Teleport"] = { 2965, 3379, 0 },
    ["Camelot Teleport"] = { 2759, 3478, 0 },
    ["Ardougne Teleport"] = { 2660, 3303, 0 },
    ["Watchtower Teleport"] = { 2547, 3115, 2 },
    ["Trollheim Teleport"] = { 2880, 3669, 0 },
    ["Ape Atoll Teleport"] = { 2798, 2799, 1 },
    ["God Wars Dungeon Teleport"] = { 2908, 3714, 0 },
    ["Mazcab Teleport"] = { 4317, 819, 0 },
    ["North-western Anachronia Teleport"] = { 3780, 4414, 0 },
    ["Eastern Anachronia Teleport"] = { 4064, 4251, 0 },
    ["Northern Lost Grove Teleport"] = { 1980, 3229, 0 },
    ["War's Retreat Teleport"] = { 3294, 10127, 0 },
    ["Manor Farm Teleport"] = { 2671, 3376, 0 },
    ["Kandarin Monastery Teleport"] = { 2606, 3219, 0 },
    ["Skeletal Horror Teleport"] = { 3362, 3503, 0 },
    ["Max Guild Teleport"] = { 2276, 3327, 1 },
}
for _, destination in ipairs(StandardSpellbook.destinations) do
    local expected = expectedSpellbookDestinations[destination.name]
    assert(expected and destination.x == expected[1]
        and destination.z == expected[2] and destination.level == expected[3],
        "unexpected spellbook destination: " .. destination.name)
    expectedSpellbookDestinations[destination.name] = nil
end
assert(next(expectedSpellbookDestinations) == nil,
    "the spellbook transport model is missing a probed fixed destination")

local maxGuildGarden = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = {
            ["Max Guild Teleport"] = true,
        },
        maxGuildTeleportToggle = 0,
    },
})[1]
local maxGuildTower = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = {
            ["Max Guild Teleport"] = true,
        },
        maxGuildTeleportToggle = 1,
    },
})[1]
assert(maxGuildGarden.x == 2276 and maxGuildGarden.z == 3327
    and maxGuildGarden.level == 1,
    "the cleared Max Guild toggle should route to the garden")
assert(maxGuildTower.x == 2276 and maxGuildTower.z == 3313
    and maxGuildTower.level == 1,
    "the set Max Guild toggle should route inside the tower")
local maxGuildFromVarbit = StandardSpellbook.ResolveDestination(
    { name = "Max Guild Teleport" },
    {},
    { VarPlayer = {
        ELFCITY_MAX_GUILD_TELE_TOGGLE = { value = 1 },
    } })
assert(maxGuildFromVarbit.z == 3313,
    "the named Max Guild VarBit should select the live teleport destination")
assert(MapLinks.FeatureAt(maxGuildGarden.x, maxGuildGarden.z,
        maxGuildGarden.level) ~= nil
    and MapLinks.FeatureAt(maxGuildTower.x, maxGuildTower.z,
        maxGuildTower.level) ~= nil,
    "both Max Guild teleport destinations must be routable")

local prifddinasLodestone
for _, destination in ipairs(Lodestones.destinations) do
    if destination.name == "Prifddinas" then
        prifddinasLodestone = destination
        break
    end
end
assert(prifddinasLodestone and prifddinasLodestone.level == 1
    and MapLinks.FeatureAt(
        prifddinasLodestone.x,
        prifddinasLodestone.z,
        prifddinasLodestone.level) ~= nil,
    "the Prifddinas lodestone must land on its routable city layer")

local prifddinasJob = assert(RoutePlanner.Start(
    3213, 3376, 0, 2208, 3360, 1, {
        useLodestones = true,
        unlockedLodestones = { Prifddinas = true },
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {
            ["Max Guild Teleport"] = true,
        },
        maxGuildTeleportToggle = 0,
        useBoatTransports = false,
        neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
    }
))
assert(prifddinasJob.transport
    and prifddinasJob.transport.id == "lodestones"
    and prifddinasJob.transport.name == "Prifddinas",
    "Prifddinas routing should prefer its closer lodestone over Max Guild Teleport")

local prifddinasEntranceJob = assert(RoutePlanner.Start(
    2242, 3250, 0, 2208, 3360, 1, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        useOrthenDevices = false,
        useMagicCarpets = false,
        neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
    }
))
for _, job in ipairs({ prifddinasJob, prifddinasEntranceJob }) do
    local result
    for _ = 1, 128 do
        local route, routeError, done = RoutePlanner.Step(job, 512)
        assert(not routeError, routeError)
        if done then result = route; break end
    end
    local last = assert(result and result[#result], "the Prifddinas route must complete")
    assert(last.x == 2208 and last.z == 3360 and last.level == 1,
        "both lodestone and entrance routes must reach the requested city tile")
    for i = 2, #result do
        local from, to = result[i - 1], result[i]
        if not to.transition then
            assert(from.level == to.level
                and Collision.CanStep(from.x, from.z, to.x, to.z, to.level),
                "Prifddinas walking must respect actual collision and floor transitions")
        end
    end
end

assert(#AncientSpellbook.destinations == 8,
    "all fixed Ancient Magicks teleports should be modeled")
assert(#LunarSpellbook.destinations == 13,
    "all verified fixed Lunar teleports should be modeled")
for _, provider in ipairs({ AncientSpellbook, LunarSpellbook }) do
    for _, destination in ipairs(provider.destinations) do
        assert(MapLinks.FeatureAt(
            destination.x, destination.z, destination.level) ~= nil,
            destination.name .. " must land in routable map feature data")
    end
end

local ancientSources = AncientSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = { ["Kharyrll Teleport"] = true },
    },
})
assert(#ancientSources == 1
    and ancientSources[1].transport.id == "ancient_spellbook"
    and ancientSources[1].transport.instruction == "Cast Kharyrll Teleport",
    "Ancient Magicks teleports must be exposed by their own provider")
local lunarSources = LunarSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = { ["Catherby Teleport"] = true },
    },
})
assert(#lunarSources == 1
    and lunarSources[1].transport.id == "lunar_spellbook"
    and lunarSources[1].transport.instruction == "Cast Catherby Teleport",
    "Lunar teleports must be exposed by their own provider")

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
    assert(provider.IsEnabled({
        directDistance = 101,
        minimumTransportDistance = 100,
        options = options,
    }), provider.id .. " should remain available beyond the teleport radius")
end

for _, boat in ipairs(Boats.routes) do
    if boat.family ~= "havenhythe_canoe"
        and boat.family ~= "myreque_boat" then
        assert(MapLinks.FeatureAt(
            boat.originX, boat.originZ, boat.originLevel) ~= nil,
            boat.name .. " must have a routable boarding tile")
        assert(MapLinks.FeatureAt(boat.x, boat.z, boat.level) ~= nil,
            boat.name .. " must have a routable arrival tile")
    end
end
local boatSources = Boats.GetSources({
    options = {
        availableBoatRoutes = {
            ["Port Sarim to Musa Point"] = true,
        },
    },
})
assert(#boatSources == 1
    and boatSources[1].originX == 3028
    and boatSources[1].x == 2956
    and boatSources[1].transport.id == "boats",
    "boat availability should restrict the origin-aware sources")

local unrestrictedBoatSources = Boats.GetSources({
    options = { completedQuests = {}, useCharterShips = true },
})
local unrestrictedByName = {}
for _, source in ipairs(unrestrictedBoatSources) do
    unrestrictedByName[source.transport.name] = source
end
assert(unrestrictedByName["Port Sarim to Void Knights' Outpost"]
    and unrestrictedByName["Rellekka to Waterbirth Island"]
    and unrestrictedByName["Waterbirth Island to Rellekka"]
    and unrestrictedByName["Rellekka to Mammoth iceberg"]
    and unrestrictedByName["Mammoth iceberg to Rellekka"]
    and not unrestrictedByName["Rellekka to Iceberg"]
    and not unrestrictedByName["Iceberg to Rellekka"]
    and not unrestrictedByName["Rellekka to Miscellania"]
    and not unrestrictedByName["Rellekka to Neitiznot"]
    and not unrestrictedByName["Rellekka to Jatizso"]
    and unrestrictedByName["Charter ship: Port Sarim to Catherby"]
    and not unrestrictedByName["Port Sarim to Waiko"]
    and not unrestrictedByName["Grand Tree to Ape Atoll via Crash Island"]
    and not unrestrictedByName["Charter ship: Port Sarim to Port Tyras"]
    and not unrestrictedByName[
        "Havenhythe canoe: Wendlewick (Farm) to Amberfell"],
    "quest-gated boat routes must fail closed while public services remain available")
local coldWarBoatSources = Boats.GetSources({
    options = { startedQuests = { ["Cold War"] = true } },
})
local coldWarBoatsByName = {}
for _, source in ipairs(coldWarBoatSources) do
    coldWarBoatsByName[source.transport.name] = source
end
assert(coldWarBoatsByName["Rellekka to Iceberg"]
    and coldWarBoatsByName["Iceberg to Rellekka"]
    and coldWarBoatsByName["Rellekka to Iceberg"].originX == 2707
    and coldWarBoatsByName["Rellekka to Iceberg"].originZ == 3736
    and coldWarBoatsByName["Rellekka to Iceberg"].x == 2660
    and coldWarBoatsByName["Rellekka to Iceberg"].z == 3989
    and coldWarBoatsByName["Rellekka to Iceberg"].level == 1,
    "starting Cold War should unlock both directions of the Iceberg boat")
local mammothBoat = unrestrictedByName["Rellekka to Mammoth iceberg"]
local mammothReturn = unrestrictedByName["Mammoth iceberg to Rellekka"]
assert(mammothBoat
    and mammothBoat.originX == 2707
    and mammothBoat.originZ == 3736
    and mammothBoat.x == 2462
    and mammothBoat.z == 3993
    and mammothBoat.level == 1
    and mammothReturn
    and mammothReturn.originX == 2462
    and mammothReturn.originZ == 3993
    and mammothReturn.originLevel == 1,
    "the unrestricted Mammoth iceberg ship should work in both directions")
assert(not unrestrictedByName[
        "Port Phasmatys to Mos Le'Harmless with Bill Teach"]
    and not unrestrictedByName[
        "Port Phasmatys to Braindeath Island with Pirate Pete"]
    and unrestrictedByName[
        "Port Phasmatys to Dragontooth Island with the Ghost Captain"],
    "Phasmatys boat availability should respect Cabin Fever and Rum Deal")

local myrequeBoatSources = Boats.GetSources({
    options = {
        completedQuests = {
            ["The Darkness of Hallowvale"] = true,
        },
        startedQuests = {
            ["The Lord of Vampyrium"] = true,
        },
    },
})
local myrequeBoatsByName = {}
for _, source in ipairs(myrequeBoatSources) do
    if source.boatRoute.family == "myreque_boat" then
        myrequeBoatsByName[source.transport.name] = source
    end
end
assert(myrequeBoatsByName["Burgh de Rott to Meiyerditch"]
    and myrequeBoatsByName["Meiyerditch to Burgh de Rott"]
    and myrequeBoatsByName["Burgh de Rott to Icyene Graveyard"]
    and myrequeBoatsByName["Icyene Graveyard to Burgh de Rott"]
    and myrequeBoatsByName[
        "Icyene Graveyard to Meiyerditch via Burgh de Rott"]
    and myrequeBoatsByName[
        "Meiyerditch to Icyene Graveyard via Burgh de Rott"]
    and not myrequeBoatsByName["Meiyerditch to Icyene Graveyard"]
    and not myrequeBoatsByName["Icyene Graveyard to Meiyerditch"],
    "the Myreque boat network should compose its two-hop services through Burgh de Rott")
local icyeneToMeiyerditch = myrequeBoatsByName[
    "Icyene Graveyard to Meiyerditch via Burgh de Rott"]
assert(#icyeneToMeiyerditch.transportTransitions == 2
    and icyeneToMeiyerditch.transportTransitions[1].name
        == "Icyene Graveyard to Burgh de Rott"
    and icyeneToMeiyerditch.transportTransitions[2].name
        == "Burgh de Rott to Meiyerditch",
    "Icyene-to-Meiyerditch routing should retain two separately anchored boat rides")
local burghToMeiyerditch =
    myrequeBoatsByName["Burgh de Rott to Meiyerditch"]
assert(burghToMeiyerditch.originX == 3525
    and burghToMeiyerditch.originZ == 3170
    and burghToMeiyerditch.originLevel == 0
    and burghToMeiyerditch.x == 3605
    and burghToMeiyerditch.z == 3161
    and burghToMeiyerditch.level == 1,
    "the Burgh de Rott service should land on Meiyerditch's upper dock")
local icyeneToBurgh =
    myrequeBoatsByName["Icyene Graveyard to Burgh de Rott"]
assert(icyeneToBurgh.originX == 3674
    and icyeneToBurgh.originZ == 3170
    and icyeneToBurgh.originLevel == 0
    and icyeneToBurgh.x == 3525
    and icyeneToBurgh.z == 3170,
    "the Icyene Graveyard service should return to Burgh de Rott")

local darknessOnlyBoatSources = Boats.GetSources({
    options = {
        completedQuests = {
            ["The Darkness of Hallowvale"] = true,
        },
    },
})
for _, source in ipairs(darknessOnlyBoatSources) do
    assert(source.transport.name ~= "Burgh de Rott to Icyene Graveyard"
        and source.transport.name ~= "Icyene Graveyard to Burgh de Rott"
        and source.transport.name
            ~= "Icyene Graveyard to Meiyerditch via Burgh de Rott"
        and source.transport.name
            ~= "Meiyerditch to Icyene Graveyard via Burgh de Rott",
        "Icyene Graveyard boats must remain locked before The Lord of Vampyrium")
end

local canoeSources = Boats.GetSources({
    options = {
        completedAchievements = {
            ["Canoe Fix It? Yes You Can!"] = true,
        },
    },
})
local canoesByName = {}
for _, source in ipairs(canoeSources) do
    if source.boatRoute.family == "havenhythe_canoe" then
        canoesByName[source.transport.name] = source
    end
end
assert(canoesByName[
        "Havenhythe canoe: Wendlewick (Burnt Lobster Tavern) to Amberfell"]
    and canoesByName[
        "Havenhythe canoe: Amberfell to Wendlewick (Grotto)"]
    and canoesByName[
        "Havenhythe canoe: Wendlewick (Farm) to Amberfell"].landingX == 3763,
    "repairing every Havenhythe station must unlock the complete canoe network")

local canoeJob = assert(RoutePlanner.Start(
    3484, 1504, 0, 3652, 1559, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        completedAchievements = {
            ["Canoe Fix It? Yes You Can!"] = true,
        },
        neighborMask = function() return 0xFF end,
    }
))
assert(canoeJob.transport and canoeJob.transport.name ==
        "Havenhythe canoe: Wendlewick (Burnt Lobster Tavern) to Wendlewick (Farm)",
    "routing across Havenhythe should select the nearest canoe crossing")
local canoeLeg
for _, leg in ipairs(canoeJob.legs) do
    if leg.transition and leg.transition.transportID == "boats" then
        canoeLeg = leg
        break
    end
end
assert(canoeLeg and canoeLeg.targetBlocked
    and canoeLeg.nearestTargetRadius == 2
    and canoeLeg.transition.walkDestinationX == 3650
    and canoeLeg.transition.walkDestinationZ == 1559,
    "canoe routes must walk beside the station and resume from its landing tile")


local questBoatSources = Boats.GetSources({
    options = {
        completedQuests = {
            ["Impressing the Locals"] = true,
            ["Monkey Madness"] = true,
            ["The Grand Tree"] = true,
            Regicide = true,
            ["Cabin Fever"] = true,
            ["As a First Resort"] = true,
            ["The Jack of Spades"] = true,
            ["The Fremennik Trials"] = true,
            ["The Fremennik Isles"] = true,
            ["Rum Deal"] = true,
        },
        useCharterShips = true,
    },
})
local questBoatsByName = {}
for _, source in ipairs(questBoatSources) do
    questBoatsByName[source.transport.name] = source
end
assert(questBoatsByName["Port Sarim to Waiko"]
    and questBoatsByName["Grand Tree to Ape Atoll via Crash Island"]
    and questBoatsByName["Rellekka to Miscellania"]
    and questBoatsByName["Rellekka to Neitiznot"]
    and questBoatsByName["Rellekka to Jatizso"]
    and questBoatsByName["Charter ship: Port Sarim to Port Tyras"]
    and questBoatsByName["Charter ship: Catherby to Menaphos"],
    "completed quests must unlock their corresponding special and charter routes")
local billTeachOutbound = questBoatsByName[
    "Port Phasmatys to Mos Le'Harmless with Bill Teach"]
local billTeachReturn = questBoatsByName[
    "Mos Le'Harmless to Port Phasmatys with Bill Teach"]
assert(billTeachOutbound
    and billTeachOutbound.originX == 3712
    and billTeachOutbound.originZ == 3496
    and billTeachOutbound.originLevel == 1
    and billTeachOutbound.x == 3684
    and billTeachOutbound.z == 2950
    and billTeachOutbound.level == 1
    and billTeachReturn
    and billTeachReturn.originX == 3684
    and billTeachReturn.originZ == 2950
    and billTeachReturn.originLevel == 1,
    "Bill Teach routes should connect the two ship decks above their gangplanks")
local piratePeteOutbound = questBoatsByName[
    "Port Phasmatys to Braindeath Island with Pirate Pete"]
assert(piratePeteOutbound
    and piratePeteOutbound.originX == 3680
    and piratePeteOutbound.originZ == 3536
    and piratePeteOutbound.x == 2162
    and piratePeteOutbound.z == 5114
    and piratePeteOutbound.level == 1,
    "Pirate Pete should use Braindeath Island's brewery landing")
local ghostCaptainOutbound = questBoatsByName[
    "Port Phasmatys to Dragontooth Island with the Ghost Captain"]
local ghostCaptainReturn = questBoatsByName[
    "Dragontooth Island to Port Phasmatys with the Ghost Captain"]
assert(ghostCaptainOutbound
    and ghostCaptainOutbound.originX == 3703
    and ghostCaptainOutbound.originZ == 3487
    and ghostCaptainOutbound.x == 3792
    and ghostCaptainOutbound.z == 3560
    and ghostCaptainOutbound.boatRoute.fare == nil
    and ghostCaptainOutbound.transport.instruction
        == "Travel with the Ghost Captain to Dragontooth Island"
    and ghostCaptainReturn
    and ghostCaptainReturn.boatRoute.fare == nil,
    "the Ghost Captain should provide free travel in both directions on RS3")

local billTeachJob = assert(RoutePlanner.Start(
    3709, 3497, 0, 3684, 2954, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        completedQuests = { ["Cabin Fever"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(billTeachJob.transport
    and billTeachJob.transport.name
        == "Port Phasmatys to Mos Le'Harmless with Bill Teach"
    and #billTeachJob.legs == 4
    and billTeachJob.legs[1].transition.kind == "Board Gangplank"
    and billTeachJob.legs[2].transition.kind == "Boat"
    and billTeachJob.legs[3].transition.kind == "Cross Gangplank",
    "Bill Teach routing should board, sail, and disembark in separate steps")
local piratePeteJob = assert(RoutePlanner.Start(
    3654, 3531, 0, 2152, 5075, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        startedQuests = { ["Rum Deal"] = true },
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }
))
assert(piratePeteJob.transport
    and piratePeteJob.transport.name
        == "Port Phasmatys to Braindeath Island with Pirate Pete"
    and piratePeteJob.legs[1].transition.kind == "Boat"
    and piratePeteJob.legs[1].transition.destinationX == 2162
    and piratePeteJob.legs[1].transition.destinationZ == 5114
    and piratePeteJob.legs[#piratePeteJob.legs].targetX == 2152
    and piratePeteJob.legs[#piratePeteJob.legs].targetZ == 5075,
    "Port Phasmatys routing should use Pirate Pete and leave the brewery")
local piratePeteRoute, piratePeteError, piratePeteDone
repeat
    piratePeteRoute, piratePeteError, piratePeteDone = RoutePlanner.Step(
        piratePeteJob, 512)
until piratePeteDone
assert(piratePeteRoute and not piratePeteError
    and piratePeteRoute[#piratePeteRoute].x == 2152
    and piratePeteRoute[#piratePeteRoute].z == 5075,
    "the complete Pirate Pete route should reach the selected island tile")
assert(questBoatsByName["Charter ship: Port Sarim to Catherby"]
        .boatRoute.fare == 1000,
    "charter routes should retain their base fare")
assert(questBoatsByName["Charter ship: Port Sarim to Mos Le'Harmless"].x == 3671
    and questBoatsByName["Charter ship: Port Sarim to Mos Le'Harmless"].z == 2931
    and questBoatsByName["Charter ship: Mos Le'Harmless to Port Sarim"]
        .originX == 3671
    and questBoatsByName["Charter ship: Mos Le'Harmless to Port Sarim"]
        .originZ == 2931,
    "Mos Le'Harmless charter routes should use its RS3 dock tile")

local previousConfig = config
config = {
    Quest = {
        {
            name = "As a First Resort...",
            hasFinishedQuest = true,
        },
    },
}
local liveQuestSources = Boats.GetSources({
    options = { useCharterShips = true },
})
config = previousConfig
local foundOoglogCharter = false
for _, source in ipairs(liveQuestSources) do
    if source.transport.name == "Charter ship: Catherby to Oo'glog" then
        foundOoglogCharter = true
        break
    end
end
assert(foundOoglogCharter,
    "live quest configs should unlock routes despite display punctuation")

local defaultBoatSources = Boats.GetSources({ options = {} })
for _, source in ipairs(defaultBoatSources) do
    assert(source.boatRoute.family ~= "charter",
        "charter ships should remain disabled until explicitly enabled")
end

local charterOnlySources = Boats.GetSources({
    options = {
        useBoatTransports = false,
        useCharterShips = true,
        completedQuests = {},
    },
})
assert(#charterOnlySources > 0,
    "charter ships should be usable independently of ordinary boats")
for _, source in ipairs(charterOnlySources) do
    assert(source.boatRoute.family == "charter",
        "disabling ordinary boats should retain only enabled charter routes")
end

local boatJob = assert(RoutePlanner.Start(
    3032, 3218, 0, 2958, 3148, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        neighborMask = function() return 0xFF end,
    }
))
assert(boatJob.transport
    and boatJob.transport.name == "Port Sarim to Musa Point",
    "routing between Port Sarim and Musa Point should select the ferry")
local boatRoute
for _ = 1, 100 do
    local routeError, done
    boatRoute, routeError, done = RoutePlanner.Step(boatJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
local boatTransitionIndex
for index, node in ipairs(boatRoute or {}) do
    if node.transition and node.transition.transportID == "boats" then
        boatTransitionIndex = index
        break
    end
end
assert(boatTransitionIndex and boatTransitionIndex > 2,
    "a boat route must draw the walk to the dock before the crossing")
assert(boatRoute[boatTransitionIndex].transition.originX == 3028
    and boatRoute[boatTransitionIndex].transition.destinationX == 2956,
    "the boat transition must retain its boarding and arrival endpoints")
assert(boatRoute[#boatRoute].x == 2958 and boatRoute[#boatRoute].z == 3148,
    "a boat route must draw from the arrival dock to the final destination")

local waterbirthJob = assert(RoutePlanner.Start(
    2620, 3686, 0, 2548, 3757, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        completedQuests = {},
        neighborMask = function() return 0xFF end,
    }
))
assert(waterbirthJob.transport
    and waterbirthJob.transport.name == "Rellekka to Waterbirth Island",
    "routing from Rellekka to Waterbirth Island should select Jarvald's ferry")

local miscellaniaJob = assert(RoutePlanner.Start(
    3104, 3298, 0, 2580, 3853, 0, {
        useLodestones = true,
        unlockedLodestones = { ["Fremennik Province"] = true },
        useSpellbookTeleports = false,
        useBoatTransports = true,
        completedQuests = { ["The Fremennik Trials"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(miscellaniaJob.transport
    and miscellaniaJob.transport.name == "Rellekka to Miscellania",
    "routing from Draynor to Miscellania should select the Rellekka ferry")
local miscellaniaTransitions = {}
for _, leg in ipairs(miscellaniaJob.legs) do
    if leg.transition then
        miscellaniaTransitions[#miscellaniaTransitions + 1] = leg.transition
    end
end
assert(#miscellaniaTransitions == 2
    and miscellaniaTransitions[1].transportID == "lodestones"
    and miscellaniaTransitions[1].name == "Fremennik Province"
    and miscellaniaTransitions[2].transportID == "boats"
    and miscellaniaTransitions[2].name == "Rellekka to Miscellania",
    "boat access should use the quickest available teleport before walking to the dock")

local apeAtollJob = assert(RoutePlanner.Start(
    2484, 3486, 1, 2802, 2711, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = true,
        completedQuests = { ["Monkey Madness"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(apeAtollJob.transport
    and apeAtollJob.transport.name ==
        "Grand Tree to Ape Atoll via Crash Island",
    "Ape Atoll routing should select the complete glider and boat passage")
local apeAtollRoute
for _ = 1, 100 do
    local routeError, done
    apeAtollRoute, routeError, done = RoutePlanner.Step(apeAtollJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
local apeTransitions = {}
for _, node in ipairs(apeAtollRoute or {}) do
    if node.transition and node.transition.transportID == "boats" then
        apeTransitions[#apeTransitions + 1] = node.transition
    end
end
assert(#apeTransitions == 3
    and apeTransitions[1].name == "Grand Tree to Gnome glider hangar"
    and apeTransitions[1].destinationX == 2648
    and apeTransitions[1].destinationZ == 4519
    and apeTransitions[2].name == "Gnome glider hangar to Crash Island"
    and apeTransitions[2].originX == 2648
    and apeTransitions[2].originZ == 4519
    and apeTransitions[3].name == "Crash Island to Ape Atoll",
    "the Ape Atoll route must preserve Daero, Waydar, and Lumdo as separate steps")
assert(MapLinks.FeatureAt(2648, 4519, 0) ~= nil,
    "the Gnome glider hangar transition must use a routable tile")

local spiritUnlocks = SpiritTrees.ReadUnlocks({ VarPlayer = {
    ELFCITY_SPIRIT_TREE_UNLOCKED = { value = 1 },
    CONSTRUCTION_HOUSE_SPIRIT_TREE_MAPPED = { value = 1 },
    FARMING_SPIRIT_TREE_VARBIT_1 = { value = 20 },
    FARMING_SPIRIT_TREE_VARBIT_2 = { value = 20 },
    FARMING_SPIRIT_TREE_VARBIT_3 = { value = 3 },
    FARMING_SPIRIT_TREE_VARBIT_4 = { value = 20 },
} })
assert(spiritUnlocks.Etceteria
    and not spiritUnlocks.Brimhaven
    and spiritUnlocks["Port Sarim"]
    and spiritUnlocks["Manor Farm"]
    and spiritUnlocks.Prifddinas
    and spiritUnlocks["Player-owned house"],
    "only mature, usable farming spirit trees should be unlocked")
for _, tree in ipairs(SpiritTrees.destinations) do
    assert(MapLinks.FeatureAt(tree.x, tree.z, tree.level) ~= nil,
        tree.name .. " spirit-tree landing tile must be routable")
end

local lockedSpiritSources = SpiritTrees.GetSources({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {
        completedQuests = {},
        availableSpiritTrees = {},
    },
})
assert(#lockedSpiritSources == 0,
    "the spirit-tree network must require Tree Gnome Village")

local hubSpiritSources = SpiritTrees.GetSources({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {
        completedQuests = { ["Tree Gnome Village"] = true },
        availableSpiritTrees = {},
    },
})
local battlefieldToExchange
for _, source in ipairs(hubSpiritSources) do
    if source.transport.name ==
        "Battlefield of Khazard to Grand Exchange" then
        battlefieldToExchange = source
        break
    end
end
assert(battlefieldToExchange
    and #battlefieldToExchange.transportTransitions == 2
    and battlefieldToExchange.transportTransitions[1].destinationX == 2542
    and battlefieldToExchange.transportTransitions[2].originX == 2542,
    "restricted spirit-tree routes must pass through Tree Gnome Village")
local prifddinasToVillage
local villageToPrifddinas
for _, source in ipairs(hubSpiritSources) do
    if source.transport.name == "Prifddinas to Tree Gnome Village" then
        prifddinasToVillage = source
    elseif source.transport.name == "Tree Gnome Village to Prifddinas" then
        villageToPrifddinas = source
    end
end
assert(prifddinasToVillage and not villageToPrifddinas,
    "locked Prifddinas must remain an origin but not an arrival destination")

local directSpiritSources = SpiritTrees.GetSources({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {
        completedQuests = {
            ["Tree Gnome Village"] = true,
            ["The Path of Glouphrie"] = true,
        },
        availableSpiritTrees = { ["Manor Farm"] = true },
    },
})
local exchangeToFarm
for _, source in ipairs(directSpiritSources) do
    if source.transport.name == "Grand Exchange to Manor Farm" then
        exchangeToFarm = source
        break
    end
end
assert(exchangeToFarm
    and #exchangeToFarm.transportTransitions == 1
    and exchangeToFarm.x == 2661 and exchangeToFarm.z == 3383,
    "The Path of Glouphrie must permit direct travel to unlocked grown trees")

local spiritJob = assert(RoutePlanner.Start(
    3185, 3511, 0, 2664, 3383, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = true,
        completedQuests = {
            ["Tree Gnome Village"] = true,
            ["The Path of Glouphrie"] = true,
        },
        availableSpiritTrees = { ["Manor Farm"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(spiritJob.transport
    and spiritJob.transport.id == "spirit_trees"
    and spiritJob.transport.name == "Grand Exchange to Manor Farm",
    "routing must consider unlocked spirit trees")

local testFairyRings = {
    { code = "AIP", name = "Zanaris", x = 2412, z = 4434, level = 0,
        localOriginOnly = true },
    { code = "AIQ", name = "Mudskipper Point", x = 2996, z = 3114, level = 0 },
    { code = "DKR", name = "Edgeville", x = 3129, z = 3496, level = 0 },
    { code = "BJS", name = "The Lost Grove", x = 1935, z = 3139, level = 0,
        requiresUnlock = true },
}
assert(#FairyRings.GetSources({ options = {
    fairyRingDestinations = testFairyRings,
} }) == 0, "fairy rings must fail closed when network access is unknown")
assert(#FairyRings.GetSources({ options = {
    startedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
    fairyRingDestinations = testFairyRings,
} }) == 4, "started Fairy Tale II must enable the ordinary fairy-ring network")
assert(#FairyRings.GetSources({ options = {
    completedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
    fairyRingDestinations = testFairyRings,
} }) == 4, "completed Fairy Tale II must retain ordinary fairy-ring access")
assert(#FairyRings.GetSources({ options = {
    completedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
    hasFairyRingStaff = false,
    fairyRingDestinations = testFairyRings,
} }) == 0, "callers must be able to report that no fairy-ring staff is available")
local fairySources = FairyRings.GetSources({ options = {
    fairyRingAccess = true,
    fairyRingDestinations = testFairyRings,
} })
assert(#fairySources == 4
    and fairySources[1].transport.id == "fairy_rings",
    "enclosed rings must not become remote boarding points")
local localFairySources = FairyRings.GetSources({
    start = { x = 2412, z = 4434, level = 0 },
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
    },
})
assert(#localFairySources == 6,
    "an enclosed ring must become a boarding point when the player is nearby")
local partialQuestRings = {
    { code = "DKR", name = "Edgeville", x = 3129, z = 3496, level = 0 },
    { code = "DLP", name = "Amberfell", x = 4446, z = 3393, level = 0,
        partialQuest = "Secrets of Amberfell" },
}
assert(#FairyRings.GetSources({ options = {
    fairyRingAccess = true,
    fairyRingDestinations = partialQuestRings,
} }) == 0, "partial-quest fairy rings must fail closed before the quest starts")
assert(#FairyRings.GetSources({ options = {
    fairyRingAccess = true,
    fairyRingDestinations = partialQuestRings,
    startedQuests = { ["Secrets of Amberfell"] = true },
} }) == 2, "starting the required quest must expose a partial-quest fairy ring")
local unlockedFairySources = FairyRings.GetSources({ options = {
    fairyRingAccess = true,
    fairyRingDestinations = testFairyRings,
    availableFairyRings = { BJS = true },
} })
assert(#unlockedFairySources == 9,
    "explicit unlocks must add repaired or partially gated fairy rings")
local fallbackFairySources = FairyRings.GetSources({ options = {
    fairyRingAccess = true,
    fairyRingDestinations = testFairyRings,
    excludedFairyRingOrigins = { AIQ = true },
    excludedFairyRingDestinations = { BJS = true },
} })
assert(#fallbackFairySources == 2
    and fallbackFairySources[1].transport.name == "DKR to AIP"
    and fallbackFairySources[2].transport.name == "DKR to AIQ",
    "failed fairy-ring origins and destinations must be excluded on retry")

local fairyJob = assert(RoutePlanner.Start(
    2996, 3114, 0, 3131, 3496, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = false,
        useFairyRings = true,
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
        neighborMask = function() return 0xFF end,
    }
))
assert(fairyJob.transport
    and fairyJob.transport.id == "fairy_rings"
    and fairyJob.transport.name == "AIQ to DKR",
    "routing must consider usable fairy-ring journeys: "
        .. tostring(fairyJob.transport and fairyJob.transport.id)
        .. "/" .. tostring(fairyJob.transport and fairyJob.transport.name))

local legendsToSinclairJob = assert(RoutePlanner.Start(
    2740, 3351, 0, 2676, 3587, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = false,
        useFairyRings = true,
        completedQuests = {
            ["A Fairy Tale II - Cure a Queen"] = true,
        },
        neighborMask = function() return 0xFF end,
    }
))
assert(legendsToSinclairJob.transport
    and legendsToSinclairJob.transport.id == "fairy_rings"
    and legendsToSinclairJob.transport.name == "BLR to DJR",
    "a Fairy Tale II user beside BLR must route through DJR")

local blockedRingJob = assert(RoutePlanner.Start(
    2736, 3346, 0, 2695, 3583, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = false,
        useFairyRings = true,
        completedQuests = {
            ["A Fairy Tale III - Battle at Ork's Rift"] = true,
        },
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }
))
local blockedRingRoute, blockedRingError, blockedRingDone
repeat
    blockedRingRoute, blockedRingError, blockedRingDone =
        RoutePlanner.Step(blockedRingJob, 512)
until blockedRingDone
assert(blockedRingRoute and not blockedRingError
    and blockedRingJob.transport.name == "BLR to CJR"
    and blockedRingRoute[#blockedRingRoute].x == 2695
    and blockedRingRoute[#blockedRingRoute].z == 3583,
    "fairy-ring routes must stop beside a blocked ring object before travelling")
assert(blockedRingJob.resolvedTargetX == nil
    and blockedRingJob.resolvedTargetZ == nil,
    "snapping beside an entry ring must not replace the final destination")

local amberfellDestination
for _, destination in ipairs(FairyRings.destinations) do
    if destination.code == "DLP" then amberfellDestination = destination end
end
assert(amberfellDestination
    and amberfellDestination.x == 3742 and amberfellDestination.z == 1601,
    "Amberfell must use its source-world coordinate rather than its region copy")

local havenhytheDestination
for _, destination in ipairs(FairyRings.destinations) do
    if destination.code == "BKS" then havenhytheDestination = destination end
end
assert(havenhytheDestination
    and havenhytheDestination.x == 3599 and havenhytheDestination.z == 1410,
    "Havenhythe must use its source-world coordinate rather than its region copy")

local havenhytheJob = assert(RoutePlanner.Start(
    3129, 3496, 0, 3599, 1410, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = false,
        useFairyRings = true,
        completedQuests = {
            ["A Fairy Tale III - Battle at Ork's Rift"] = true,
            ["Visions of Havenhythe"] = true,
        },
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }
))
local havenhytheRoute, havenhytheError, havenhytheDone
repeat
    havenhytheRoute, havenhytheError, havenhytheDone =
        RoutePlanner.Step(havenhytheJob, 512)
until havenhytheDone
assert(havenhytheRoute and not havenhytheError
    and havenhytheJob.transport
    and havenhytheJob.transport.name == "DKR to BKS"
    and havenhytheRoute[#havenhytheRoute].x == 3599
    and havenhytheRoute[#havenhytheRoute].z == 1410,
    "a Havenhythe pin must route through BKS")

local amberfellSourceWorldJob = assert(RoutePlanner.Start(
    2720, 3346, 0, 3749, 1602, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        useSpiritTrees = false,
        useFairyRings = true,
        fairyRingAccess = true,
        startedQuests = { ["Secrets of Amberfell"] = true },
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }
))
local amberfellSourceWorldRoute, amberfellSourceWorldError, amberfellSourceWorldDone
repeat
    amberfellSourceWorldRoute, amberfellSourceWorldError, amberfellSourceWorldDone =
        RoutePlanner.Step(amberfellSourceWorldJob, 512)
until amberfellSourceWorldDone
assert(amberfellSourceWorldRoute and not amberfellSourceWorldError
    and amberfellSourceWorldJob.transport
    and amberfellSourceWorldJob.transport.name == "BLR to DLP"
    and amberfellSourceWorldRoute[#amberfellSourceWorldRoute].x == 3749
    and amberfellSourceWorldRoute[#amberfellSourceWorldRoute].z == 1602,
    "a source-world Amberfell pin must route through DLP")

local boatsDisabledJob = assert(RoutePlanner.Start(
    3032, 3218, 0, 2958, 3148, 0, {
        useLodestones = false,
        useSpellbookTeleports = false,
        useBoatTransports = false,
        neighborMask = function() return 0xFF end,
    }
))
assert(not boatsDisabledJob.transport,
    "callers must be able to disable boat transports")

local kharyrllJob = assert(RoutePlanner.Start(
    3000, 3000, 0, 3490, 3470, 0, {
        useLodestones = false,
        useSpellbookTeleports = true,
        availableSpellbookTeleports = { ["Kharyrll Teleport"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(kharyrllJob.transport
    and kharyrllJob.transport.id == "ancient_spellbook",
    "the route planner catalog must include castable Ancient Magicks teleports")
local moonclanJob = assert(RoutePlanner.Start(
    3000, 3000, 0, 2115, 3915, 0, {
        useLodestones = false,
        useSpellbookTeleports = true,
        availableSpellbookTeleports = { ["Moonclan Teleport"] = true },
        neighborMask = function() return 0xFF end,
    }
))
assert(moonclanJob.transport
    and moonclanJob.transport.id == "lunar_spellbook",
    "the route planner catalog must include castable Lunar teleports")

local abilityLayerID = "component:magic-abilities"
local castableAbilityEntry = {
    categoryID = 2,
    dynamicID = 7,
    type = 3,
    hidden = false,
    enabled = true,
    rgba = 0xFFFFFFFF,
    spriteID = 123,
    content = nil,
    opConfig = {
        opBaseName = "Varrock Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        TestOpIsHidden = function() return false end,
    },
}
local unavailableAbilityEntry = {
    rgba = 0x333333FF,
    opConfig = {
        opBaseName = "Lumbridge Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
    },
}
local lockedSkeletalHorrorEntry = {
    rgba = 0xFFFFFFFF,
    spriteID = 36148,
    opConfig = {
        opBaseName = "Skeletal Horror Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
    },
}
local lockedMaxGuildEntry = {
    rgba = 0xFFFFFFFF,
    spriteID = 36147,
    opConfig = {
        opBaseName = "Max Guild Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
    },
}
local kandarinAbilityEntry = {
    rgba = 0xFFFFFFFF,
    opConfig = {
        -- The client uses a lower-case "monastery" here. Destination matching
        -- must not depend on that presentation detail.
        opBaseName = "Kandarin monastery Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
    },
}
local warsRetreatAbilityEntry = {
    rgba = 0xFFFFFFFF,
    opConfig = {
        opBaseName = "War's Retreat Teleport",
        GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
    },
}
local abilityLayer = {
    visible = true,
    IterateDynamicComponents = function(_, callback)
        callback(castableAbilityEntry, false)
        callback(unavailableAbilityEntry, true)
        callback(lockedSkeletalHorrorEntry, true)
        callback(lockedMaxGuildEntry, true)
        callback(kandarinAbilityEntry, true)
        callback(warsRetreatAbilityEntry, true)
    end,
}

local allSpellbookDestinations = {}
for _, provider in ipairs({
    StandardSpellbook, AncientSpellbook, LunarSpellbook,
}) do
    for _, destination in ipairs(provider.destinations) do
        allSpellbookDestinations[#allSpellbookDestinations + 1] = destination
    end
end
local mixedSpellbookLayer = {
    visible = true,
    IterateDynamicComponents = function(_, callback)
        for _, spell in ipairs({
            { "Kharyrll Teleport", 0xFFFFFFFF },
            { "Moonclan Teleport", 0xFFFFFFFF },
            { "Ghorrock Teleport", 0x333333FF },
        }) do
            callback({
                rgba = spell[2],
                opConfig = {
                    opBaseName = spell[1],
                    GetOpName = function(_, index)
                        return index == 0 and "Cast" or ""
                    end,
                },
            }, false)
        end
    end,
}
local mixedSpells, mixedSpellState = SpellbookScanner.ReadCastable(
    allSpellbookDestinations,
    {
        GetComponent = function(_, componentID)
            return componentID == abilityLayerID and mixedSpellbookLayer or nil
        end,
    },
    {
        Component = {
            TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                abilityLayerID,
        },
    }
)
assert(mixedSpellState == "live"
    and mixedSpells["Kharyrll Teleport"]
    and mixedSpells["Moonclan Teleport"]
    and not mixedSpells["Ghorrock Teleport"],
    "the shared scanner must detect castable spells across every spellbook")
local liveSpells, liveSpellState = StandardSpellbook.ReadCastable(
    {
        GetComponent = function(_, componentID)
            return componentID == abilityLayerID and abilityLayer or nil
        end,
    },
    {
        Component = {
            TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
        },
        Sprite = {
            FromID = function(spriteID)
                if spriteID == 36148 then
                    return "SPELL_ICON_TELEPORT_SKELETAL_HORROR_LOCKED"
                end
                if spriteID == 36147 then
                    return "SPELL_ICON_TELEPORT_MAX_GUILD_LOCKED"
                end
                return spriteID == 123 and "VARROCK_TELEPORT_ICON" or nil
            end,
        },
    }
)
assert(liveSpellState == "live" and liveSpells["Varrock Teleport"]
    and liveSpells["Kandarin Monastery Teleport"]
    and liveSpells["War's Retreat Teleport"]
    and not liveSpells["Lumbridge Teleport"]
    and not liveSpells["Skeletal Horror Teleport"]
    and not liveSpells["Max Guild Teleport"],
    "live spell availability must reject dimmed and explicitly locked spell icons")

local staleAbilityLayer = {
    IterateDynamicComponents = function() end,
}
local liveSpellsAfterStaleLayer, liveSpellsAfterStaleLayerState =
    StandardSpellbook.ReadCastable(
        {
            GetComponent = function(_, componentID)
                if componentID == "component:stale-magic-abilities" then
                    return staleAbilityLayer
                end
                return componentID == abilityLayerID and abilityLayer or nil
            end,
        },
        {
            Component = {
                TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                    "component:stale-magic-abilities",
                TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                    abilityLayerID,
            },
        }
    )
assert(liveSpellsAfterStaleLayerState == "live"
    and liveSpellsAfterStaleLayer["Camelot Teleport"] == nil
    and liveSpellsAfterStaleLayer["Kandarin Monastery Teleport"],
    "an empty stale ability layer must not hide a populated live layer")

local missingSpells, missingSpellState = StandardSpellbook.ReadCastable(
    { GetComponent = function() return nil end }, { Component = {} })
assert(missingSpells == nil and missingSpellState == "unavailable",
    "a temporarily unloaded ability book must not look like a valid empty scan")

local grayKandarinLayer = {
    visible = false,
    IterateDynamicComponents = function(_, callback)
        callback({
            rgba = 0x333333FF,
            opConfig = {
                opBaseName = "Kandarin monastery Teleport",
                GetOpName = function(_, index)
                    return index == 0 and "Cast" or ""
                end,
            },
        }, false)
    end,
}
local whiteKandarinLayer = {
    visible = false,
    IterateDynamicComponents = function(_, callback)
        callback(kandarinAbilityEntry, false)
    end,
}
local spellsFromCompetingLayers = StandardSpellbook.ReadCastable(
    {
        GetComponent = function(_, componentID)
            if componentID == "component:gray-magic-abilities" then
                return grayKandarinLayer
            end
            if componentID == "component:white-magic-abilities" then
                return whiteKandarinLayer
            end
        end,
    },
    {
        Component = {
            TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                "component:gray-magic-abilities",
            TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                "component:white-magic-abilities",
        },
    }
)
assert(spellsFromCompetingLayers["Kandarin Monastery Teleport"],
    "equivalent hidden layouts must prefer the copy with live castable entries")

local nestedAbilityLayer = {
    visible = true,
    IterateDynamicComponents = function() end,
    IterateStaticComponents = function(_, callback)
        callback({
            IterateStaticComponents = function() end,
            IterateDynamicComponents = function(_, nestedCallback)
                nestedCallback(kandarinAbilityEntry, false)
            end,
        }, true)
    end,
}
local nestedSpells, nestedSpellState, nestedDetails =
    StandardSpellbook.ReadCastable(
        {
            GetComponent = function(_, componentID)
                return componentID == abilityLayerID and nestedAbilityLayer or nil
            end,
        },
        {
            Component = {
                TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                    abilityLayerID,
            },
        }
    )
assert(nestedSpellState == "live"
    and nestedSpells["Kandarin Monastery Teleport"]
    and nestedDetails.visited == 3,
    "spell discovery must traverse nested static and dynamic ability containers")

local callbackActive = false
local callbackScopedEntry = setmetatable({}, {
    __index = function(_, key)
        if not callbackActive then return nil end
        if key == "rgba" then return 0xFFFFFFFF end
        if key == "opConfig" then
            return {
                opBaseName = "<col=ffffff>Camelot\194\160Teleport</col>",
                GetOpName = function(_, index)
                    return index == 0 and "Cast" or ""
                end,
            }
        end
    end,
})
local callbackScopedLayer = {
    IterateStaticComponents = function() end,
    IterateDynamicComponents = function(_, callback)
        callbackActive = true
        callback(callbackScopedEntry, false)
        callbackActive = false
    end,
}
local callbackScopedSpells = StandardSpellbook.ReadCastable(
    {
        GetComponent = function(_, componentID)
            return componentID == abilityLayerID and callbackScopedLayer or nil
        end,
    },
    {
        Component = {
            TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
                abilityLayerID,
        },
    }
)
assert(callbackScopedSpells["Camelot Teleport"],
    "spell operation metadata must be consumed inside the iterator callback")

local kandarinSources = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = liveSpells,
    },
})
local foundKandarinSource = false
for _, source in ipairs(kandarinSources) do
    if source.transport.name == "Kandarin Monastery Teleport" then
        foundKandarinSource = source.x == 2606 and source.z == 3219
            and source.level == 0
    end
end
assert(foundKandarinSource,
    "an available Kandarin Monastery Teleport must become a route source")

local kandarinJob = assert(RoutePlanner.Start(
    3000, 3000, 0, 2607, 3222, 0, {
        useLodestones = false,
        useSpellbookTeleports = true,
        availableSpellbookTeleports = liveSpells,
        neighborMask = function() return 0xFF end,
    }
))
assert(kandarinJob.transport
    and kandarinJob.transport.name == "Kandarin Monastery Teleport",
    "the route planner should suggest an available Kandarin Monastery Teleport")

local unlabeledTargetX, unlabeledTargetZ = 2605, 3220
assert(MapLinks.FeatureAt(unlabeledTargetX, unlabeledTargetZ, 0) == nil,
    "the regression target must not have map-link feature metadata")
local unlabeledTargetJob = assert(RoutePlanner.Start(
    3000, 3000, 0, unlabeledTargetX, unlabeledTargetZ, 0, {
        useLodestones = false,
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {
            ["Kandarin Monastery Teleport"] = true,
        },
        neighborMask = function() return 0xFF end,
    }
))
assert(unlabeledTargetJob.transport
    and unlabeledTargetJob.transport.name == "Kandarin Monastery Teleport",
    "an unlabeled target should still select its useful transport")
local sourceRegionWalkingJob = assert(RoutePlanner.Start(
    3000, 3000, 0, unlabeledTargetX, unlabeledTargetZ, 0, {
        useLodestones = false,
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {
            ["Kandarin Monastery Teleport"] = true,
        },
        preferDirectWalking = true,
        neighborMask = function() return 0xFF end,
    }
))
assert(sourceRegionWalkingJob.transport == nil
    and sourceRegionWalkingJob.linkCount == 0,
    "a destination present in the current source region should walk directly")
local unlabeledTargetRoute
for _ = 1, 100 do
    local routeError, done
    unlabeledTargetRoute, routeError, done = RoutePlanner.Step(
        unlabeledTargetJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
assert(unlabeledTargetRoute
    and unlabeledTargetRoute[#unlabeledTargetRoute].x == unlabeledTargetX
    and unlabeledTargetRoute[#unlabeledTargetRoute].z == unlabeledTargetZ,
    "a transport route must draw from its landing to an unlabeled final target")
assert(unlabeledTargetRoute[#unlabeledTargetRoute - 1].transition,
    "the final target must be appended after the transport transition")

local camelotOverCatherbyJob = assert(RoutePlanner.Start(
    3200, 3200, 0, 2760, 3480, 0, {
        unlockedLodestones = { Catherby = true },
        useSpellbookTeleports = true,
        availableSpellbookTeleports = {
            ["Camelot Teleport"] = true,
        },
        neighborMask = function() return 0xFF end,
    }
))
assert(camelotOverCatherbyJob.transport
    and camelotOverCatherbyJob.transport.name == "Camelot Teleport",
    "an available Camelot Teleport must beat the farther Catherby lodestone")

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
assert(lodestoneJob.transport and lodestoneJob.transport.id == "lodestones"
    and lodestoneJob.transport.name == "Lumbridge",
    "a long route should select the closest useful lodestone")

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
assert(not radiusLimitedJob.transport,
    "a destination on the configured radius boundary should remain walking-only")

local outsideRadiusJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    minimumTeleportDistance = 155,
    neighborMask = function() return 0xFF end,
}))
assert(outsideRadiusJob.transport
    and outsideRadiusJob.transport.name == "Lumbridge",
    "lodestones should remain eligible just beyond the configured walking radius")

local walkingJob = assert(RoutePlanner.Start(3213, 3376, 0, 3230, 3220, 0, {
    useLodestones = false,
    neighborMask = function() return 0xFF end,
}))
assert(not walkingJob.transport, "the UI toggle must disable lodestone routing")

local lockedLodestoneJob = assert(RoutePlanner.Start(
    3213, 3376, 0, 3230, 3220, 0, {
        unlockedLodestones = {},
        neighborMask = function() return 0xFF end,
    }
))
assert(not lockedLodestoneJob.transport,
    "a lodestone absent from the character's unlock set must not be suggested")

local expensiveTeleportJob = assert(RoutePlanner.Start(
    3213, 3376, 0, 3230, 3220, 0, {
        transportTimes = { lodestones = 1000 },
        neighborMask = function() return 0xFF end,
    }
))
assert(not expensiveTeleportJob.transport,
    "configured transport times should participate in route selection")

local meiyerditchJob = assert(RoutePlanner.Start(
    3605, 3161, 1, 3588, 3173, 0, {
        useBoatTransports = false,
        useLodestones = false,
        maxVisitedTiles = 4096,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level)
        end,
    }
))
assert(meiyerditchJob.linkCount == 3,
    "the Meiyerditch dock route should schedule all three required obstacles")
local meiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    meiyerditchRoute, routeError, done = RoutePlanner.Step(
        meiyerditchJob, 64)
    assert(not routeError, routeError)
    if done then break end
end
assert(meiyerditchRoute
    and meiyerditchRoute[#meiyerditchRoute].x == 3588
    and meiyerditchRoute[#meiyerditchRoute].z == 3173
    and meiyerditchRoute[#meiyerditchRoute].level == 0,
    "the assembled Meiyerditch route should reach the city side of the floor")
local expectedMeiyerditchTransitions = {
    "Jump-onto Rock",
    "Climb-up Rock",
    "Climb-down Floor",
}
local meiyerditchTransitionIndex = 1
for _, tile in ipairs(meiyerditchRoute) do
    if tile.transition then
        assert(tile.transition.kind
                == expectedMeiyerditchTransitions[meiyerditchTransitionIndex],
            "the Meiyerditch dock transitions should retain their action order")
        meiyerditchTransitionIndex = meiyerditchTransitionIndex + 1
    end
end
assert(meiyerditchTransitionIndex == 4,
    "the Meiyerditch dock route should retain each anchored transition")

local icyeneToMeiyerditchJob = assert(RoutePlanner.Start(
    3683, 3180, 0, 3611, 3191, 0, {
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
    }
))
assert(icyeneToMeiyerditchJob.transport
    and icyeneToMeiyerditchJob.transport.name
        == "Icyene Graveyard to Meiyerditch via Burgh de Rott",
    "Icyene Graveyard should route to Meiyerditch through both boat rides")
local icyeneToMeiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    icyeneToMeiyerditchRoute, routeError, done = RoutePlanner.Step(
        icyeneToMeiyerditchJob, 128)
    assert(not routeError, routeError)
    if done then break end
end
assert(icyeneToMeiyerditchRoute
    and icyeneToMeiyerditchRoute[#icyeneToMeiyerditchRoute].x == 3611
    and icyeneToMeiyerditchRoute[#icyeneToMeiyerditchRoute].z == 3191,
    "the Icyene boat chain should resolve the requested Meiyerditch destination")
local boatTransitionNames = {}
for _, tile in ipairs(icyeneToMeiyerditchRoute) do
    if tile.transition and tile.transition.transportID == "boats" then
        boatTransitionNames[#boatTransitionNames + 1] = tile.transition.name
    end
end
assert(#boatTransitionNames == 2
    and boatTransitionNames[1] == "Icyene Graveyard to Burgh de Rott"
    and boatTransitionNames[2] == "Burgh de Rott to Meiyerditch",
    "the resolved route should anchor both required Myreque boat interactions")

local burghToNorthernMeiyerditchJob = assert(RoutePlanner.Start(
    3531, 3177, 0, 3617, 3249, 0, {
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
    }
))
assert(burghToNorthernMeiyerditchJob.transport
    and burghToNorthernMeiyerditchJob.transport.name
        == "Burgh de Rott to Meiyerditch",
    "a northern Meiyerditch target must not misuse the featureless Icyene landing")
local burghToNorthernMeiyerditchRoute
for _ = 1, 100 do
    local routeError, done
    burghToNorthernMeiyerditchRoute, routeError, done = RoutePlanner.Step(
        burghToNorthernMeiyerditchJob, 256)
    assert(not routeError, routeError)
    if done then break end
end
assert(burghToNorthernMeiyerditchRoute
    and burghToNorthernMeiyerditchRoute[
        #burghToNorthernMeiyerditchRoute].x == 3617
    and burghToNorthernMeiyerditchRoute[
        #burghToNorthernMeiyerditchRoute].z == 3249,
    "the full Burgh-to-northern-Meiyerditch obstacle route should resolve")

local meiyerditchEscapeJob = assert(RoutePlanner.Start(
    3590, 3331, 0, 3545, 3309, 0, {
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
    }
))
assert(meiyerditchEscapeJob.transport
    and meiyerditchEscapeJob.transport.id == "lodestones"
    and meiyerditchEscapeJob.transport.name == "Canifis",
    "an unreachable nearby target should be routable via the Canifis lodestone")
local meiyerditchEscapeRoute
for _ = 1, 300 do
    local routeError, done
    meiyerditchEscapeRoute, routeError, done = RoutePlanner.Step(
        meiyerditchEscapeJob, 256)
    assert(not routeError, routeError)
    if done then break end
end
assert(meiyerditchEscapeRoute
    and meiyerditchEscapeRoute[#meiyerditchEscapeRoute].x == 3545
    and meiyerditchEscapeRoute[#meiyerditchEscapeRoute].z == 3309,
    "the Canifis and Temple Trekking shortcut route should reach lower Morytania")

local function testItemRoutes()
    local function options(key, threshold, cost)
        return {
            useLodestones = false, useSpellbookTeleports = false,
            useBoatTransports = false, useSpiritTrees = false, useFairyRings = false,
            useOrthenDevices = false, useMagicCarpets = false,
            useItemTeleports = true, availableItemTeleports = { [key] = true },
            minimumTeleportDistance = threshold or 0,
            transportTimes = { item_teleports = cost or 1 },
            neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
        }
    end
    local function finish(job)
        for _ = 1, 64 do
            local nodes, routeError, done = RoutePlanner.Step(job, 256)
            assert(not routeError, routeError)
            if done then return assert(nodes) end
        end
        error("item route did not finish")
    end
    local dx, dz = { -1, 1, 0, 0, -1, 1, -1, 1 }, { 0, 0, -1, 1, -1, -1, 1, 1 }
    local function walkingNeighbor(x, z, level)
        local mask = Collision.NeighborMask(x, z, level)
        assert(mask ~= 0, string.format("landing %d,%d,%d cannot start walking", x, z, level))
        local direction = 1
        while mask & (1 << (direction - 1)) == 0 do direction = direction + 1 end
        return x + dx[direction], z + dz[direction]
    end
    local key = "item:lumbridge_teleport:lumbridge"
    local job = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key)))
    assert(job.transport and job.transport.id == "item_teleports")
    local nodes = finish(job)
    assert(nodes[2].transition.name == "Lumbridge"
        and nodes[2].transition.itemTeleportKey == key
        and nodes[2].transition.instruction == "Break Lumbridge teleport to Lumbridge"
        and #nodes > 2 and nodes[#nodes].x == 3221,
        "a real-collision tablet route must preserve its key, instruction and walking suffix")
    local equal = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 128)))
    assert(not equal.transport, "items must be excluded at the exact minimum-distance boundary")
    local above = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 127)))
    assert(above.transport and above.transport.id == "item_teleports")
    local expensive = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 0, 1000)))
    assert(not expensive.transport, "walking must remain preferable when cheaper")
    local kinshipKey = "item:ring_of_kinship:daemonheim"
    local kinshipX, kinshipZ = walkingNeighbor(3442, 3694, 0)
    local special = assert(RoutePlanner.Start(3213, 3376, 0, kinshipX, kinshipZ, 0, options(kinshipKey)))
    assert(special.transport and special.transport.id == "item_teleports")
    assert(finish(special)[2].transition.itemTeleportKey == kinshipKey,
        "a specialised equipment route must work with real collision and topology")
    local provider = require("src/transports/item_teleports")
    local families = {}
    for _, family in ipairs(provider.families) do families[family.id] = family end
    local function hasLanding(familyID, x, z, level)
        for _, destination in ipairs(families[familyID].destinations) do
            if destination.x == x and destination.z == z and destination.level == level then return true end
        end
        return false
    end
    local miscellaniaRings = {}
    for _, ring in ipairs(FairyRings.destinations) do
        if ring.code == "CIP" or ring.code == "DLQ" then miscellaniaRings[#miscellaniaRings + 1] = ring end
    end
    local fairyTargetX, fairyTargetZ = walkingNeighbor(3423, 3016, 0)
    local function verifyMiscellaniaAccess(key)
        local routeOptions = options(key)
        routeOptions.useFairyRings = true
        routeOptions.fairyRingAccess = true
        routeOptions.fairyRingDestinations = miscellaniaRings
        routeOptions.completedQuests = { ["The Fremennik Trials"] = true }
        local accessJob = assert(RoutePlanner.Start(3213, 3376, 0, fairyTargetX, fairyTargetZ, 0, routeOptions))
        local accessNodes = finish(accessJob)
        assert(accessNodes[2].transition.itemTeleportKey == key
            and accessNodes[2].level == 1,
            "luck-ring access must land upstairs in Miscellania, including Passage-stored rings")
        local openedThroneDoor, descended, usedFairyRing = false, false, false
        for _, node in ipairs(accessNodes) do
            local transition = node.transition
            if transition and transition.kind == "Open Throne Room Door" then
                openedThroneDoor = true
            elseif transition and transition.originLevel == 1 and transition.destinationLevel == 0 then
                assert(openedThroneDoor, "the route must leave the throne room before descending")
                descended = true
            elseif transition and transition.kind == "Fairy ring" then
                assert(descended and transition.name == "CIP to DLQ",
                    "the route must descend from the throne room before using CIP")
                usedFairyRing = true
            end
        end
        assert(usedFairyRing, "the corrected upstairs landing must still support genuine fairy-ring access")
    end
    for _, familyID in ipairs({
        "ring_of_wealth", "ring_of_fortune", "luck_of_the_dwarves", "hazelmeres_signet_ring",
    }) do
        assert(hasLanding(familyID, 2508, 3861, 1), familyID .. " must land in the upstairs throne room")
        verifyMiscellaniaAccess("item:" .. familyID .. ":miscellania")
    end
    verifyMiscellaniaAccess("passage:red:1:ring_of_wealth:miscellania")
    assert(hasLanding("miscellania_teleport", 2513, 3860, 0),
        "the separate Miscellania scroll must retain its ground-level landing")
    assert(hasLanding("ferocious_ring", 1738, 5312, 1), "Kuradal must retain the normalized source plane")
    local fremennik
    for _, destination in ipairs(families.ring_of_slaying.destinations) do
        if destination.x == 2792 and destination.z == 3615 then fremennik = destination end
    end
    assert(fremennik)
    local accessKey = "item:ring_of_slaying:" .. fremennik.id
    local boatOptions = options(accessKey)
    boatOptions.useBoatTransports = true
    boatOptions.completedQuests = { ["The Fremennik Trials"] = true }
    local boat = assert(RoutePlanner.Start(3213, 3376, 0, 2580, 3853, 0, boatOptions))
    assert(boat.transport and boat.transport.id == "boats"
        and boat.legs[1].transition.itemTeleportKey == accessKey,
        "preassembled boat access plans must retain the originless item access key")
    local function verifyLanding(family, destination)
        local x, z, level = destination.x, destination.z, destination.level
        local label = family.id .. ":" .. destination.id
        local targetX, targetZ = walkingNeighbor(x, z, level)
        local key = "item:" .. family.id .. ":" .. destination.id
        local routeOptions = options(key)
        routeOptions.maxVisitedTiles = 256
        local job, routeError = RoutePlanner.Start(0, 0, 0, targetX, targetZ, level, routeOptions)
        assert(job, label .. ": " .. tostring(routeError))
        assert(job.transport and job.transport.itemTeleportKey == key, label .. " cannot supply a usable source")
        local nodes = finish(job)
        assert(nodes[2].transition.itemTeleportKey == key and #nodes >= 3,
            label .. " must support a real post-landing walking suffix")
    end
    for _, family in ipairs(provider.families) do
        for _, destination in ipairs(family.destinations) do
            local x, z, level = destination.x, destination.z, destination.level
            assert(Collision.HasMapSquare(x, z), family.id .. ":" .. destination.id .. " lacks collision")
            local usable = false
            for dx = -2, 2 do
                for dz = -2, 2 do
                    if MapLinks.FeatureAt(x + dx, z + dz, level)
                        and Collision.NeighborMask(x + dx, z + dz, level) ~= 0 then usable = true end
                end
            end
            assert(usable, family.id .. ":" .. destination.id .. " lacks normal endpoint topology")
            verifyLanding(family, destination)
        end
    end
end
testItemRoutes()

print("route planner tests passed")

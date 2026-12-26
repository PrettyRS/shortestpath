package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local SpiritTrees = require("src/transports/spirit_trees")
local MagicCarpets = require("src/transports/magic_carpets")

local baselineCarpets = MagicCarpets.GetSources({ options = {} })
assert(#baselineCarpets == 20, "five quest-free carpet stations should form a directed network")
local allCarpets = MagicCarpets.GetSources({
    options = {
        completedQuests = {
            ["The Golem"] = true,
            ["Do No Evil"] = true,
            ["Icthlarin's Little Helper"] = true,
        },
    },
})
assert(#allCarpets == 72, "all carpet stations should expose direct and transferable journeys")
local monkeyDepartures = {}
local monkeyToNardah
for _, source in ipairs(allCarpets) do
    if source.transport.name:find("^Monkey Colony to ") then
        monkeyDepartures[#monkeyDepartures + 1] = source
        if source.transport.name == "Monkey Colony to Nardah via South Pollnivneach" then
            monkeyToNardah = source
        end
    end
end
assert(
    #monkeyDepartures == 8
        and monkeyToNardah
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
    "Monkey Colony routes should transfer at the South Pollnivneach merchant"
)

local carpetJob = assert(RoutePlanner.Start(3312, 3109, 0, 3400, 2918, 0, {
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
assert(
    carpetJob.transport.id == "magic_carpets" and carpetJob.transport.name == "Al Kharid to Nardah",
    "desert routes should select the nearest available magic-carpet journey"
)
local carpetRoute
for _ = 1, 128 do
    local route, routeError, done = RoutePlanner.Step(carpetJob, 256)
    assert(not routeError, routeError)
    if done then
        carpetRoute = route
        break
    end
end
assert(
    carpetRoute and carpetRoute[#carpetRoute].x == 3400 and carpetRoute[#carpetRoute].z == 2918,
    "magic-carpet routes should remain walkable after arrival"
)

local southPollTransferJob = assert(RoutePlanner.Start(3214, 2954, 0, 3416, 2885, 0, {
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
assert(
    southPollTransferJob.transport.id == "magic_carpets"
        and southPollTransferJob.transport.name == "Monkey Colony to Nardah via South Pollnivneach"
        and southPollTransferJob.linkCount == 2
        and southPollTransferJob.legs[1].transition.kind == "Magic carpet"
        and southPollTransferJob.legs[1].transition.destinationX == 3349
        and southPollTransferJob.legs[1].transition.destinationZ == 2942
        and southPollTransferJob.legs[2].transition.kind == "Magic carpet"
        and southPollTransferJob.legs[2].transition.originX == 3349
        and southPollTransferJob.legs[2].transition.originZ == 2942,
    "Monkey Colony routes to Nardah should change carpets at South Pollnivneach"
)

local spiritUnlocks = SpiritTrees.ReadUnlocks({
    VarPlayer = {
        ELFCITY_SPIRIT_TREE_UNLOCKED = { value = 1 },
        CONSTRUCTION_HOUSE_SPIRIT_TREE_MAPPED = { value = 1 },
        FARMING_SPIRIT_TREE_VARBIT_1 = { value = 20 },
        FARMING_SPIRIT_TREE_VARBIT_2 = { value = 20 },
        FARMING_SPIRIT_TREE_VARBIT_3 = { value = 3 },
        FARMING_SPIRIT_TREE_VARBIT_4 = { value = 20 },
    },
})
assert(
    spiritUnlocks.Etceteria
        and not spiritUnlocks.Brimhaven
        and spiritUnlocks["Port Sarim"]
        and spiritUnlocks["Manor Farm"]
        and spiritUnlocks.Prifddinas
        and spiritUnlocks["Player-owned house"],
    "only mature, usable farming spirit trees should be unlocked"
)
for _, tree in ipairs(SpiritTrees.destinations) do
    assert(
        MapLinks.FeatureAt(tree.x, tree.z, tree.level) ~= nil,
        tree.name .. " spirit-tree landing tile must be routable"
    )
end

local lockedSpiritSources = SpiritTrees.GetSources({
    directDistance = 100,
    minimumTransportDistance = 0,
    options = {
        completedQuests = {},
        availableSpiritTrees = {},
    },
})
assert(#lockedSpiritSources == 0, "the spirit-tree network must require Tree Gnome Village")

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
    if source.transport.name == "Battlefield of Khazard to Grand Exchange" then
        battlefieldToExchange = source
        break
    end
end
assert(
    battlefieldToExchange
        and #battlefieldToExchange.transportTransitions == 2
        and battlefieldToExchange.transportTransitions[1].destinationX == 2542
        and battlefieldToExchange.transportTransitions[2].originX == 2542,
    "restricted spirit-tree routes must pass through Tree Gnome Village"
)
local prifddinasToVillage
local villageToPrifddinas
for _, source in ipairs(hubSpiritSources) do
    if source.transport.name == "Prifddinas to Tree Gnome Village" then
        prifddinasToVillage = source
    elseif source.transport.name == "Tree Gnome Village to Prifddinas" then
        villageToPrifddinas = source
    end
end
assert(
    prifddinasToVillage and not villageToPrifddinas,
    "locked Prifddinas must remain an origin but not an arrival destination"
)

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
assert(
    exchangeToFarm
        and #exchangeToFarm.transportTransitions == 1
        and exchangeToFarm.x == 2661
        and exchangeToFarm.z == 3383,
    "The Path of Glouphrie must permit direct travel to unlocked grown trees"
)

local spiritJob = assert(RoutePlanner.Start(3185, 3511, 0, 2664, 3383, 0, {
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
}))
assert(
    spiritJob.transport
        and spiritJob.transport.id == "spirit_trees"
        and spiritJob.transport.name == "Grand Exchange to Manor Farm",
    "routing must consider unlocked spirit trees"
)

print("route networks tests passed")

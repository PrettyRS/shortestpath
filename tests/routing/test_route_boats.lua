package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local Boats = require("src/transports/boats")

local questBoatsByName = {}
for _, source in
    ipairs(Boats.GetSources({
        options = {
            useCharterShips = true,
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
        },
    }))
do
    questBoatsByName[source.transport.name] = source
end

local billTeachJob = assert(RoutePlanner.Start(3709, 3497, 0, 3684, 2954, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = true,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    completedQuests = { ["Cabin Fever"] = true },
    neighborMask = function() return 0xFF end,
}))
assert(
    billTeachJob.transport
        and billTeachJob.transport.name == "Port Phasmatys to Mos Le'Harmless with Bill Teach"
        and #billTeachJob.legs == 4
        and billTeachJob.legs[1].transition.kind == "Board Gangplank"
        and billTeachJob.legs[2].transition.kind == "Boat"
        and billTeachJob.legs[3].transition.kind == "Cross Gangplank",
    "Bill Teach routing should board, sail, and disembark in separate steps"
)
local piratePeteJob = assert(RoutePlanner.Start(3654, 3531, 0, 2152, 5075, 0, {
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
}))
assert(
    piratePeteJob.transport
        and piratePeteJob.transport.name == "Port Phasmatys to Braindeath Island with Pirate Pete"
        and piratePeteJob.legs[1].transition.kind == "Boat"
        and piratePeteJob.legs[1].transition.destinationX == 2162
        and piratePeteJob.legs[1].transition.destinationZ == 5114
        and piratePeteJob.legs[#piratePeteJob.legs].targetX == 2152
        and piratePeteJob.legs[#piratePeteJob.legs].targetZ == 5075,
    "Port Phasmatys routing should use Pirate Pete and leave the brewery"
)
local piratePeteRoute, piratePeteError, piratePeteDone
repeat
    piratePeteRoute, piratePeteError, piratePeteDone = RoutePlanner.Step(piratePeteJob, 512)
until piratePeteDone
assert(
    piratePeteRoute
        and not piratePeteError
        and piratePeteRoute[#piratePeteRoute].x == 2152
        and piratePeteRoute[#piratePeteRoute].z == 5075,
    "the complete Pirate Pete route should reach the selected island tile"
)
assert(
    questBoatsByName["Charter ship: Port Sarim to Catherby"].boatRoute.fare == 1000,
    "charter routes should retain their base fare"
)
assert(
    questBoatsByName["Charter ship: Port Sarim to Mos Le'Harmless"].x == 3671
        and questBoatsByName["Charter ship: Port Sarim to Mos Le'Harmless"].z == 2931
        and questBoatsByName["Charter ship: Mos Le'Harmless to Port Sarim"].originX == 3671
        and questBoatsByName["Charter ship: Mos Le'Harmless to Port Sarim"].originZ == 2931,
    "Mos Le'Harmless charter routes should use its RS3 dock tile"
)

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
assert(foundOoglogCharter, "live quest configs should unlock routes despite display punctuation")

local defaultBoatSources = Boats.GetSources({ options = {} })
for _, source in ipairs(defaultBoatSources) do
    assert(source.boatRoute.family ~= "charter", "charter ships should remain disabled until explicitly enabled")
end

local charterOnlySources = Boats.GetSources({
    options = {
        useBoatTransports = false,
        useCharterShips = true,
        completedQuests = {},
    },
})
assert(#charterOnlySources > 0, "charter ships should be usable independently of ordinary boats")
for _, source in ipairs(charterOnlySources) do
    assert(source.boatRoute.family == "charter", "disabling ordinary boats should retain only enabled charter routes")
end

local boatJob = assert(RoutePlanner.Start(3032, 3218, 0, 2958, 3148, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = true,
    neighborMask = function() return 0xFF end,
}))
assert(
    boatJob.transport and boatJob.transport.name == "Port Sarim to Musa Point",
    "routing between Port Sarim and Musa Point should select the ferry"
)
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
assert(
    boatTransitionIndex and boatTransitionIndex > 2,
    "a boat route must draw the walk to the dock before the crossing"
)
assert(
    boatRoute[boatTransitionIndex].transition.originX == 3028
        and boatRoute[boatTransitionIndex].transition.destinationX == 2956,
    "the boat transition must retain its boarding and arrival endpoints"
)
assert(
    boatRoute[#boatRoute].x == 2958 and boatRoute[#boatRoute].z == 3148,
    "a boat route must draw from the arrival dock to the final destination"
)

local waterbirthJob = assert(RoutePlanner.Start(2620, 3686, 0, 2548, 3757, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = true,
    completedQuests = {},
    neighborMask = function() return 0xFF end,
}))
assert(
    waterbirthJob.transport and waterbirthJob.transport.name == "Rellekka to Waterbirth Island",
    "routing from Rellekka to Waterbirth Island should select Jarvald's ferry"
)

local miscellaniaJob = assert(RoutePlanner.Start(3104, 3298, 0, 2580, 3853, 0, {
    useLodestones = true,
    unlockedLodestones = { ["Fremennik Province"] = true },
    useSpellbookTeleports = false,
    useBoatTransports = true,
    completedQuests = { ["The Fremennik Trials"] = true },
    neighborMask = function() return 0xFF end,
}))
assert(
    miscellaniaJob.transport and miscellaniaJob.transport.name == "Rellekka to Miscellania",
    "routing from Draynor to Miscellania should select the Rellekka ferry"
)
local miscellaniaTransitions = {}
for _, leg in ipairs(miscellaniaJob.legs) do
    if leg.transition then
        miscellaniaTransitions[#miscellaniaTransitions + 1] = leg.transition
    end
end
assert(
    #miscellaniaTransitions == 2
        and miscellaniaTransitions[1].transportID == "lodestones"
        and miscellaniaTransitions[1].name == "Fremennik Province"
        and miscellaniaTransitions[2].transportID == "boats"
        and miscellaniaTransitions[2].name == "Rellekka to Miscellania",
    "boat access should use the quickest available teleport before walking to the dock"
)

local apeAtollJob = assert(RoutePlanner.Start(2484, 3486, 1, 2802, 2711, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = true,
    completedQuests = { ["Monkey Madness"] = true },
    neighborMask = function() return 0xFF end,
}))
assert(
    apeAtollJob.transport and apeAtollJob.transport.name == "Grand Tree to Ape Atoll via Crash Island",
    "Ape Atoll routing should select the complete glider and boat passage"
)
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
assert(
    #apeTransitions == 3
        and apeTransitions[1].name == "Grand Tree to Gnome glider hangar"
        and apeTransitions[1].destinationX == 2648
        and apeTransitions[1].destinationZ == 4519
        and apeTransitions[2].name == "Gnome glider hangar to Crash Island"
        and apeTransitions[2].originX == 2648
        and apeTransitions[2].originZ == 4519
        and apeTransitions[3].name == "Crash Island to Ape Atoll",
    "the Ape Atoll route must preserve Daero, Waydar, and Lumdo as separate steps"
)
assert(MapLinks.FeatureAt(2648, 4519, 0) ~= nil, "the Gnome glider hangar transition must use a routable tile")

local function gliderSource(options, routeName)
    for _, source in ipairs(Boats.GetSources({ options = options })) do
        if source.transport.name == routeName then return source end
    end
    return nil
end
local gliderQuests = { ["The Grand Tree"] = true }
local alKharidGlider = "Al Kharid to Grand Tree"
assert(not gliderSource({ useBoatTransports = true, completedQuests = {} }, alKharidGlider))
assert(
    not gliderSource(
        { useBoatTransports = false, useCharterShips = true, completedQuests = gliderQuests },
        alKharidGlider
    )
)
local glider = assert(gliderSource({ useBoatTransports = true, completedQuests = gliderQuests }, alKharidGlider))
assert(glider.originX == 3283 and glider.originZ == 3212 and glider.x == 2464 and glider.level == 3)
assert(glider.transport.kind == "Gnome glider" and glider.interactionRadius == 3)
assert(gliderSource({ useBoatTransports = true, completedQuests = gliderQuests }, "Grand Tree to Varrock Dig Site"))
assert(not gliderSource({ useBoatTransports = true, completedQuests = gliderQuests }, "Varrock Dig Site to Grand Tree"))
assert(not gliderSource({ useBoatTransports = true, completedQuests = gliderQuests }, "Grand Tree to Feldip Hills"))
assert(not gliderSource({ useBoatTransports = true, completedQuests = gliderQuests }, "Grand Tree to Prifddinas"))
assert(gliderSource({
    useBoatTransports = true,
    completedQuests = { ["The Grand Tree"] = true, ["One Small Favour"] = true },
}, "Grand Tree to Feldip Hills"))
assert(gliderSource({
    useBoatTransports = true,
    completedQuests = { ["The Grand Tree"] = true, ["Plague's End"] = true },
}, "Grand Tree to Prifddinas"))
local gliderJob = assert(RoutePlanner.Start(3283, 3212, 0, 2850, 3493, 1, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useItemTeleports = false,
    useBoatTransports = true,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = false,
    useMagicCarpets = false,
    completedQuests = gliderQuests,
    neighborMask = function() return 0xFF end,
}))
assert(
    gliderJob.transport
        and gliderJob.transport.kind == "Gnome glider"
        and gliderJob.transport.name == "Al Kharid to White Wolf Mountain via Grand Tree",
    "Gnome glider journeys should transfer at the Grand Tree without a teleport"
)
local gliderLegs = {}
for _, leg in ipairs(gliderJob.legs) do
    if leg.transition and leg.transition.transportID == "boats" then
        gliderLegs[#gliderLegs + 1] = leg.transition
    end
end
assert(
    #gliderLegs == 2
        and gliderLegs[1].kind == "Gnome glider"
        and gliderLegs[1].destinationLevel == 3
        and gliderLegs[2].originLevel == 3
        and gliderLegs[2].destinationLevel == 1
)

local boatsDisabledJob = assert(RoutePlanner.Start(3032, 3218, 0, 2958, 3148, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    neighborMask = function() return 0xFF end,
}))
assert(not boatsDisabledJob.transport, "callers must be able to disable boat transports")

print("route boats tests passed")

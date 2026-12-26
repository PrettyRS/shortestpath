package.path = "./?.lua;./?/init.lua;" .. package.path

local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local Boats = require("src/transports/boats")

for _, boat in ipairs(Boats.routes) do
    if boat.family ~= "havenhythe_canoe" and boat.family ~= "myreque_boat" then
        assert(
            MapLinks.FeatureAt(boat.originX, boat.originZ, boat.originLevel) ~= nil,
            boat.name .. " must have a routable boarding tile"
        )
        assert(MapLinks.FeatureAt(boat.x, boat.z, boat.level) ~= nil, boat.name .. " must have a routable arrival tile")
    end
end
local boatSources = Boats.GetSources({
    options = {
        availableBoatRoutes = {
            ["Port Sarim to Musa Point"] = true,
        },
    },
})
assert(
    #boatSources == 1
        and boatSources[1].originX == 3028
        and boatSources[1].x == 2956
        and boatSources[1].transport.id == "boats",
    "boat availability should restrict the origin-aware sources"
)

local unrestrictedBoatSources = Boats.GetSources({
    options = { completedQuests = {}, useCharterShips = true },
})
local unrestrictedByName = {}
for _, source in ipairs(unrestrictedBoatSources) do
    unrestrictedByName[source.transport.name] = source
end
assert(
    unrestrictedByName["Port Sarim to Void Knights' Outpost"]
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
        and not unrestrictedByName["Havenhythe canoe: Wendlewick (Farm) to Amberfell"],
    "quest-gated boat routes must fail closed while public services remain available"
)
local coldWarBoatSources = Boats.GetSources({
    options = { startedQuests = { ["Cold War"] = true } },
})
local coldWarBoatsByName = {}
for _, source in ipairs(coldWarBoatSources) do
    coldWarBoatsByName[source.transport.name] = source
end
assert(
    coldWarBoatsByName["Rellekka to Iceberg"]
        and coldWarBoatsByName["Iceberg to Rellekka"]
        and coldWarBoatsByName["Rellekka to Iceberg"].originX == 2707
        and coldWarBoatsByName["Rellekka to Iceberg"].originZ == 3736
        and coldWarBoatsByName["Rellekka to Iceberg"].x == 2660
        and coldWarBoatsByName["Rellekka to Iceberg"].z == 3989
        and coldWarBoatsByName["Rellekka to Iceberg"].level == 1,
    "starting Cold War should unlock both directions of the Iceberg boat"
)
local mammothBoat = unrestrictedByName["Rellekka to Mammoth iceberg"]
local mammothReturn = unrestrictedByName["Mammoth iceberg to Rellekka"]
assert(
    mammothBoat
        and mammothBoat.originX == 2707
        and mammothBoat.originZ == 3736
        and mammothBoat.x == 2462
        and mammothBoat.z == 3993
        and mammothBoat.level == 1
        and mammothReturn
        and mammothReturn.originX == 2462
        and mammothReturn.originZ == 3993
        and mammothReturn.originLevel == 1,
    "the unrestricted Mammoth iceberg ship should work in both directions"
)
assert(
    not unrestrictedByName["Port Phasmatys to Mos Le'Harmless with Bill Teach"]
        and not unrestrictedByName["Port Phasmatys to Braindeath Island with Pirate Pete"]
        and unrestrictedByName["Port Phasmatys to Dragontooth Island with the Ghost Captain"],
    "Phasmatys boat availability should respect Cabin Fever and Rum Deal"
)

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
assert(
    myrequeBoatsByName["Burgh de Rott to Meiyerditch"]
        and myrequeBoatsByName["Meiyerditch to Burgh de Rott"]
        and myrequeBoatsByName["Burgh de Rott to Icyene Graveyard"]
        and myrequeBoatsByName["Icyene Graveyard to Burgh de Rott"]
        and myrequeBoatsByName["Icyene Graveyard to Meiyerditch via Burgh de Rott"]
        and myrequeBoatsByName["Meiyerditch to Icyene Graveyard via Burgh de Rott"]
        and not myrequeBoatsByName["Meiyerditch to Icyene Graveyard"]
        and not myrequeBoatsByName["Icyene Graveyard to Meiyerditch"],
    "the Myreque boat network should compose its two-hop services through Burgh de Rott"
)
local icyeneToMeiyerditch = myrequeBoatsByName["Icyene Graveyard to Meiyerditch via Burgh de Rott"]
assert(
    #icyeneToMeiyerditch.transportTransitions == 2
        and icyeneToMeiyerditch.transportTransitions[1].name == "Icyene Graveyard to Burgh de Rott"
        and icyeneToMeiyerditch.transportTransitions[2].name == "Burgh de Rott to Meiyerditch",
    "Icyene-to-Meiyerditch routing should retain two separately anchored boat rides"
)
local burghToMeiyerditch = myrequeBoatsByName["Burgh de Rott to Meiyerditch"]
assert(
    burghToMeiyerditch.originX == 3525
        and burghToMeiyerditch.originZ == 3170
        and burghToMeiyerditch.originLevel == 0
        and burghToMeiyerditch.x == 3605
        and burghToMeiyerditch.z == 3161
        and burghToMeiyerditch.level == 1,
    "the Burgh de Rott service should land on Meiyerditch's upper dock"
)
local icyeneToBurgh = myrequeBoatsByName["Icyene Graveyard to Burgh de Rott"]
assert(
    icyeneToBurgh.originX == 3674
        and icyeneToBurgh.originZ == 3170
        and icyeneToBurgh.originLevel == 0
        and icyeneToBurgh.x == 3525
        and icyeneToBurgh.z == 3170,
    "the Icyene Graveyard service should return to Burgh de Rott"
)

local darknessOnlyBoatSources = Boats.GetSources({
    options = {
        completedQuests = {
            ["The Darkness of Hallowvale"] = true,
        },
    },
})
for _, source in ipairs(darknessOnlyBoatSources) do
    assert(
        source.transport.name ~= "Burgh de Rott to Icyene Graveyard"
            and source.transport.name ~= "Icyene Graveyard to Burgh de Rott"
            and source.transport.name ~= "Icyene Graveyard to Meiyerditch via Burgh de Rott"
            and source.transport.name ~= "Meiyerditch to Icyene Graveyard via Burgh de Rott",
        "Icyene Graveyard boats must remain locked before The Lord of Vampyrium"
    )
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
assert(
    canoesByName["Havenhythe canoe: Wendlewick (Burnt Lobster Tavern) to Amberfell"]
        and canoesByName["Havenhythe canoe: Amberfell to Wendlewick (Grotto)"]
        and canoesByName["Havenhythe canoe: Wendlewick (Farm) to Amberfell"].landingX == 3763,
    "repairing every Havenhythe station must unlock the complete canoe network"
)

local canoeJob = assert(RoutePlanner.Start(3484, 1504, 0, 3652, 1559, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = true,
    completedAchievements = {
        ["Canoe Fix It? Yes You Can!"] = true,
    },
    neighborMask = function() return 0xFF end,
}))
assert(
    canoeJob.transport
        and canoeJob.transport.name == "Havenhythe canoe: Wendlewick (Burnt Lobster Tavern) to Wendlewick (Farm)",
    "routing across Havenhythe should select the nearest canoe crossing"
)
local canoeLeg
for _, leg in ipairs(canoeJob.legs) do
    if leg.transition and leg.transition.transportID == "boats" then
        canoeLeg = leg
        break
    end
end
assert(
    canoeLeg
        and canoeLeg.targetBlocked
        and canoeLeg.nearestTargetRadius == 2
        and canoeLeg.transition.walkDestinationX == 3650
        and canoeLeg.transition.walkDestinationZ == 1559,
    "canoe routes must walk beside the station and resume from its landing tile"
)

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
assert(
    questBoatsByName["Port Sarim to Waiko"]
        and questBoatsByName["Grand Tree to Ape Atoll via Crash Island"]
        and questBoatsByName["Rellekka to Miscellania"]
        and questBoatsByName["Rellekka to Neitiznot"]
        and questBoatsByName["Rellekka to Jatizso"]
        and questBoatsByName["Charter ship: Port Sarim to Port Tyras"]
        and questBoatsByName["Charter ship: Catherby to Menaphos"],
    "completed quests must unlock their corresponding special and charter routes"
)
local billTeachOutbound = questBoatsByName["Port Phasmatys to Mos Le'Harmless with Bill Teach"]
local billTeachReturn = questBoatsByName["Mos Le'Harmless to Port Phasmatys with Bill Teach"]
assert(
    billTeachOutbound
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
    "Bill Teach routes should connect the two ship decks above their gangplanks"
)
local piratePeteOutbound = questBoatsByName["Port Phasmatys to Braindeath Island with Pirate Pete"]
assert(
    piratePeteOutbound
        and piratePeteOutbound.originX == 3680
        and piratePeteOutbound.originZ == 3536
        and piratePeteOutbound.x == 2162
        and piratePeteOutbound.z == 5114
        and piratePeteOutbound.level == 1,
    "Pirate Pete should use Braindeath Island's brewery landing"
)
local ghostCaptainOutbound = questBoatsByName["Port Phasmatys to Dragontooth Island with the Ghost Captain"]
local ghostCaptainReturn = questBoatsByName["Dragontooth Island to Port Phasmatys with the Ghost Captain"]
assert(
    ghostCaptainOutbound
        and ghostCaptainOutbound.originX == 3703
        and ghostCaptainOutbound.originZ == 3487
        and ghostCaptainOutbound.x == 3792
        and ghostCaptainOutbound.z == 3560
        and ghostCaptainOutbound.boatRoute.fare == nil
        and ghostCaptainOutbound.transport.instruction == "Travel with the Ghost Captain to Dragontooth Island"
        and ghostCaptainReturn
        and ghostCaptainReturn.boatRoute.fare == nil,
    "the Ghost Captain should provide free travel in both directions on RS3"
)

print("route boats_sources tests passed")

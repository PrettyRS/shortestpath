package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")
local FairyRings = require("src/transports/fairy_rings")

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
    local nearbyWizardTowerJob = assert(RoutePlanner.Start(3308, 3121, 0, 3087, 3144, 0, wizardTowerFairyOptions))
    local fartherWizardTowerJob = assert(RoutePlanner.Start(3308, 3121, 0, 3102, 3164, 0, wizardTowerFairyOptions))
    assert(
        nearbyWizardTowerJob.transport.name == "CIQ to DIS"
            and fartherWizardTowerJob.transport.name == "CIQ to DIS"
            and fartherWizardTowerJob.estimatedCost < math.max(math.abs(3102 - 3010), math.abs(3164 - 3215)),
        "a featureless fairy-ring tile should connect to its adjacent walkable surface"
    )
end

local testFairyRings = {
    { code = "AIP", name = "Zanaris", x = 2412, z = 4434, level = 0, localOriginOnly = true },
    { code = "AIQ", name = "Mudskipper Point", x = 2996, z = 3114, level = 0 },
    { code = "DKR", name = "Edgeville", x = 3129, z = 3496, level = 0 },
    { code = "BJS", name = "The Lost Grove", x = 1935, z = 3139, level = 0, requiresUnlock = true },
}
assert(#FairyRings.GetSources({ options = {
    fairyRingDestinations = testFairyRings,
} }) == 0, "fairy rings must fail closed when network access is unknown")
assert(#FairyRings.GetSources({
    options = {
        startedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
        fairyRingDestinations = testFairyRings,
    },
}) == 4, "started Fairy Tale II must enable the ordinary fairy-ring network")
assert(#FairyRings.GetSources({
    options = {
        completedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
        fairyRingDestinations = testFairyRings,
    },
}) == 4, "completed Fairy Tale II must retain ordinary fairy-ring access")
assert(#FairyRings.GetSources({
    options = {
        completedQuests = { ["A Fairy Tale II - Cure a Queen"] = true },
        hasFairyRingStaff = false,
        fairyRingDestinations = testFairyRings,
    },
}) == 0, "callers must be able to report that no fairy-ring staff is available")
local fairySources = FairyRings.GetSources({
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
    },
})
assert(
    #fairySources == 4 and fairySources[1].transport.id == "fairy_rings",
    "enclosed rings must not become remote boarding points"
)
local localFairySources = FairyRings.GetSources({
    start = { x = 2412, z = 4434, level = 0 },
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
    },
})
assert(#localFairySources == 6, "an enclosed ring must become a boarding point when the player is nearby")
local partialQuestRings = {
    { code = "DKR", name = "Edgeville", x = 3129, z = 3496, level = 0 },
    { code = "DLP", name = "Amberfell", x = 4446, z = 3393, level = 0, partialQuest = "Secrets of Amberfell" },
}
assert(#FairyRings.GetSources({
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = partialQuestRings,
    },
}) == 0, "partial-quest fairy rings must fail closed before the quest starts")
assert(#FairyRings.GetSources({
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = partialQuestRings,
        startedQuests = { ["Secrets of Amberfell"] = true },
    },
}) == 2, "starting the required quest must expose a partial-quest fairy ring")
local unlockedFairySources = FairyRings.GetSources({
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
        availableFairyRings = { BJS = true },
    },
})
assert(#unlockedFairySources == 9, "explicit unlocks must add repaired or partially gated fairy rings")
local fallbackFairySources = FairyRings.GetSources({
    options = {
        fairyRingAccess = true,
        fairyRingDestinations = testFairyRings,
        excludedFairyRingOrigins = { AIQ = true },
        excludedFairyRingDestinations = { BJS = true },
    },
})
assert(
    #fallbackFairySources == 2
        and fallbackFairySources[1].transport.name == "DKR to AIP"
        and fallbackFairySources[2].transport.name == "DKR to AIQ",
    "failed fairy-ring origins and destinations must be excluded on retry"
)

local fairyJob = assert(RoutePlanner.Start(2996, 3114, 0, 3131, 3496, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useSpiritTrees = false,
    useFairyRings = true,
    fairyRingAccess = true,
    fairyRingDestinations = testFairyRings,
    neighborMask = function() return 0xFF end,
}))
assert(
    fairyJob.transport and fairyJob.transport.id == "fairy_rings" and fairyJob.transport.name == "AIQ to DKR",
    "routing must consider usable fairy-ring journeys: "
        .. tostring(fairyJob.transport and fairyJob.transport.id)
        .. "/"
        .. tostring(fairyJob.transport and fairyJob.transport.name)
)

local legendsToSinclairJob = assert(RoutePlanner.Start(2740, 3351, 0, 2676, 3587, 0, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useSpiritTrees = false,
    useFairyRings = true,
    completedQuests = {
        ["A Fairy Tale II - Cure a Queen"] = true,
    },
    neighborMask = function() return 0xFF end,
}))
assert(
    legendsToSinclairJob.transport
        and legendsToSinclairJob.transport.id == "fairy_rings"
        and legendsToSinclairJob.transport.name == "BLR to DJR",
    "a Fairy Tale II user beside BLR must route through DJR"
)

local blockedRingJob = assert(RoutePlanner.Start(2736, 3346, 0, 2695, 3583, 0, {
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
}))
local blockedRingRoute, blockedRingError, blockedRingDone
repeat
    blockedRingRoute, blockedRingError, blockedRingDone = RoutePlanner.Step(blockedRingJob, 512)
until blockedRingDone
assert(
    blockedRingRoute
        and not blockedRingError
        and blockedRingJob.transport.name == "BLR to CJR"
        and blockedRingRoute[#blockedRingRoute].x == 2695
        and blockedRingRoute[#blockedRingRoute].z == 3583,
    "fairy-ring routes must stop beside a blocked ring object before travelling"
)
assert(
    blockedRingJob.resolvedTargetX == nil and blockedRingJob.resolvedTargetZ == nil,
    "snapping beside an entry ring must not replace the final destination"
)

local amberfellDestination
for _, destination in ipairs(FairyRings.destinations) do
    if destination.code == "DLP" then amberfellDestination = destination end
end
assert(
    amberfellDestination and amberfellDestination.x == 3742 and amberfellDestination.z == 1601,
    "Amberfell must use its source-world coordinate rather than its region copy"
)

local havenhytheDestination
for _, destination in ipairs(FairyRings.destinations) do
    if destination.code == "BKS" then havenhytheDestination = destination end
end
assert(
    havenhytheDestination and havenhytheDestination.x == 3599 and havenhytheDestination.z == 1410,
    "Havenhythe must use its source-world coordinate rather than its region copy"
)

local havenhytheJob = assert(RoutePlanner.Start(3129, 3496, 0, 3599, 1410, 0, {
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
}))
local havenhytheRoute, havenhytheError, havenhytheDone
repeat
    havenhytheRoute, havenhytheError, havenhytheDone = RoutePlanner.Step(havenhytheJob, 512)
until havenhytheDone
assert(
    havenhytheRoute
        and not havenhytheError
        and havenhytheJob.transport
        and havenhytheJob.transport.name == "DKR to BKS"
        and havenhytheRoute[#havenhytheRoute].x == 3599
        and havenhytheRoute[#havenhytheRoute].z == 1410,
    "a Havenhythe pin must route through BKS"
)

local amberfellSourceWorldJob = assert(RoutePlanner.Start(2720, 3346, 0, 3749, 1602, 0, {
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
}))
local amberfellSourceWorldRoute, amberfellSourceWorldError, amberfellSourceWorldDone
repeat
    amberfellSourceWorldRoute, amberfellSourceWorldError, amberfellSourceWorldDone =
        RoutePlanner.Step(amberfellSourceWorldJob, 512)
until amberfellSourceWorldDone
assert(
    amberfellSourceWorldRoute
        and not amberfellSourceWorldError
        and amberfellSourceWorldJob.transport
        and amberfellSourceWorldJob.transport.name == "BLR to DLP"
        and amberfellSourceWorldRoute[#amberfellSourceWorldRoute].x == 3749
        and amberfellSourceWorldRoute[#amberfellSourceWorldRoute].z == 1602,
    "a source-world Amberfell pin must route through DLP"
)

print("route fairy_rings tests passed")

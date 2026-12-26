package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local Lodestones = require("src/transports/lodestones")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")

local function unlockVariables(primary, secondary, fort)
    return {
        VarPlayer = {
            THAS_TELEPORT_HUBS_VAR1 = { value = primary },
            THAS_TELEPORT_HUBS_VAR2 = { value = secondary },
            PLAYER_FORT_LODESTONE = { value = fort },
        },
    }
end

local capturedUnlocks, scanMode = Lodestones.ReadUnlocks(unlockVariables(-1409286145, 3, 0))
assert(
    scanMode == "variables"
        and capturedUnlocks.Lumbridge
        and capturedUnlocks.Wendlewick
        and not capturedUnlocks.Prifddinas
        and not capturedUnlocks["Fort Forinthry"],
    "the captured player variables must identify Prifddinas and Fort Forinthry as locked"
)

local allPrimaryBits = (1 << 28) - 1
local allUnlocks = Lodestones.ReadUnlocks(unlockVariables(allPrimaryBits, 1, 1))
assert(
    allUnlocks.Prifddinas and allUnlocks["Fort Forinthry"],
    "the dedicated Fort flag and primary bit must both permit unlocked destinations"
)
local fortLocked = Lodestones.ReadUnlocks(unlockVariables(allPrimaryBits, 1, 0))
assert(not fortLocked["Fort Forinthry"], "the dedicated Fort unlock flag must override its set primary bit")

local pendingUnlocks, pendingState = Lodestones.ReadUnlocks({ VarPlayer = {} })
assert(
    pendingUnlocks == nil and pendingState == "not_ready",
    "missing player variables must not become an empty unlock set"
)
local unavailableUnlocks, unavailableState = Lodestones.ReadUnlocks({})
assert(
    unavailableUnlocks == nil and unavailableState == "unavailable",
    "an unavailable VarPlayer namespace must not become an empty unlock set"
)

local spellbookSources = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = {
            ["Varrock Teleport"] = true,
        },
    },
})
assert(
    #spellbookSources == 1
        and spellbookSources[1].transport.id == "standard_spellbook"
        and spellbookSources[1].transport.instruction == "Cast Varrock Teleport",
    "standard spellbook teleports must be exposed by their own provider"
)
assert(
    StandardSpellbook.IsEnabled({
        directDistance = 100,
        minimumTransportDistance = 0,
        options = {
            useSpellbookTeleports = true,
            availableSpellbookTeleports = {},
        },
    }),
    "the standard spellbook provider should accept an explicit availability set"
)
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
    assert(
        expected and destination.x == expected[1] and destination.z == expected[2] and destination.level == expected[3],
        "unexpected spellbook destination: " .. destination.name
    )
    expectedSpellbookDestinations[destination.name] = nil
end
assert(
    next(expectedSpellbookDestinations) == nil,
    "the spellbook transport model is missing a probed fixed destination"
)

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
assert(
    maxGuildGarden.x == 2276 and maxGuildGarden.z == 3327 and maxGuildGarden.level == 1,
    "the cleared Max Guild toggle should route to the garden"
)
assert(
    maxGuildTower.x == 2276 and maxGuildTower.z == 3313 and maxGuildTower.level == 1,
    "the set Max Guild toggle should route inside the tower"
)
local maxGuildFromVarbit = StandardSpellbook.ResolveDestination(
    { name = "Max Guild Teleport" },
    {},
    { VarPlayer = {
        ELFCITY_MAX_GUILD_TELE_TOGGLE = { value = 1 },
    } }
)
assert(maxGuildFromVarbit.z == 3313, "the named Max Guild VarBit should select the live teleport destination")
assert(
    MapLinks.FeatureAt(maxGuildGarden.x, maxGuildGarden.z, maxGuildGarden.level) ~= nil
        and MapLinks.FeatureAt(maxGuildTower.x, maxGuildTower.z, maxGuildTower.level) ~= nil,
    "both Max Guild teleport destinations must be routable"
)

local prifddinasLodestone
for _, destination in ipairs(Lodestones.destinations) do
    if destination.name == "Prifddinas" then
        prifddinasLodestone = destination
        break
    end
end
assert(
    prifddinasLodestone
        and prifddinasLodestone.level == 1
        and MapLinks.FeatureAt(prifddinasLodestone.x, prifddinasLodestone.z, prifddinasLodestone.level) ~= nil,
    "the Prifddinas lodestone must land on its routable city layer"
)

local prifddinasJob = assert(RoutePlanner.Start(3213, 3376, 0, 2208, 3360, 1, {
    useLodestones = true,
    unlockedLodestones = { Prifddinas = true },
    useSpellbookTeleports = true,
    availableSpellbookTeleports = {
        ["Max Guild Teleport"] = true,
    },
    maxGuildTeleportToggle = 0,
    useBoatTransports = false,
    neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
}))
assert(
    prifddinasJob.transport
        and prifddinasJob.transport.id == "lodestones"
        and prifddinasJob.transport.name == "Prifddinas",
    "Prifddinas routing should prefer its closer lodestone over Max Guild Teleport"
)

local prifddinasEntranceJob = assert(RoutePlanner.Start(2242, 3250, 0, 2208, 3360, 1, {
    useLodestones = false,
    useSpellbookTeleports = false,
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useOrthenDevices = false,
    useMagicCarpets = false,
    neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
}))
for _, job in ipairs({ prifddinasJob, prifddinasEntranceJob }) do
    local result
    for _ = 1, 128 do
        local route, routeError, done = RoutePlanner.Step(job, 512)
        assert(not routeError, routeError)
        if done then
            result = route
            break
        end
    end
    local last = assert(result and result[#result], "the Prifddinas route must complete")
    assert(
        last.x == 2208 and last.z == 3360 and last.level == 1,
        "both lodestone and entrance routes must reach the requested city tile"
    )
    for i = 2, #result do
        local from, to = result[i - 1], result[i]
        if not to.transition then
            assert(
                from.level == to.level and Collision.CanStep(from.x, from.z, to.x, to.z, to.level),
                "Prifddinas walking must respect actual collision and floor transitions"
            )
        end
    end
end

assert(#AncientSpellbook.destinations == 8, "all fixed Ancient Magicks teleports should be modeled")
assert(#LunarSpellbook.destinations == 13, "all verified fixed Lunar teleports should be modeled")

print("route lodestones tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")
local Boats = require("src/transports/boats")
local BoatRoutes = require("src/transports/boat_routes")
local Standard = require("src/transports/standard_spellbook")
local MapCoordinates = require("src/world_map/coordinates")
local FairyRings = require("src/transports/fairy_rings")

local function sourceAt(x, z, expectedX, expectedZ)
    local sx, sz = MapCoordinates.ToSource(x, z)
    assert(sx == expectedX and sz == expectedZ, ("wrong source for %d,%d"):format(x, z))
    local dx, dz = MapCoordinates.ToSurface(sx, sz)
    assert(dx == x and dz == z, "mapped tiles must round-trip")
end
sourceAt(4164, 3311, 3460, 1519)
sourceAt(4186, 3346, 3482, 1554)
sourceAt(4266, 3280, 3562, 1488)
sourceAt(4603, 3432, 3899, 1640)
sourceAt(4590, 3284, 3886, 1492)
sourceAt(4032, 3264, 3328, 1472)
sourceAt(4863, 3583, 4159, 1791)
for _, coordinate in ipairs({
    { 3200, 3400 },
    { 3200, 9800 },
    { 4032, 3072 },
    { 4863, 3584 },
    { 4864, 3500 },
    { 4031, 3264 },
}) do
    sourceAt(coordinate[1], coordinate[2], coordinate[1], coordinate[2])
end
for _, coordinate in ipairs({ { 3327, 1472 }, { 3328, 1280 }, { 4159, 1792 }, { 4160, 1700 } }) do
    local x, z = MapCoordinates.ToSurface(coordinate[1], coordinate[2])
    assert(x == coordinate[1] and z == coordinate[2], "unmapped corners must not be translated")
end

local function sources(options)
    local byName = {}
    for _, source in ipairs(Boats.GetSources({ options = options })) do
        byName[source.transport.name] = source
    end
    return byName
end
local outward, homeward = "Port Sarim to Wendlewick", "Wendlewick to Port Sarim"
assert(not sources({})[outward], "unknown ferry unlock must fail closed")
assert(
    not sources({ startedQuests = { ["Visions of Havenhythe"] = true } })[outward],
    "starting Visions is not sufficient evidence that Lorris has agreed to sail"
)
local unlocked = { completedQuests = { ["Visions of Havenhythe"] = true } }
assert(sources(unlocked)[outward] and sources(unlocked)[homeward], "completed Visions unlocks both ferry directions")
assert(
    not sources({ useBoatTransports = false, completedQuests = unlocked.completedQuests })[outward],
    "disabling boats must disable the ferry"
)
assert(
    sources({ availableBoatRoutes = { [outward] = true } })[outward],
    "an explicitly known mid-quest ferry unlock remains usable"
)

local function canoe(from, to) return "Havenhythe canoe: " .. from .. " to " .. to end
local farm = "Wendlewick (Farm)"
local repaired = { repairedCanoeStations = { [farm] = true, Heathervein = true }, completedAchievements = {} }
local partial = sources(repaired)
assert(
    partial[canoe(farm, "Heathervein")] and partial[canoe("Heathervein", farm)],
    "two repaired stations must work without the all-stations achievement"
)
assert(not partial[canoe(farm, "Linbog")] and not partial[canoe("Linbog", farm)], "both endpoints must be repaired")
assert(not sources({ completedAchievements = {} })[canoe(farm, "Heathervein")], "unknown repairs must fail closed")
local all = sources({ completedAchievements = { ["Canoe Fix It? Yes You Can!"] = true } })
for _, station in ipairs(BoatRoutes.canoeStations) do
    if station.name ~= farm then
        assert(
            all[canoe(farm, station.name)] and all[canoe(station.name, farm)],
            "the completed achievement must unlock each station in both directions"
        )
    end
end
local previousVar, previousConfig = var, config
var = {
    VarPlayer = {
        havenhythe_boat_station_wendlewick_east_state = { value = 1 },
        havenhythe_boat_station_linbog_state = { value = 1 },
        havenhythe_boat_station_heathervein_state = { value = 0 },
    },
}
local live = sources({ completedAchievements = {} })
assert(
    live[canoe(farm, "Linbog")] and live[canoe("Linbog", farm)] and not live[canoe(farm, "Heathervein")],
    "live per-station repair variables must control travel"
)
config = { Achievement = { { name = "Canoe Fix It? Yes You Can!", progress = -2 } } }
assert(sources({})[canoe(farm, "Heathervein")], "live completed achievement still proves the full network")
var, config = previousVar, previousConfig

local function spells(options)
    local result = {}
    for _, source in ipairs(Standard.GetSources({ options = options })) do
        result[source.transport.name] = source
    end
    return result
end
local castable = { availableSpellbookTeleports = { ["Wendlewick Teleport"] = true } }
assert(spells(castable)["Wendlewick Teleport"], "town teleport uses base spell castability")
assert(not spells(castable)["Wendlewick Teleport (Marigold Farm)"], "farm option requires Wiz Kid completion")
castable.completedQuests = { ["Wiz Kid"] = true }
local farmSpell = assert(spells(castable)["Wendlewick Teleport (Marigold Farm)"])
assert(
    farmSpell.x == 3562 and farmSpell.z == 1488 and farmSpell.transport.instruction:find("Marigold Farm", 1, true),
    "farm option must name its distinct landing"
)
assert(
    not spells({ completedQuests = castable.completedQuests })["Wendlewick Teleport (Marigold Farm)"],
    "quest completion cannot substitute for a castable spell"
)

local function walkableNear(x, z)
    for radius = 0, 3 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    local px, pz = x + dx, z + dz
                    if
                        Collision.NeighborMask(px, pz, 0) ~= 0
                        and (
                            Collision.CanStep(px - 1, pz, px, pz, 0)
                            or Collision.CanStep(px + 1, pz, px, pz, 0)
                            or Collision.CanStep(px, pz - 1, px, pz, 0)
                            or Collision.CanStep(px, pz + 1, px, pz, 0)
                        )
                    then
                        return px, pz
                    end
                end
            end
        end
    end
    error(("no retained walkable tile near %d,%d"):format(x, z))
end

local function route(fromX, fromZ, toX, toZ, options, expected)
    options.useLodestones = options.useLodestones or false
    options.useSpellbookTeleports = options.useSpellbookTeleports or false
    options.useBoatTransports = options.useBoatTransports or false
    options.useCharterShips = false
    options.useFairyRings = options.useFairyRings or false
    options.useSpiritTrees, options.useOrthenDevices, options.useMagicCarpets = false, false, false
    options.completedQuests = options.completedQuests or {}
    options.startedQuests = options.startedQuests or {}
    options.completedAchievements = options.completedAchievements or {}
    options.maxVisitedTiles = 64000
    options.neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end
    local job = assert(RoutePlanner.Start(fromX, fromZ, 0, toX, toZ, 0, options))
    assert(
        job.transport and job.transport.name == expected,
        "expected " .. expected .. ", selected " .. tostring(job.transport and job.transport.name)
    )
    for _ = 1, 256 do
        local result, err, done = RoutePlanner.Step(job, 256)
        assert(not err, expected .. ": " .. tostring(err))
        if done then
            local last = assert(result and result[#result], expected .. ": missing route")
            assert(last.x == toX and last.z == toZ, expected .. ": route must reach the requested tile")
            for i = 2, #result do
                local before, after = result[i - 1], result[i]
                if not after.transition then
                    assert(
                        Collision.CanStep(before.x, before.z, after.x, after.z, after.level),
                        expected .. ": walking must respect actual collision"
                    )
                end
            end
            return
        end
    end
    error(expected .. ": scoped route exceeded its expansion budget")
end

route(3028, 3221, 3461, 1519, { useLodestones = true, unlockedLodestones = { Wendlewick = true } }, "Wendlewick")
local townX, townZ = walkableNear(3483, 1554)
route(3028, 3221, townX, townZ, {
    useSpellbookTeleports = true,
    availableSpellbookTeleports = castable.availableSpellbookTeleports,
}, "Wendlewick Teleport")
local farmX, farmZ = walkableNear(3563, 1488)
route(3028, 3221, farmX, farmZ, {
    useSpellbookTeleports = true,
    availableSpellbookTeleports = castable.availableSpellbookTeleports,
    completedQuests = castable.completedQuests,
}, "Wendlewick Teleport (Marigold Farm)")
local harbourX, harbourZ = walkableNear(3387, 1530)
local sarimX, sarimZ = walkableNear(3028, 3221)
route(sarimX, sarimZ, harbourX, harbourZ, {
    useBoatTransports = true,
    availableBoatRoutes = { [outward] = true },
}, outward)
route(harbourX, harbourZ, sarimX, sarimZ, {
    useBoatTransports = true,
    availableBoatRoutes = { [homeward] = true },
}, homeward)
route(sarimX, sarimZ, townX, townZ, {
    useBoatTransports = true,
    completedQuests = unlocked.completedQuests,
}, outward)
for _, station in ipairs(BoatRoutes.canoeStations) do
    if station.name == "Heathervein" or station.name == "Linbog" then
        local x, z = walkableNear(station.x, station.z)
        for _, reverse in ipairs({ false, true }) do
            local name = reverse and canoe(station.name, farm) or canoe(farm, station.name)
            route(reverse and x or 3650, reverse and z or 1559, reverse and 3650 or x, reverse and 1559 or z, {
                useBoatTransports = true,
                availableBoatRoutes = { [name] = true },
            }, name)
        end
    end
end

route(sarimX, sarimZ, 3899, 1640, {
    useBoatTransports = true,
    useLodestones = true,
    unlockedLodestones = { Wendlewick = true },
    completedAchievements = { ["Canoe Fix It? Yes You Can!"] = true },
}, canoe("Wendlewick (Burnt Lobster Tavern)", "Heathervein"))
for _, code in ipairs({ "BKS", "DLP" }) do
    local destinations, landing = {}
    for _, ring in ipairs(FairyRings.destinations) do
        if ring.code == "DKR" or ring.code == code then
            destinations[#destinations + 1] = ring
            if ring.code == code then landing = ring end
        end
    end
    local x, z = walkableNear(landing.x + 1, landing.z)
    local fromX, fromZ = walkableNear(3130, 3496)
    route(fromX, fromZ, x, z, {
        useFairyRings = true,
        fairyRingAccess = true,
        fairyRingDestinations = destinations,
        completedQuests = unlocked.completedQuests,
        startedQuests = { ["Secrets of Amberfell"] = true },
    }, "DKR to " .. code)
end

print("Havenhythe coordinate, unlock, teleport, ferry and canoe routing tests passed")

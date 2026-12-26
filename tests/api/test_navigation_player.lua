package.path = "./?.lua;./?/init.lua;" .. package.path

-- Keep the planner graph, capability reads and collision squares process-local.
-- The second link makes an unreadable ladder landing the origin of a zero-length
-- intermediate walking leg; the final destination remains readable.
package.loaded["src/map_links/features"] = {
    At = function(x, z, level)
        if z < 0 or z >= 64 then return nil end
        if x >= 0 and x < 64 then
            if level == 0 then return "lower" end
            if level == 1 then return "upper" end
        elseif x >= 64 and x < 128 and level == 1 then
            return "remote"
        end
        return nil
    end,
    Canonical = function(feature) return feature end,
    ResolveEndpoint = function(x, z) return x, z end,
}
package.loaded["src/map_links/features"].ResolveNearby = function(x, z, level)
    return package.loaded["src/map_links/features"].At(x, z, level), x, z
end
package.loaded["data/generated/map_links"] = {
    { "lower", 4, 2, 0, "upper", 4, 2, 1, "Climb ladder" },
    { "upper", 4, 2, 1, "remote", 64, 2, 1, "Use lift" },
}
package.loaded["data/generated/map_transports"] = {}
package.loaded["data/curated/physical_links"] = {}
package.loaded["data/curated/links"] = { additions = {}, metadata = {}, suppressions = {} }
package.loaded["data/curated/requirements"] = {
    { id = "navigation_test_pass", namespace = "VarPlayer", variable = "NAVIGATION_TEST_PASS" },
}

local capability = false
package.loaded["src/player/availability"] = {
    new = function()
        local availability = {
            unlocks = {
                unlockedLodestones = { ["Test lodestone"] = true },
                castableSpellbookTeleports = { ["Test spell"] = true },
            },
            items = {},
        }
        function availability:RefreshForPlanning(values)
            assert(type(values) == "table" and type(values.useOrthenDevices) == "boolean")
            self.items.available = capability == nil and nil or { navigation_test_teleport = capability }
        end
        return availability
    end,
}
local playerAvailable = true
Player = {
    IsAvailable = function() return playerAvailable end,
    GetEntity = function() return { isValid = true } end,
}
var = { VarPlayer = { NAVIGATION_TEST_PASS = { value = 0 } } }

local F = require("tests/collision/collision_fixture")
local Collision = require("src/collision/grid")
local Pathfinder = require("src/routing/pathfinder")
local Registry = require("src/transports/registry")
local Navigation = require("src/api/navigation")

local base = { [2 * 64 + 1] = 1, [5 * 64 + 1] = 1 }
local lowerAndUpper = F.Square({ base, {} })
local remote = F.Square({ {}, {} })
local entries = { ["0:0"] = lowerAndUpper, ["1:0"] = remote }
local doorName = 'Door (actions = ["Open"]): Door'
local door = { 1, 1, 0, 2, 1, 0, doorName }
local corridorName = "Cross test passage"
local corridor = { 4, 1, 0, 5, 1, 0, corridorName, requirement = "navigation_test_pass" }
local function useCollisionSquares(squares)
    F.UseSquares(squares, { door }, {}, { always = {}, conditional = { corridor } })
end
useCollisionSquares(entries)

Registry.Register({
    id = "navigation_test_teleport",
    IsEnabled = function(context)
        return context.target.x == 10
            and context.target.z == 10
            and context.options.useItemTeleports == true
            and context.target.level == 1
            and context.options.availableItemTeleports
            and context.options.availableItemTeleports.navigation_test_teleport == true
    end,
    GetSources = function(context)
        -- The request captures these settings, even if they change while
        -- map links are warming before this provider is consulted.
        if context.minimumTransportDistance ~= 0 or context.options.useBoatTransports ~= false then return {} end
        return {
            {
                x = 9,
                z = 10,
                level = 1,
                cost = 0,
                transport = { kind = "Teleport", name = "Test teleport", instruction = "Use test teleport" },
            },
        }
    end,
})
Registry.Register({
    id = "navigation_test_spell",
    IsEnabled = function(context)
        return context.target.x == 10
            and context.target.z == 11
            and context.options.useSpellbookTeleports == true
            and context.options.availableSpellbookTeleports["Test spell"] == true
    end,
    GetSources = function()
        return {
            { x = 9, z = 11, level = 1, cost = 0, transport = { kind = "Spell", name = "Test spell" } },
        }
    end,
})
Registry.Register({
    id = "navigation_test_lodestone",
    IsEnabled = function(context)
        return context.target.x == 10
            and context.target.z == 12
            and context.options.useLodestones == true
            and context.options.unlockedLodestones["Test lodestone"] == true
    end,
    GetSources = function()
        return {
            { x = 9, z = 12, level = 1, cost = 0, transport = { kind = "Lodestone", name = "Test lodestone" } },
        }
    end,
})
Registry.Register({
    id = "navigation_test_boat",
    IsEnabled = function(context)
        return context.target.x == 10 and context.target.z == 13 and context.options.useBoatTransports == true
    end,
    GetSources = function()
        return {
            { x = 9, z = 13, level = 1, cost = 0, transport = { kind = "Boat", name = "Test boat" } },
        }
    end,
})

local settings = {
    values = {
        useLodestones = false,
        useSpellbookTeleports = false,
        useItemTeleports = true,
        useBoatTransports = false,
        useCharterShips = false,
        useSpiritTrees = false,
        useFairyRings = false,
        useOrthenDevices = false,
        useMagicCarpets = false,
    },
    minimumTeleportDistance = 0,
}
local service = Navigation.new(settings)
local function coord(x, z, level) return { x = x, z = z, level = level } end
local function start(from, to, options)
    options = options or { mode = "player", searchPadding = 0 }
    return assert(service.Search.Start(from, to, options))
end
local function finish(job, budget)
    for _ = 1, 256 do
        local result, err, done = job.Step(budget or 64)
        if done then return result, err end
        assert(result == nil and err == nil, "a pending player job must not publish partial results")
    end
    error("synthetic player route did not terminate")
end
local function expectedFailure(job, message)
    local result, err = finish(job)
    assert(result == nil and err == message, tostring(err))
    local repeated, repeatedError, done = job.Step(1)
    assert(repeated == nil and repeatedError == message and done and not job.Cancel())
end
local function transitionAt(result, kind)
    for _, node in ipairs(result.nodes) do
        if node.transition and node.transition.kind == kind then return node.transition, node end
    end
    return nil
end
local function assertAllPlainEdgesStatic(result)
    for index, node in ipairs(result.nodes) do
        assert(service.Collision.GetTile(node), "every published player node must have readable collision")
        if index > 1 then
            local previous = result.nodes[index - 1]
            if not node.transition then
                assert(
                    previous.level == node.level and service.Collision.CanStep(previous, node),
                    "walking nodes must be adjacent, statically walkable and on the same plane"
                )
            else
                local action = node.transition
                assert(type(action.instruction) == "string" and action.instruction ~= "")
                assert(action.destinationX ~= nil and action.destinationZ ~= nil and action.destinationLevel ~= nil)
            end
        end
    end
end

local lowerStart = coord(2, 2, 0)
local upperTarget = coord(6, 2, 1)
local noWalk, crossFloorError = service.Search.Start(lowerStart, upperTarget, { mode = "walk" })
assert(noWalk == nil and crossFloorError == "Walking searches require coordinates on the same level.")
local ladder = assert(finish(start(lowerStart, upperTarget)))
assert(ladder.mode == "player" and ladder.destination.level == 1 and ladder.resolvedDestination.level == 1)
assert(ladder.nodes[1].x == 2 and ladder.nodes[1].level == 0)
assert(ladder.nodes[#ladder.nodes].x == 6 and ladder.nodes[#ladder.nodes].level == 1)
local ladderAction, ladderArrival = transitionAt(ladder, "Climb ladder")
assert(ladderAction and ladderArrival.x == 4 and ladderArrival.z == 2 and ladderArrival.level == 1)
assert(ladderAction.instruction == "Climb ladder" and ladderAction.originX == 4 and ladderAction.originZ == 2)
assert(ladderAction.originLevel == 0 and ladderAction.destinationX == 4 and ladderAction.destinationLevel == 1)
assertAllPlainEdgesStatic(ladder)
local sameLadder, sameError, sameDone = start(lowerStart, upperTarget).Step(1)
assert(sameLadder == nil and sameError == nil and not sameDone, "player search warmup must be caller-stepped")

capability = true
local teleport = assert(finish(start(lowerStart, coord(10, 10, 1))))
local teleportAction, teleportArrival = transitionAt(teleport, "Teleport")
assert(teleportAction and teleportAction.name == "Test teleport" and teleportAction.instruction == "Use test teleport")
assert(teleportAction.transportID == "navigation_test_teleport")
assert(teleportAction.originX == 2 and teleportAction.originZ == 2 and teleportAction.originLevel == 0)
assert(teleportAction.destinationX == 9 and teleportAction.destinationZ == 10 and teleportAction.destinationLevel == 1)
assert(teleportArrival.x == 9 and teleportArrival.z == 10 and teleportArrival.level == 1)
assertAllPlainEdgesStatic(teleport)
for _, example in ipairs({
    { key = "useItemTeleports", targetZ = 10, kind = "Teleport" },
    { key = "useSpellbookTeleports", targetZ = 11, kind = "Spell" },
    { key = "useLodestones", targetZ = 12, kind = "Lodestone" },
}) do
    local original = settings.values[example.key]
    settings.values[example.key] = true
    local destination = coord(10, example.targetZ, 1)
    assert(transitionAt(assert(finish(start(lowerStart, destination))), example.kind))
    local restricted = assert(finish(start(lowerStart, destination, {
        mode = "player",
        searchPadding = 0,
        transports = { [example.key] = false },
    })))
    assert(not transitionAt(restricted, example.kind), "a disabled transport must not bypass a job override")
    assert(transitionAt(restricted, "Climb ladder"), "physical links remain available")
    settings.values[example.key] = original
end
local boatDestination = coord(10, 13, 1)
assert(transitionAt(
    assert(finish(start(lowerStart, boatDestination, {
        mode = "player",
        searchPadding = 0,
        transports = { useBoatTransports = true },
    }))),
    "Boat"
))
assert(not transitionAt(assert(finish(start(lowerStart, boatDestination))), "Boat"))

local overrides = { useItemTeleports = false, useBoatTransports = true }
local overrideOptions = { mode = "player", searchPadding = 0, transports = overrides }
local overrideJob = start(lowerStart, boatDestination, overrideOptions)
assert(
    settings.values.useItemTeleports and not settings.values.useBoatTransports,
    "overrides must not change UI settings"
)
assert(overrideOptions.transports == overrides and not overrides.useItemTeleports and overrides.useBoatTransports)
overrides.useItemTeleports, overrides.useBoatTransports = true, false
overrideOptions.transports = {}
local overrideResult = assert(finish(overrideJob, 1))
assert(transitionAt(overrideResult, "Boat"), "the accepted job must retain its independent transport choices")

-- Neither settings nor supplied options may retarget an accepted request.
local target = coord(10, 10, 1)
local options = { mode = "player", searchPadding = 0 }
local snapshotted = start(lowerStart, target, options)
settings.values.useBoatTransports = true
settings.minimumTeleportDistance = 999
options.mode, options.searchPadding = "walk", 256
target.x, target.z, target.level = 2, 2, 0
local frozen = assert(finish(snapshotted, 1))
assert(frozen.destination.x == 10 and frozen.destination.z == 10 and frozen.destination.level == 1)
assert(transitionAt(frozen, "Teleport"), "settings and options changes must not alter an accepted search")
settings.values.useBoatTransports = false
settings.minimumTeleportDistance = 0

-- The availability stub samples the provider at plan construction, never
-- treating an unknown capability as permission to teleport.
capability = nil
local unknown = assert(finish(start(lowerStart, coord(10, 10, 1))))
assert(not transitionAt(unknown, "Teleport") and transitionAt(unknown, "Climb ladder"))
assertAllPlainEdgesStatic(unknown)
capability = true
local sampled = start(lowerStart, coord(10, 10, 1))
local _, warmError, warmDone = sampled.Step(1)
assert(warmError == nil and not warmDone)
local _, planningError, planningDone = sampled.Step(1)
assert(planningError == nil and not planningDone)
capability = nil
assert(transitionAt(assert(finish(sampled, 1)), "Teleport"), "capabilities must not refresh midway through walking")
capability = false

local doorFrom, doorTo = coord(1, 1, 0), coord(2, 1, 0)
assert(service.Collision.CanStep(doorFrom, doorTo) == false)
local doorRoute = assert(finish(start(doorFrom, doorTo)))
local doorAction, doorArrival = transitionAt(doorRoute, "door")
assert(#doorRoute.nodes == 2 and doorAction and doorArrival.x == 2)
assert(doorAction.name == doorName and doorAction.instruction == doorName)
assert(doorAction.originX == 1 and doorAction.originZ == 1 and doorAction.originLevel == 0)
assert(doorAction.destinationX == 2 and doorAction.destinationZ == 1 and doorAction.destinationLevel == 0)
assertAllPlainEdgesStatic(doorRoute)

local corridorFrom, corridorTo = coord(4, 1, 0), coord(5, 1, 0)
assert(service.Collision.CanStep(corridorFrom, corridorTo) == false)
expectedFailure(
    start(corridorFrom, corridorTo),
    "No route found within the search bounds and available collision data."
)
var.VarPlayer.NAVIGATION_TEST_PASS.value = 1
local corridorRoute = assert(finish(start(corridorFrom, corridorTo)))
local corridorAction = transitionAt(corridorRoute, "collision_override")
assert(corridorAction and corridorAction.name == corridorName and corridorAction.instruction == corridorName)
assert(corridorAction.originX == 4 and corridorAction.destinationX == 5)
assertAllPlainEdgesStatic(corridorRoute)
var.VarPlayer.NAVIGATION_TEST_PASS.value = 0

-- Legacy diagonals can exploit a door on a side leg, but player searches
-- cannot cross an interaction-dependent edge diagonally without an action.
assert(Collision.CanStep(1, 1, 2, 2, 0), "fixture must expose the legacy diagonal allowance")
assert(not Collision.CanStep(1, 1, 2, 2, 0, Collision.NewContext("player", {})))
local diagonalRoute = assert(finish(start(coord(1, 1, 0), coord(2, 2, 0))))
assert(#diagonalRoute.nodes >= 3)
assert(diagonalRoute.nodes[2].x ~= 2 or diagonalRoute.nodes[2].z ~= 2)
assertAllPlainEdgesStatic(diagonalRoute)

local firstLegContext = Collision.NewContext("player", {})
local firstLeg = assert(Pathfinder.Start(2, 2, 4, 2, {
    neighborMask = function(x, z) return Collision.NeighborMask(x, z, 0, firstLegContext) end,
    searchPadding = 0,
}))
local firstLegNodes, firstLegError, firstLegDone = Pathfinder.Step(firstLeg, 64)
assert(firstLegNodes and not firstLegError and firstLegDone)
assert(ladder.visited > firstLeg.visited, "player result must accumulate visits across walking legs")
local exactCap = assert(finish(
    start(lowerStart, upperTarget, {
        mode = "player",
        searchPadding = 0,
        maxVisitedTiles = ladder.visited,
    }),
    1
))
assert(exactCap.visited == ladder.visited, "a destination processed on the final allowed expansion must win")
expectedFailure(
    start(lowerStart, upperTarget, {
        mode = "player",
        searchPadding = 0,
        maxVisitedTiles = ladder.visited - 1,
    }),
    "Navigation search limit reached."
)

ladderAction.kind, ladderAction.name, ladderAction.instruction, ladderAction.originX =
    "changed", "changed", "changed", 999
local secondLadder = assert(finish(start(lowerStart, upperTarget)))
local secondAction = assert(transitionAt(secondLadder, "Climb ladder"))
assert(
    secondAction ~= ladderAction
        and secondAction.kind == "Climb ladder"
        and secondAction.instruction == "Climb ladder"
        and secondAction.originX == 4
)
local repeated, repeatedError, repeatedDone = start(lowerStart, upperTarget).Step(1)
assert(repeated == nil and repeatedError == nil and not repeatedDone)
local terminal = start(lowerStart, upperTarget)
local terminalResult = assert(finish(terminal))
local sameResult, sameResultError, sameResultDone = terminal.Step(1)
assert(sameResult == terminalResult and sameResultError == nil and sameResultDone and not terminal.Cancel())

playerAvailable = false
expectedFailure(start(lowerStart, upperTarget), "Player capabilities are unavailable.")
playerAvailable = true

local remoteTarget = coord(64, 2, 1)
local throughLift = assert(finish(start(lowerStart, remoteTarget)))
local liftAction, liftArrival = transitionAt(throughLift, "Use lift")
assert(liftAction and liftArrival.x == 64 and liftArrival.level == 1)
local liftIndex
for index, node in ipairs(throughLift.nodes) do
    if node == liftArrival then liftIndex = index end
end
assert(
    liftIndex
        and throughLift.nodes[liftIndex - 1].x == 4
        and throughLift.nodes[liftIndex - 1].z == 2
        and throughLift.nodes[liftIndex - 1].level == 1
        and throughLift.nodes[liftIndex - 1].transition
        and throughLift.nodes[liftIndex - 1].transition.kind == "Climb ladder",
    "the second link must follow a zero-length intermediate walking leg"
)
assertAllPlainEdgesStatic(throughLift)

local malformedLanding = F.Square({ base, {} })
malformedLanding[2] = "?"
useCollisionSquares({ ["0:0"] = malformedLanding, ["1:0"] = remote })
assert(service.Collision.GetTile(remoteTarget), "the final target must remain readable")
assert(service.Collision.GetTile(coord(4, 2, 1)) == nil, "the intermediate ladder landing must be unreadable")
expectedFailure(start(lowerStart, remoteTarget), "Collision data is unavailable.")

service:Shutdown()
print("navigation player tests passed")

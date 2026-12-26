package.path = "./?.lua;./?/init.lua;" .. package.path

-- Main's fixture keeps the displayed route and UI real while replacing only
-- collision/client surfaces. Keep the planner graph local to this process.
package.loaded["src/map_links/features"] = {
    At = function(x, z, level)
        if level == 0 and x >= 64 and x < 128 and z >= 64 and z < 128 then return "fixture" end
        return nil
    end,
    Canonical = function(feature) return feature end,
    ResolveEndpoint = function(x, z) return x, z end,
}
package.loaded["src/map_links/features"].ResolveNearby = function(x, z, level)
    return package.loaded["src/map_links/features"].At(x, z, level), x, z
end
package.loaded["data/generated/map_links"] = {}
package.loaded["data/generated/map_transports"] = {}
package.loaded["data/curated/links"] = { additions = {}, metadata = {}, suppressions = {} }

local env = require("tests/integration/main_fixture").new()
local api = env.shortestPath
local search, collision = api.Search, api.Collision
local coordinate = env.coordinate
local registry = require("src/transports/registry")

-- A displayed route with an actual transport instruction is a stronger
-- isolation check than a route whose instruction starts out nil.
registry.Register({
    id = "main_navigation_fixture_jump",
    IsEnabled = function(context)
        local target = context.target
        return target.x == 108 and target.z == 100 and target.level == 0
    end,
    GetSources = function()
        return {
            {
                x = 104,
                z = 100,
                level = 0,
                cost = 0,
                transport = {
                    kind = "Teleport",
                    name = "Fixture jump",
                    instruction = "Jump to route",
                },
            },
        }
    end,
})

for _, toggle in ipairs({
    "onLodestonesChanged",
    "onSpellbookTeleportsChanged",
    "onItemTeleportsChanged",
    "onBoatTransportsChanged",
    "onCharterShipsChanged",
    "onSpiritTreesChanged",
    "onFairyRingsChanged",
    "onOrthenDevicesChanged",
    "onMagicCarpetsChanged",
}) do
    env.callbacks[toggle](false)
end

local counts = { RouteStarted = 0, RouteReady = 0, RouteFailed = 0, RouteCleared = 0, DestinationReached = 0 }
local payloads = {}
for eventName in pairs(counts) do
    assert(api.Events[eventName].Subscribe(function(payload)
        counts[eventName] = counts[eventName] + 1
        payloads[eventName] = payload
    end))
end
local started, startError = api.Start(coordinate(100, 100, 0), coordinate(108, 100, 0))
assert(started and startError == nil, "the fixture must start a displayed route")
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
    if counts.RouteReady > 0 then break end
end
assert(counts.RouteStarted == 1 and counts.RouteReady == 1 and counts.RouteFailed == 0)
assert(payloads.RouteReady.destination.x == 108 and payloads.RouteReady.resolvedDestination.x == 108)
assert(not env.calculationIndicatorActive, "the displayed route must have finished calculating")
env.eventCallbacks.routefinder_update_route()
assert(env.lodestoneInstruction == "Jump to route", "the displayed route must own a live instruction")

env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
local breadcrumbs = {}
for index, node in ipairs(env.drawn) do
    breadcrumbs[index] = { x = node.x, z = node.z, level = node.level }
end
assert(#breadcrumbs > 0 and breadcrumbs[#breadcrumbs].x == 108, "displayed breadcrumbs must reach the destination")
local displayDestination = payloads.RouteStarted.destination
local displayedRouteID = payloads.RouteStarted.routeID
local instruction, sprite, object = env.lodestoneInstruction, env.instructionSpriteID, env.instructionObjectID
local indicator = env.calculationIndicatorActive
local function assertDisplayUnchanged()
    assert(counts.RouteStarted == 1 and counts.RouteReady == 1 and counts.RouteFailed == 0)
    assert(counts.RouteCleared == 0 and counts.DestinationReached == 0)
    assert(payloads.RouteStarted.routeID == displayedRouteID)
    assert(payloads.RouteStarted.destination == displayDestination)
    assert(payloads.RouteReady.destination.x == 108 and payloads.RouteReady.resolvedDestination.x == 108)
    assert(env.lodestoneInstruction == instruction and env.instructionSpriteID == sprite)
    assert(env.instructionObjectID == object and env.calculationIndicatorActive == indicator)
    env.drawn = {}
    env.eventCallbacks.routefinder_draw_breadcrumbs()
    assert(#env.drawn == #breadcrumbs, "independent jobs must not replace the displayed breadcrumbs")
    for index, expected in ipairs(breadcrumbs) do
        local actual = env.drawn[index]
        assert(actual.x == expected.x and actual.z == expected.z and actual.level == expected.level)
    end
end

local walk = assert(search.Start(coordinate(101, 101, 0), coordinate(106, 101, 0), {
    mode = "walk",
    searchPadding = 0,
}))
local player = assert(search.Start(coordinate(101, 102, 0), coordinate(106, 102, 0), {
    mode = "player",
    searchPadding = 0,
}))
local area = assert(search.Reachable(coordinate(101, 103, 0), { maxSteps = 2 }))
for _, handle in ipairs({ walk, player, area }) do
    local value, err, done = handle.Step(1)
    assert(value == nil and err == nil and done == false, "interleaved jobs should advance independently")
end
assertDisplayUnchanged()
assert(area.Cancel(), "cancelling an area job must not affect other searches")
local cancelledArea, areaError, areaDone = area.Step(64)
assert(cancelledArea == nil and areaError == "Search cancelled." and areaDone)
local finishedArea = assert(search.Reachable(coordinate(101, 103, 0), { maxSteps = 2 }))
local function finish(handle, budget)
    for _ = 1, 128 do
        local result, err, done = handle.Step(budget)
        if done then return result, err end
        assert(result == nil and err == nil)
    end
    error("synthetic navigation work did not finish")
end
local walkResult, walkError = finish(walk, 32)
local playerResult, playerError = finish(player, 32)
local areaResult, finishedAreaError = finish(finishedArea, 32)
assert(walkResult and walkError == nil and walkResult.mode == "walk")
assert(playerResult and playerError == nil and playerResult.mode == "player")
assert(areaResult and finishedAreaError == nil and areaResult.tiles[1].distance == 0)
assert(walkResult.nodes[#walkResult.nodes].x == 106 and playerResult.nodes[#playerResult.nodes].x == 106)
assertDisplayUnchanged()

-- The consumer animates and repaths from its current tile; it never lets a
-- superseded result redirect the shape toward an obsolete player sample.
local shape = coordinate(100, 100, 0)
local sampledTarget = coordinate(104, 100, 0)
local obsolete = assert(search.Start(shape, sampledTarget, { mode = "walk", searchPadding = 0 }))
local premature, prematureError, prematureDone = obsolete.Step(1)
assert(premature == nil and prematureError == nil and not prematureDone)
assert(collision.CanStep(shape, coordinate(101, 100, 0)))
shape = coordinate(101, 100, 0)
sampledTarget = coordinate(104, 103, 0)
assert(obsolete.Cancel())
local oldResult, oldError, oldDone = obsolete.Step(64)
assert(oldResult == nil and oldError == "Search cancelled." and oldDone)
local current = assert(search.Start(shape, sampledTarget, { mode = "walk", searchPadding = 0 }))
local currentResult, currentError = finish(current, 1)
assert(currentResult and currentError == nil and currentResult.mode == "walk")
assert(currentResult.nodes[1].x == shape.x and currentResult.nodes[1].z == shape.z)
assert(currentResult.destination.x == sampledTarget.x and currentResult.destination.z == sampledTarget.z)
for index = 2, #currentResult.nodes do
    local before, after = currentResult.nodes[index - 1], currentResult.nodes[index]
    assert(math.max(math.abs(after.x - before.x), math.abs(after.z - before.z)) == 1)
    assert(collision.CanStep(before, after), "each animated step must clear static collision")
    shape = after
end
assert(shape.x == 104 and shape.z == 103 and shape.level == 0)
assertDisplayUnchanged()

local surviving = assert(search.Start(coordinate(101, 105, 0), coordinate(110, 105, 0), {
    searchPadding = 0,
}))
local pending, pendingError, done = surviving.Step(1)
assert(pending == nil and pendingError == nil and not done)
api.ClearPath()
assert(counts.RouteCleared == 1 and payloads.RouteCleared.reason == "cleared")
assert(payloads.RouteCleared.destination.x == 108 and payloads.RouteCleared.routeID == displayedRouteID)
assert(env.lodestoneInstruction == nil and not env.calculationIndicatorActive)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "clearing the displayed route must clear its breadcrumbs")
local independentResult, independentError = finish(surviving, 1)
assert(independentResult and independentError == nil and independentResult.nodes[#independentResult.nodes].x == 110)
assert(counts.RouteStarted == 1 and counts.RouteReady == 1 and counts.RouteCleared == 1)

local activeWalk = assert(search.Start(coordinate(101, 106, 0), coordinate(110, 106, 0), {
    searchPadding = 0,
}))
local activePlayer = assert(search.Start(coordinate(101, 107, 0), coordinate(106, 107, 0), {
    mode = "player",
    searchPadding = 0,
}))
local activeArea = assert(search.Reachable(coordinate(101, 108, 0), { maxSteps = 3 }))
assert(activeWalk.Step(1) == nil and activePlayer.Step(1) == nil and activeArea.Step(1) == nil)
PluginShutdown()
for _, handle in ipairs({ activeWalk, activePlayer, activeArea }) do
    local result, err, finished = handle.Step(64)
    assert(result == nil and err == "Navigation API is shut down." and finished)
    assert(handle.Cancel() == false)
    local again, sameError, sameDone = handle.Step(1)
    assert(again == nil and sameError == err and sameDone)
end
local prior, priorError, priorDone = walk.Step(1)
assert(prior == walkResult and priorError == nil and priorDone, "shutdown must preserve completed outcomes")
local priorArea, priorAreaError, priorAreaDone = finishedArea.Step(1)
assert(priorArea == areaResult and priorAreaError == nil and priorAreaDone)
local wasCancelled, cancellationError, cancellationDone = obsolete.Step(1)
assert(wasCancelled == nil and cancellationError == "Search cancelled." and cancellationDone)
for _, attempt in ipairs({
    function() return search.Start(coordinate(100, 100, 0), coordinate(101, 100, 0)) end,
    function() return search.Reachable(coordinate(100, 100, 0)) end,
    function() return collision.GetTile(coordinate(100, 100, 0)) end,
    function() return collision.GetNeighborMask(coordinate(100, 100, 0)) end,
    function() return collision.CanStep(coordinate(100, 100, 0), coordinate(101, 100, 0)) end,
    function() return collision.CanWalkStraight(coordinate(100, 100, 0), coordinate(101, 100, 0)) end,
}) do
    local result, err = attempt()
    assert(result == nil and err == "Navigation API is shut down.")
end
print("main navigation tests passed")

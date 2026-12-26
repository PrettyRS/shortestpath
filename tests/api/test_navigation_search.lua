package.path = "./?.lua;./?/init.lua;" .. package.path

local F = require("tests/collision/collision_fixture")
local Navigation = require("src/api/navigation")

local service = Navigation.new({})
local Search = service.Search
local start = { x = 2, z = 5, level = 0 }
local destination = { x = 6, z = 5, level = 0 }
local corridor = { mode = "walk", searchPadding = 0 }

local function finish(handle, budget)
    for _ = 1, 50 do
        local result, err, done = handle.Step(budget)
        if done then return result, err end
        assert(result == nil and err == nil, "unfinished searches must remain pending")
    end
    error("a five-tile corridor should finish within fifty steps")
end

local function assertCorridor(result, lastX)
    assert(result and result.mode == "walk")
    assert(result.visited == lastX - 1, "zero-padding corridor visits exactly its endpoint interval")
    assert(#result.nodes == lastX - 1, "walking output includes both endpoints")
    for index, node in ipairs(result.nodes) do
        assert(node.x == index + 1 and node.z == 5 and node.level == 0)
        assert(node.transition == nil, "static walking never requires an interaction")
    end
    assert(result.destination.x == lastX and result.destination.z == 5 and result.destination.level == 0)
    assert(result.resolvedDestination.x == lastX and result.resolvedDestination.z == 5)
    assert(result.resolvedDestination.level == 0)
end

F.UseSquare(F.Square())

for _, options in ipairs({
    false,
    "walk",
    { mode = "fly" },
    { unsupported = true },
    { maxVisitedTiles = 0 },
    { maxVisitedTiles = 65537 },
    { maxVisitedTiles = 2.5 },
    { maxVisitedTiles = 0 / 0 },
    { searchPadding = -1 },
    { searchPadding = 257 },
    { searchPadding = 0.5 },
    { transports = {} },
    { mode = "walk", transports = { useLodestones = false } },
    { mode = "player", transports = true },
    { mode = "player", transports = { unknown = true } },
    { mode = "player", transports = { useLodestones = 0 } },
    { mode = "player", transports = { useItemTeleports = "false" } },
    { mode = "player", transports = { useBoatTransports = {} } },
}) do
    local job, err = Search.Start(start, destination, options)
    assert(job == nil and err == "Invalid navigation options.")
end

local invalidBudget = assert(Search.Start(start, destination, corridor))
for _, budget in ipairs({ 0, -1, 4097, 1.5, "1", {}, 0 / 0, math.huge }) do
    local result, err, done = invalidBudget.Step(budget)
    assert(result == nil and err == "Invalid expansion budget." and done == false)
end
local budgetResult, budgetError = finish(invalidBudget, 1)
assert(budgetError == nil)
assertCorridor(budgetResult, 6)
assert(invalidBudget.Step(1) == budgetResult, "terminal success must return the same result object")
assert(invalidBudget.Cancel() == false)

local small = assert(Search.Start(start, { x = 5, z = 5, level = 0 }, corridor))
local cancelled = assert(Search.Start(start, destination, corridor))
local pending, pendingError, done = cancelled.Step(1)
assert(pending == nil and pendingError == nil and done == false)
pending, pendingError, done = small.Step(1)
assert(pending == nil and pendingError == nil and done == false)
assert(cancelled.Cancel() == true)
assert(cancelled.Cancel() == false)
local cancelledResult, cancelledError, cancelledDone = cancelled.Step(64)
assert(cancelledResult == nil and cancelledError == "Search cancelled." and cancelledDone == true)
cancelledResult, cancelledError, cancelledDone = cancelled.Step(1)
assert(cancelledResult == nil and cancelledError == "Search cancelled." and cancelledDone == true)
local smallResult, smallError = finish(small, 1)
assert(smallError == nil)
assertCorridor(smallResult, 5)

local fastResult, fastError = finish(assert(Search.Start(start, destination, corridor)), 64)
local slowResult, slowError = finish(assert(Search.Start(start, destination, corridor)), 1)
assert(fastError == nil and slowError == nil)
assertCorridor(fastResult, 6)
assertCorridor(slowResult, 6)
for index, node in ipairs(fastResult.nodes) do
    local slowNode = slowResult.nodes[index]
    assert(node.x == slowNode.x and node.z == slowNode.z and node.level == slowNode.level)
end
assert(fastResult.visited == slowResult.visited)

local suppliedStart = { x = 2, z = 5, level = 0 }
local suppliedDestination = { x = 6, z = 5, level = 0 }
local suppliedOptions = { mode = "walk", searchPadding = 0, maxVisitedTiles = 5 }
local snapshot = assert(Search.Start(suppliedStart, suppliedDestination, suppliedOptions))
suppliedStart.x, suppliedStart.z, suppliedStart.level = 40, 40, 1
suppliedDestination.x, suppliedDestination.z, suppliedDestination.level = 41, 41, 1
suppliedOptions.mode, suppliedOptions.searchPadding, suppliedOptions.maxVisitedTiles = "player", 256, 1
local snapshotResult, snapshotError = finish(snapshot, 1)
assert(snapshotError == nil)
assertCorridor(snapshotResult, 6)

local exactResult, exactError = finish(
    assert(Search.Start(start, destination, {
        searchPadding = 0,
        maxVisitedTiles = 5,
    })),
    64
)
assert(exactError == nil)
assertCorridor(exactResult, 6)
local limited = assert(Search.Start(start, destination, { searchPadding = 0, maxVisitedTiles = 4 }))
local limitedResult, limitError = finish(limited, 64)
assert(limitedResult == nil and limitError == "Navigation search limit reached.")
local limitAgain, repeatedLimitError, limitDone = limited.Step(1)
assert(limitAgain == nil and repeatedLimitError == limitError and limitDone == true)
assert(limited.Cancel() == false)

F.UseSquare(F.Square({ F.Tile(4, 5, 1) }))
local blocked = assert(Search.Start(start, destination, corridor))
local noRoute, noRouteError = finish(blocked, 1)
assert(noRoute == nil and noRouteError == "No route found within the search bounds and available collision data.")
local again, repeatedError, failureDone = blocked.Step(64)
assert(again == nil and repeatedError == noRouteError and failureDone == true)
assert(blocked.Cancel() == false)
local around, aroundError = finish(assert(Search.Start(start, destination, { searchPadding = 1 })), 64)
assert(aroundError == nil and around.nodes[#around.nodes].x == 6 and around.nodes[#around.nodes].z == 5)
for _, node in ipairs(around.nodes) do
    assert(not (node.x == 4 and node.z == 5), "a wider search must route around blocked terrain")
end

F.UseSquare(F.Square({ F.Tile(6, 5, 1) }))
local blockedTarget = assert(Search.Start(start, destination, corridor))
local targetResult, targetError = finish(blockedTarget, 64)
assert(targetResult == nil and targetError == "No route found within the search bounds and available collision data.")

F.UseSquare(F.Square({ F.Tile(2, 5, 1) }))
local escaped, escapeError = finish(assert(Search.Start(start, destination, corridor)), 64)
assert(escapeError == nil)
assertCorridor(escaped, 6)
local isolated, isolatedError = finish(assert(Search.Start(start, start, corridor)), 1)
assert(isolatedError == nil and isolated.visited == 1 and #isolated.nodes == 1)
assert(isolated.nodes[1].x == 2 and isolated.nodes[1].z == 5)

local unreadable = F.Square()
unreadable[1] = "?"
F.UseSquare(unreadable)
local missingResult, missingError = Search.Start(start, start, corridor)
assert(missingResult == nil and missingError == "Collision data is unavailable.")

F.UseSquares({ ["0:203"] = F.Square() })
local highZStart = { x = 5, z = 13000, level = 0 }
local highZEnd = { x = 8, z = 13000, level = 0 }
local highResult, highError = finish(assert(Search.Start(highZStart, highZEnd, corridor)), 1)
assert(highError == nil and highResult.visited == 4 and #highResult.nodes == 4)
for index, node in ipairs(highResult.nodes) do
    assert(node.x == index + 4 and node.z == 13000 and node.level == 0)
end
assert(highResult.destination.z == 13000 and highResult.resolvedDestination.z == 13000)

F.UseSquares({ ["127:255"] = F.Square() })
local maxWorldStart = { x = 8191, z = 16381, level = 0 }
local maxWorldEnd = { x = 8191, z = 16383, level = 0 }
local maxWorldResult, maxWorldError = finish(assert(Search.Start(maxWorldStart, maxWorldEnd, corridor)), 1)
assert(maxWorldError == nil and #maxWorldResult.nodes == 3 and maxWorldResult.visited == 3)
assert(maxWorldResult.nodes[3].x == 8191 and maxWorldResult.nodes[3].z == 16383)

local crossFloor, crossFloorError = Search.Start(start, { x = 6, z = 5, level = 1 })
assert(crossFloor == nil and crossFloorError == "Collision data is unavailable.")
F.UseSquare(F.Square())
crossFloor, crossFloorError = Search.Start(start, { x = 6, z = 5, level = 1 })
assert(crossFloor == nil and crossFloorError == "Walking searches require coordinates on the same level.")

service:Shutdown()
print("navigation search tests passed")

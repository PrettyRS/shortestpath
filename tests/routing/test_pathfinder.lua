package.path = "./?.lua;./?/init.lua;" .. package.path

local Pathfinder = require("src/routing/pathfinder")

local route = assert(Pathfinder.Find(10, 10, 15, 12))
assert(#route == 6, "an unobstructed route must use Chebyshev distance")
assert(route[1].x == 10 and route[1].z == 10)
assert(route[#route].x == 15 and route[#route].z == 12)
for index = 2, #route do
    assert(math.abs(route[index].x - route[index - 1].x) <= 1)
    assert(math.abs(route[index].z - route[index - 1].z) <= 1)
end

local collisionRoute = assert(Pathfinder.Find(0, 0, 4, 0, {
    searchPadding = 4,
    canStep = function(_, _, toX, toZ)
        return not (toX == 2 and toZ == 0)
    end,
}))
assert(#collisionRoute == 5, "FIFO walking should retain the minimum four-step route around one blocked tile")
for _, tile in ipairs(collisionRoute) do
    assert(not (tile.x == 2 and tile.z == 0))
end
local expectedCollisionRoute = {
    { 0, 0 },
    { 1, 0 },
    { 2, 1 },
    { 3, 1 },
    { 4, 0 },
}
for index, expected in ipairs(expectedCollisionRoute) do
    assert(
        collisionRoute[index].x == expected[1] and collisionRoute[index].z == expected[2],
        "equally short routes must follow RuneLite's ordinal expansion order"
    )
end

local straightRoute = assert(Pathfinder.Find(0, 0, 13, 7, {
    neighborMask = function() return 0xFF end,
}))
local straightTurns = 0
local previousDirection
for index = 2, #straightRoute do
    local direction = string.format(
        "%d:%d",
        straightRoute[index].x - straightRoute[index - 1].x,
        straightRoute[index].z - straightRoute[index - 1].z
    )
    if previousDirection and direction ~= previousDirection then
        straightTurns = straightTurns + 1
    end
    previousDirection = direction
end
assert(#straightRoute - 1 == 13, "straightness must remain secondary to the minimum tile count")
assert(straightTurns == 1, "an open route should group cardinal and diagonal movement into straight runs")

local function barrierOpen(x, z)
    if x < 0 or x > 20 or z < 0 or z > 20 then return false end
    if x == 6 and z ~= 2 then return false end
    if x == 13 and z ~= 18 then return false end
    return true
end
local function barrierCanStep(fromX, fromZ, toX, toZ)
    if not barrierOpen(toX, toZ) then return false end
    local dx, dz = toX - fromX, toZ - fromZ
    return dx == 0 or dz == 0 or (barrierOpen(fromX + dx, fromZ) and barrierOpen(fromX, fromZ + dz))
end
local barrierRoute = assert(Pathfinder.Find(0, 10, 20, 10, {
    searchPadding = 20,
    canStep = barrierCanStep,
}))
local queue = { { x = 0, z = 10, distance = 0 } }
local queueHead = 1
local barrierVisited = { [10] = true }
local oracleDistance
while queueHead <= #queue and oracleDistance == nil do
    local current = queue[queueHead]
    queueHead = queueHead + 1
    if current.x == 20 and current.z == 10 then
        oracleDistance = current.distance
    else
        for dx = -1, 1 do
            for dz = -1, 1 do
                if (dx ~= 0 or dz ~= 0) and barrierCanStep(current.x, current.z, current.x + dx, current.z + dz) then
                    local nextX, nextZ = current.x + dx, current.z + dz
                    local nextKey = nextX * 32 + nextZ
                    if not barrierVisited[nextKey] then
                        barrierVisited[nextKey] = true
                        queue[#queue + 1] = {
                            x = nextX,
                            z = nextZ,
                            distance = current.distance + 1,
                        }
                    end
                end
            end
        end
    end
end
assert(#barrierRoute - 1 == oracleDistance, "FIFO expansion must preserve the BFS-proven shortest route")

local noRoute, routeError = Pathfinder.Find(0, 0, 2, 0, {
    searchPadding = 0,
    canStep = function()
        return false
    end,
})
assert(noRoute == nil and routeError ~= nil)

local nearestJob = assert(Pathfinder.Start(0, 0, 5, 0, {
    searchPadding = 5,
    nearestTargetRadius = 8,
    canStep = function(fromX, fromZ, toX, toZ)
        return fromZ == 0 and toZ == 0 and fromX >= 0 and fromX <= 3 and toX >= 0 and toX <= 3
    end,
}))
local nearestRoute
local nearestDone = false
while not nearestDone do
    local _
    nearestRoute, _, nearestDone = Pathfinder.Step(nearestJob, 4)
end
assert(
    nearestRoute and nearestRoute[#nearestRoute].x == 3 and nearestRoute[#nearestRoute].z == 0,
    "fallback selection must use the closest tile proven reachable by BFS"
)
assert(
    nearestJob.adjustedTarget and nearestJob.resolvedTargetX == 3 and nearestJob.resolvedTargetZ == 0,
    "the pathfinder should expose its proven reachable destination"
)

local tiedFallback = assert(Pathfinder.Find(0, 0, 2, 2, {
    searchPadding = 2,
    nearestTargetRadius = 8,
    canStep = function(_, _, toX, toZ)
        return (toX == 0 and toZ == 0) or (toX == 1 and toZ == 0) or (toX == 0 and toZ == 1)
    end,
}))
assert(
    tiedFallback[#tiedFallback].x == 0 and tiedFallback[#tiedFallback].z == 1,
    "closest reachable ties must follow RuneLite's distance, cost, x, then z order"
)

local incrementalJob = assert(Pathfinder.Start(0, 0, 12, 0, {
    canStep = function() return true end,
}))
local incrementalRoute
local incrementalDone = false
local steps = 0
while not incrementalDone do
    local _
    incrementalRoute, _, incrementalDone = Pathfinder.Step(incrementalJob, 2)
    steps = steps + 1
end
assert(#incrementalRoute == 13)
assert(steps > 1, "a small expansion budget should split work across ticks")

local tooFar, tooFarError = Pathfinder.Find(0, 0, 5, 0, {
    maxRouteTiles = 4,
    canStep = function() return true end,
})
assert(tooFar == nil and tooFarError:find("more than 4 tiles"))

local longRoute = assert(Pathfinder.Find(0, 0, 1100, 0, {
    neighborMask = function() return 0xFF end,
}))
assert(#longRoute == 1101, "full routes must not have an implicit 1,024-tile cap")

-- When a wall forces the path to exit east before turning north toward the target,
-- equal-Chebyshev paths must stay straight instead of bending diagonally toward the wall.
local function courtyardOpen(x, z)
    if x < 0 or x > 16 or z < 0 or z > 12 then return false end
    if z == 5 and x <= 12 then return false end
    if x == 12 and z > 0 and z <= 5 then return false end
    return true
end
local courtyardRoute = assert(Pathfinder.Find(0, 0, 10, 10, {
    searchPadding = 16,
    canStep = function(fromX, fromZ, toX, toZ)
        if not courtyardOpen(toX, toZ) then return false end
        local dx, dz = toX - fromX, toZ - fromZ
        return dx == 0 or dz == 0 or (courtyardOpen(fromX + dx, fromZ) and courtyardOpen(fromX, fromZ + dz))
    end,
}))
for _, tile in ipairs(courtyardRoute) do
    if tile.x <= 12 and tile.z <= 5 then
        assert(tile.z == 0, "equal-length Chebyshev paths should follow the straight corridor instead of bending")
    end
end

print("pathfinder tests passed")

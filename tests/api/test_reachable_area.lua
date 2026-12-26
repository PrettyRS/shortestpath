package.path = "./?.lua;./?/init.lua;" .. package.path

local F = require("tests/collision/collision_fixture")
local Navigation = require("src/api/navigation")
local square = F.Square
local tile = F.Tile
local useSquare = F.UseSquare
local useSquares = F.UseSquares
local origin = { x = 30, z = 30, level = 0 }

local function blockedExcept(open, corners)
    local flags = {}
    for index = 0, 4095 do
        flags[index] = 1
    end
    for _, point in ipairs(open) do
        flags[point[1] * 64 + point[2]] = point[3] or 0
    end
    return square({ flags }, corners and { corners })
end

local function completed(handle, budget)
    for _ = 1, 16 do
        local result, err, done = handle.Step(budget)
        if done then
            assert(err == nil, err)
            return result
        end
        assert(result == nil and err == nil)
    end
    error("small reachable-area job did not finish")
end

local function assertTiles(result, expected, level)
    assert(type(result.truncated) == "boolean")
    assert(#result.tiles == #expected, "unexpected number of reachable tiles")
    for index, point in ipairs(expected) do
        local actual = result.tiles[index]
        assert(
            actual.x == point[1] and actual.z == point[2] and actual.level == level and actual.distance == point[3],
            "unexpected tile or distance at " .. index
        )
    end
end

local function assertSameTiles(left, right)
    assert(left.truncated == right.truncated and #left.tiles == #right.tiles)
    for index, actual in ipairs(left.tiles) do
        local other = right.tiles[index]
        assert(
            actual.x == other.x
                and actual.z == other.z
                and actual.level == other.level
                and actual.distance == other.distance
        )
    end
end

local service = Navigation.new({})
local area = service.Search.Reachable

-- A readable seed is always included, even when its outgoing mask is zero.
useSquare(blockedExcept({}))
local isolated = completed(assert(area(origin, { maxSteps = 3 })), 1)
assertTiles(isolated, { { 30, 30, 0 } }, 0)
assert(not isolated.truncated)

useSquare(square())
local zeroSteps = completed(assert(area(origin, { maxSteps = 0, maxTiles = 1 })), 1)
assertTiles(zeroSteps, { { 30, 30, 0 } }, 0)
assert(not zeroSteps.truncated, "hitting maxTiles without another admissible tile is not truncation")

-- All other tiles are blocked, making this three-tile corridor exact and deterministic.
local corridor = blockedExcept({ { 30, 30 }, { 31, 30 }, { 32, 30 } })
useSquare(corridor)
local corridorTiles = { { 30, 30, 0 }, { 31, 30, 1 }, { 32, 30, 2 } }
local slow = assert(area(origin, { maxSteps = 2, maxTiles = 3 }))
local fast = assert(area(origin, { maxSteps = 2, maxTiles = 3 }))
local pending, pendingError, done = slow.Step(1)
assert(pending == nil and pendingError == nil and not done)
local fastResult = completed(fast, 64)
pending, pendingError, done = slow.Step(1)
assert(pending == nil and pendingError == nil and not done)
local slowResult = completed(slow, 1)
assertTiles(slowResult, corridorTiles, 0)
assert(not slowResult.truncated, "exactly maxTiles discovered is not truncation")
assertSameTiles(slowResult, fastResult)
assert(slow.Step(1) == slowResult and not slow.Cancel(), "completed handles remain terminal")

local capped = completed(assert(area(origin, { maxSteps = 2, maxTiles = 2 })), 1)
assertTiles(capped, { corridorTiles[1], corridorTiles[2] }, 0)
assert(capped.truncated, "an additional admissible tile must report truncation")
local oneStep = completed(assert(area(origin, { maxSteps = 1, maxTiles = 2 })), 64)
assertTiles(oneStep, { corridorTiles[1], corridorTiles[2] }, 0)
assert(not oneStep.truncated, "no expansions beyond maxSteps")

local cancelled = assert(area(origin, { maxSteps = 2 }))
assert(select(3, cancelled.Step(1)) == false)
assert(cancelled.Cancel() and not cancelled.Cancel())
local cancelledResult, cancelledError, cancelledDone = cancelled.Step(64)
assert(cancelledResult == nil and cancelledError == "Search cancelled." and cancelledDone)
assertSameTiles(completed(assert(area(origin, { maxSteps = 2 })), 1), slowResult)

-- A source wall and the target's reciprocal wall split adjacent open regions.
useSquare(blockedExcept({ { 30, 30 }, { 31, 30, 8 }, { 32, 30 } }))
local left = completed(assert(area(origin, { maxSteps = 3 })), 64)
assertTiles(left, { { 30, 30, 0 }, { 31, 30, 1 } }, 0)
assert(not left.truncated)
local right = completed(assert(area({ x = 32, z = 30, level = 0 }, { maxSteps = 3 })), 64)
assertTiles(right, { { 32, 30, 0 } }, 0)

-- The NE corner prevents the direct diagonal, but the two cardinal routes remain.
local cornerTiles = { { 30, 30 }, { 31, 30 }, { 30, 31 }, { 31, 31 } }
useSquare(blockedExcept(cornerTiles))
local direct = completed(assert(area(origin, { maxSteps = 1 })), 64)
assertTiles(direct, { { 30, 30, 0 }, { 31, 30, 1 }, { 30, 31, 1 }, { 31, 31, 1 } }, 0)
useSquare(blockedExcept(cornerTiles, tile(30, 30, 2)))
local corner = completed(assert(area(origin, { maxSteps = 2 })), 64)
assertTiles(corner, { { 30, 30, 0 }, { 31, 30, 1 }, { 30, 31, 1 }, { 31, 31, 2 } }, 0)
assert(not corner.truncated)

-- Source occupancy permits escape; entry to its nomove tile remains prohibited.
useSquare(blockedExcept({ { 30, 30, 32 }, { 31, 30 } }))
local escaped = completed(assert(area(origin, { maxSteps = 2 })), 64)
assertTiles(escaped, { { 30, 30, 0 }, { 31, 30, 1 } }, 0)
local reverse = completed(assert(area({ x = 31, z = 30, level = 0 }, { maxSteps = 2 })), 64)
assertTiles(reverse, { { 31, 30, 0 } }, 0)

-- Missing adjacent squares close their edges rather than failing the whole job.
useSquares({ ["0:0"] = square() })
local boundary = completed(assert(area({ x = 63, z = 30, level = 0 }, { maxSteps = 1 })), 64)
assertTiles(boundary, {
    { 63, 30, 0 },
    { 62, 30, 1 },
    { 63, 29, 1 },
    { 63, 31, 1 },
    { 62, 29, 1 },
    { 62, 31, 1 },
}, 0)
assert(not boundary.truncated)
local unavailable, unavailableError = area({ x = 64, z = 30, level = 0 })
assert(unavailable == nil and unavailableError == "Collision data is unavailable.")

-- The graph includes both extreme world tiles and never wraps outside its domain.
useSquares({ ["0:0"] = square(), ["127:255"] = square() })
local low = completed(assert(area({ x = 0, z = 0, level = 0 }, { maxSteps = 1 })), 64)
assertTiles(low, { { 0, 0, 0 }, { 1, 0, 1 }, { 0, 1, 1 }, { 1, 1, 1 } }, 0)
local high = completed(assert(area({ x = 8191, z = 16383, level = 3 }, { maxSteps = 1 })), 64)
assertTiles(high, {
    { 8191, 16383, 0 },
    { 8190, 16383, 1 },
    { 8191, 16382, 1 },
    { 8190, 16382, 1 },
}, 3)
assert(not high.truncated)

for _, bad in ipairs({
    "bad",
    0,
    false,
    { unknown = true },
    { maxSteps = -1 },
    { maxSteps = 129 },
    { maxSteps = 1.5 },
    { maxSteps = "1" },
    { maxTiles = 0 },
    { maxTiles = 65537 },
    { maxTiles = 0 / 0 },
}) do
    local rejected, reason = area(origin, bad)
    assert(rejected == nil and reason == "Invalid navigation options.")
end
for _, bad in ipairs({
    { x = -1, z = 0, level = 0 },
    { x = 8192, z = 0, level = 0 },
    { x = 0, z = 16384, level = 0 },
    { x = 0, z = 0, level = 4 },
    { x = 0.5, z = 0, level = 0 },
    { x = "0", z = 0, level = 0 },
}) do
    local rejected, reason = area(bad)
    assert(rejected == nil and reason == "Invalid coordinate.")
end
local rejected, reason = area(nil)
assert(rejected == nil and reason == "Invalid coordinate.")

useSquare(corridor)
local options = { maxSteps = 2, maxTiles = 3 }
local seed = { x = 30, z = 30, level = 0 }
local budgeted = assert(area(seed, options))
seed.x, options.maxSteps, options.maxTiles = 32, 0, 1
for _, bad in ipairs({ 0, -1, 4097, 1.5, "1", 0 / 0 }) do
    local result, err, terminal = budgeted.Step(bad)
    assert(result == nil and err == "Invalid expansion budget." and not terminal)
end
local budgetedResult = completed(budgeted, 1)
assertTiles(budgetedResult, corridorTiles, 0)
assert(not budgetedResult.truncated)

local active = assert(area(origin, { maxSteps = 2 }))
assert(select(3, active.Step(1)) == false)
service:Shutdown()
local inactiveResult, inactiveError, inactiveDone = active.Step(64)
assert(inactiveResult == nil and inactiveError == "Navigation API is shut down." and inactiveDone)
assert(select(2, active.Step(1)) == inactiveError and not active.Cancel())
assert(budgeted.Step(1) == budgetedResult, "shutdown does not invalidate completed results")
local denied, denial = area(origin)
assert(denied == nil and denial == "Navigation API is shut down.")

print("reachable area tests passed")

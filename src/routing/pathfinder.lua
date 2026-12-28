local Pathfinder = {}

Pathfinder.DEFAULT_MAX_VISITED_TILES = 3000000

local KEY_STRIDE = 16384

local DIRECTION_X = { -1, 1, 0, 0, -1, 1, -1, 1 }
local DIRECTION_Z = { 0, 0, -1, 1, -1, -1, 1, 1 }

local function chebyshevDistance(x1, z1, x2, z2)
    return math.max(math.abs(x2 - x1), math.abs(z2 - z1))
end

local function euclideanSquaredDistance(x1, z1, x2, z2)
    local dx = x2 - x1
    local dz = z2 - z1
    return dx * dx + dz * dz
end

local function directRoute(startX, startZ, targetX, targetZ, maxRouteTiles)
    local steps = chebyshevDistance(startX, startZ, targetX, targetZ)
    if maxRouteTiles and steps > maxRouteTiles then
        return nil, string.format("Destination is more than %d tiles away.", maxRouteTiles)
    end

    if steps == 0 then return { { x = startX, z = startZ } } end

    local route = {}
    local deltaX = targetX - startX
    local deltaZ = targetZ - startZ
    for step = 0, steps do
        route[#route + 1] = {
            x = math.floor(startX + deltaX * step / steps + 0.5),
            z = math.floor(startZ + deltaZ * step / steps + 0.5),
        }
    end
    return route
end

local function key(x, z)
    return x * KEY_STRIDE + z
end

local function keyX(packedKey)
    return packedKey // KEY_STRIDE
end

local function keyZ(packedKey)
    return packedKey % KEY_STRIDE
end

local function reconstructRoute(cameFrom, targetKey)
    local route = {}
    local currentKey = targetKey
    while currentKey do
        route[#route + 1] = { x = keyX(currentKey), z = keyZ(currentKey) }
        currentKey = cameFrom[currentKey]
    end

    local first, last = 1, #route
    while first < last do
        route[first], route[last] = route[last], route[first]
        first = first + 1
        last = last - 1
    end
    return route
end

local function pushBucket(job, score, tileKey)
    local bucket = job.buckets[score]
    if not bucket then
        bucket = { head = 1, tail = 1, [1] = tileKey }
        job.buckets[score] = bucket
    else
        local tail = bucket.tail + 1
        bucket.tail = tail
        bucket[tail] = tileKey
    end
    if score < job.minBucket then job.minBucket = score end
    if score > job.maxBucket then job.maxBucket = score end
    job.openCount = job.openCount + 1
end

local function popBucket(job)
    if job.openCount == 0 then return nil, nil end
    local minBucket = job.minBucket
    local maxBucket = job.maxBucket
    local buckets = job.buckets
    while minBucket <= maxBucket do
        local bucket = buckets[minBucket]
        if bucket then
            local head = bucket.head
            local tileKey = bucket[head]
            bucket[head] = nil
            head = head + 1
            if head > bucket.tail then
                buckets[minBucket] = nil
            else
                bucket.head = head
            end
            job.minBucket = minBucket
            job.openCount = job.openCount - 1
            return tileKey, minBucket
        end
        minBucket = minBucket + 1
    end
    job.minBucket = maxBucket + 1
    job.openCount = 0
    return nil, nil
end

local function collisionAwareJob(startX, startZ, targetX, targetZ, options)
    local maxRouteTiles = options.maxRouteTiles
    local initialDistance = chebyshevDistance(startX, startZ, targetX, targetZ)
    if maxRouteTiles and initialDistance > maxRouteTiles then
        return nil, string.format("Destination is more than %d tiles away.", maxRouteTiles)
    end

    local padding = options.searchPadding or maxRouteTiles or 12799
    local bounds = options.worldBounds
    local minX = math.max(bounds and bounds.minX or 0, math.min(startX, targetX) - padding)
    local maxX = math.min(bounds and bounds.maxX or 12799, math.max(startX, targetX) + padding)
    local minZ = math.max(bounds and bounds.minZ or 0, math.min(startZ, targetZ) - padding)
    local maxZ = math.min(bounds and bounds.maxZ or 12799, math.max(startZ, targetZ) + padding)
    local startKey = key(startX, startZ)

    local job = {
        canStep = options.canStep,
        neighborMask = options.neighborMask,
        maxRouteTiles = maxRouteTiles,
        maxVisitedTiles = options.maxVisitedTiles or Pathfinder.DEFAULT_MAX_VISITED_TILES,
        nearestTargetRadius = options.nearestTargetRadius,
        targetBlocked = options.targetBlocked == true,
        minX = minX,
        maxX = maxX,
        minZ = minZ,
        maxZ = maxZ,
        targetKey = key(targetX, targetZ),
        targetX = targetX,
        targetZ = targetZ,
        closestX = startX,
        closestZ = startZ,
        closestDistance = initialDistance,
        buckets = {},
        minBucket = initialDistance,
        maxBucket = initialDistance,
        openCount = 0,
        distances = { [startKey] = 0 },
        diagonals = { [startKey] = 0 },
        closed = {},
        cameFrom = {},
        visited = 0,
    }
    pushBucket(job, initialDistance, startKey)
    return job
end

local function updateBestFallback(job, tileKey, travelledDistance)
    if not job.nearestTargetRadius then return end
    if job.targetBlocked and tileKey == job.targetKey then return end
    local x, z = keyX(tileKey), keyZ(tileKey)
    local remaining = euclideanSquaredDistance(x, z, job.targetX, job.targetZ)
    if remaining > job.nearestTargetRadius * job.nearestTargetRadius then return end

    if
        job.bestFallbackKey == nil
        or remaining < job.bestFallbackDistance
        or (remaining == job.bestFallbackDistance and travelledDistance < job.bestFallbackTravelled)
        or (remaining == job.bestFallbackDistance and travelledDistance == job.bestFallbackTravelled and x < job.bestFallbackX)
        or (
            remaining == job.bestFallbackDistance
            and travelledDistance == job.bestFallbackTravelled
            and x == job.bestFallbackX
            and z < job.bestFallbackZ
        )
    then
        job.bestFallbackKey = tileKey
        job.bestFallbackDistance = remaining
        job.bestFallbackTravelled = travelledDistance
        job.bestFallbackX = x
        job.bestFallbackZ = z
    end
end

local function fallbackRoute(job)
    if not job.bestFallbackKey then return nil end
    job.resolvedTargetX = keyX(job.bestFallbackKey)
    job.resolvedTargetZ = keyZ(job.bestFallbackKey)
    job.adjustedTarget = job.resolvedTargetX ~= job.targetX or job.resolvedTargetZ ~= job.targetZ
    return reconstructRoute(job.cameFrom, job.bestFallbackKey)
end

local function stepCollisionJob(job, expansionBudget)
    local expanded = 0
    local closed = job.closed
    local distances = job.distances
    local diagonals = job.diagonals
    local cameFrom = job.cameFrom
    local targetX, targetZ = job.targetX, job.targetZ
    local minX, maxX, minZ, maxZ = job.minX, job.maxX, job.minZ, job.maxZ
    local neighborMask = job.neighborMask
    local canStep = job.canStep
    while job.openCount > 0 and expanded < expansionBudget do
        local currentKey, currentScore = popBucket(job)
        if currentKey == nil then break end
        if not closed[currentKey] then
            -- With consistent Chebyshev A*, once the minimum f-score exceeds
            -- bestFallbackTravelled + 1, no remaining tile at distance 1 from
            -- a blocked target can have a lower path length.
            if job.targetBlocked and job.bestFallbackDistance == 1 and currentScore > job.bestFallbackTravelled + 1 then
                return fallbackRoute(job), nil, true
            end

            closed[currentKey] = true
            local currentDistance = distances[currentKey]
            local currentDiagonals = diagonals[currentKey] or 0
            local currentX, currentZ = keyX(currentKey), keyZ(currentKey)
            local remainingDistance = chebyshevDistance(currentX, currentZ, targetX, targetZ)
            if remainingDistance < job.closestDistance then
                job.closestX = currentX
                job.closestZ = currentZ
                job.closestDistance = remainingDistance
            end
            job.visited = job.visited + 1
            expanded = expanded + 1
            updateBestFallback(job, currentKey, currentDistance)

            if job.visited > job.maxVisitedTiles then
                local route = fallbackRoute(job)
                if route then return route, nil, true end
                return nil, "No route found within the search limit.", true
            end

            if currentKey == job.targetKey and not job.targetBlocked then
                job.resolvedTargetX = currentX
                job.resolvedTargetZ = currentZ
                return reconstructRoute(cameFrom, currentKey), nil, true
            end

            if not job.maxRouteTiles or currentDistance < job.maxRouteTiles then
                local movementMask = neighborMask and neighborMask(currentX, currentZ) or nil
                local nextDistance = currentDistance + 1
                for directionIndex = 1, 8 do
                    local nextX = currentX + DIRECTION_X[directionIndex]
                    local nextZ = currentZ + DIRECTION_Z[directionIndex]
                    if nextX >= minX and nextX <= maxX and nextZ >= minZ and nextZ <= maxZ then
                        local canMove = movementMask ~= nil and movementMask & (1 << (directionIndex - 1)) ~= 0
                            or movementMask == nil and canStep(currentX, currentZ, nextX, nextZ)
                        if canMove then
                            local nextKey = key(nextX, nextZ)
                            local previousDistance = distances[nextKey]
                            local nextDiagonals = currentDiagonals + (directionIndex > 4 and 1 or 0)
                            if previousDistance == nil or nextDistance < previousDistance then
                                distances[nextKey] = nextDistance
                                diagonals[nextKey] = nextDiagonals
                                cameFrom[nextKey] = currentKey
                                local dx = targetX - nextX
                                if dx < 0 then dx = -dx end
                                local dz = targetZ - nextZ
                                if dz < 0 then dz = -dz end
                                pushBucket(job, nextDistance + (dx > dz and dx or dz), nextKey)
                            elseif nextDistance == previousDistance and nextDiagonals < diagonals[nextKey] then
                                diagonals[nextKey] = nextDiagonals
                                cameFrom[nextKey] = currentKey
                            end
                        end
                    end
                end
            end
        end
    end

    if job.openCount == 0 then
        local route = fallbackRoute(job)
        if route then return route, nil, true end
        return nil, "No walkable route could be found.", true
    end
    return nil, nil, false
end

function Pathfinder.Start(startX, startZ, targetX, targetZ, options)
    options = options or {}
    if options.canStep or options.neighborMask then
        return collisionAwareJob(startX, startZ, targetX, targetZ, options)
    end
    local route, routeError = directRoute(startX, startZ, targetX, targetZ, options.maxRouteTiles)
    if not route then return nil, routeError end
    return { done = true, route = route }
end

function Pathfinder.Step(job, expansionBudget)
    if job.done then return job.route, job.error, true end
    return stepCollisionJob(job, math.max(1, expansionBudget or 64))
end

function Pathfinder.Find(startX, startZ, targetX, targetZ, options)
    local job, startError = Pathfinder.Start(startX, startZ, targetX, targetZ, options)
    if not job then return nil, startError end
    while true do
        local route, routeError, done = Pathfinder.Step(job, 100000)
        if done then return route, routeError end
    end
end

return Pathfinder

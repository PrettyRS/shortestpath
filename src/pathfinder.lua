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

local function collisionAwareJob(startX, startZ, targetX, targetZ, options)
    local maxRouteTiles = options.maxRouteTiles
    local initialDistance = chebyshevDistance(startX, startZ, targetX, targetZ)
    if maxRouteTiles and initialDistance > maxRouteTiles then
        return nil, string.format("Destination is more than %d tiles away.", maxRouteTiles)
    end

    local padding = options.searchPadding or maxRouteTiles or 12799
    local minX = math.max(0, math.min(startX, targetX) - padding)
    local maxX = math.min(12799, math.max(startX, targetX) + padding)
    local minZ = math.max(0, math.min(startZ, targetZ) - padding)
    local maxZ = math.min(12799, math.max(startZ, targetZ) + padding)
    local startKey = key(startX, startZ)

    return {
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
        closestDistance = chebyshevDistance(startX, startZ, targetX, targetZ),
        boundary = { startKey },
        boundaryHead = 1,
        boundaryTail = 1,
        distances = { [startKey] = 0 },
        cameFrom = {},
        visited = 0,
    }
end

local function updateBestFallback(job, tileKey, travelledDistance)
    if not job.nearestTargetRadius then return end
    local x, z = keyX(tileKey), keyZ(tileKey)
    local remaining = euclideanSquaredDistance(x, z, job.targetX, job.targetZ)
    if remaining > job.nearestTargetRadius * job.nearestTargetRadius then return end

    if job.bestFallbackKey == nil
        or remaining < job.bestFallbackDistance
        or (remaining == job.bestFallbackDistance
            and travelledDistance < job.bestFallbackTravelled)
        or (remaining == job.bestFallbackDistance
            and travelledDistance == job.bestFallbackTravelled
            and x < job.bestFallbackX)
        or (remaining == job.bestFallbackDistance
            and travelledDistance == job.bestFallbackTravelled
            and x == job.bestFallbackX and z < job.bestFallbackZ) then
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
    job.adjustedTarget = job.resolvedTargetX ~= job.targetX
        or job.resolvedTargetZ ~= job.targetZ
    return reconstructRoute(job.cameFrom, job.bestFallbackKey)
end

local function stepCollisionJob(job, expansionBudget)
    local expanded = 0
    while job.boundaryHead <= job.boundaryTail and expanded < expansionBudget do
        local currentKey = job.boundary[job.boundaryHead]
        job.boundary[job.boundaryHead] = nil
        job.boundaryHead = job.boundaryHead + 1
        local currentDistance = job.distances[currentKey]

        -- Once every tile in the cheapest adjacent layer has been considered,
        -- a statically blocked target cannot receive a better walking result.
        if job.targetBlocked and job.bestFallbackDistance == 1
            and currentDistance > job.bestFallbackTravelled then
            return fallbackRoute(job), nil, true
        end

        local currentX, currentZ = keyX(currentKey), keyZ(currentKey)
        local remainingDistance = chebyshevDistance(
            currentX, currentZ, job.targetX, job.targetZ)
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
            return reconstructRoute(job.cameFrom, currentKey), nil, true
        end

        if not job.maxRouteTiles or currentDistance < job.maxRouteTiles then
            local movementMask = job.neighborMask
                and job.neighborMask(currentX, currentZ)
                or nil
            for directionIndex = 1, 8 do
                local nextX = currentX + DIRECTION_X[directionIndex]
                local nextZ = currentZ + DIRECTION_Z[directionIndex]
                local canMove = movementMask ~= nil
                    and movementMask & (1 << (directionIndex - 1)) ~= 0
                    or movementMask == nil
                        and job.canStep(currentX, currentZ, nextX, nextZ)
                if nextX >= job.minX and nextX <= job.maxX
                    and nextZ >= job.minZ and nextZ <= job.maxZ
                    and canMove then
                    local nextKey = key(nextX, nextZ)
                    if job.distances[nextKey] == nil then
                        job.distances[nextKey] = currentDistance + 1
                        job.cameFrom[nextKey] = currentKey
                        job.boundaryTail = job.boundaryTail + 1
                        job.boundary[job.boundaryTail] = nextKey
                    end
                end
            end
        end
    end

    if job.boundaryHead > job.boundaryTail then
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
    local route, routeError = directRoute(
        startX, startZ, targetX, targetZ, options.maxRouteTiles)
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

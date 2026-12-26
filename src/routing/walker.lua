local Walker = {}
local Pathfinder = require("src/routing/pathfinder")

local function debug(debugLog, format, ...)
    if debugLog then debugLog(string.format(format, ...)) end
end

function Walker.StartLeg(job)
    local leg = job.legs[job.legIndex]
    if not leg then return true end
    debug(
        job.debugLog,
        "leg %d/%d start (%d,%d,%d) -> (%d,%d,%d) transition=%s",
        job.legIndex,
        #job.legs,
        leg.fromX,
        leg.fromZ,
        leg.level,
        leg.targetX,
        leg.targetZ,
        leg.level,
        leg.transition and leg.transition.kind or "walking"
    )
    local options = {
        maxRouteTiles = job.maxRouteTiles,
        maxVisitedTiles = job.maxVisitedTiles,
        worldBounds = job.worldBounds,
        searchPadding = job.searchPadding,
        nearestTargetRadius = leg.nearestTargetRadius,
        targetBlocked = leg.targetBlocked,
        neighborMask = function(x, z)
            return job.neighborMask(x, z, leg.level)
        end,
    }
    local pathfinder, routeError = Pathfinder.Start(leg.fromX, leg.fromZ, leg.targetX, leg.targetZ, options)
    if not pathfinder then
        job.error = routeError
        debug(job.debugLog, "leg %d failed to start: %s", job.legIndex, tostring(routeError))
        return true
    end
    job.pathfinder = pathfinder
    return false
end

function Walker.Step(job, expansionBudget)
    if job.error then return nil, job.error, true end
    if not job.pathfinder then return job.route, nil, true end

    local nodes, routeError, done = Pathfinder.Step(job.pathfinder, expansionBudget)
    job.visited = job.visited + (job.pathfinder.visited or 0) - (job.legVisited or 0)
    job.legVisited = job.pathfinder.visited or 0
    if not done then return nil, nil, false end
    if not nodes then
        local leg = job.legs[job.legIndex]
        debug(
            job.debugLog,
            "leg %d/%d failed after %d total visited tiles: (%d,%d,%d) -> (%d,%d,%d); closest=(%s,%s,%d) remaining=%s: %s",
            job.legIndex,
            #job.legs,
            job.visited,
            leg.fromX,
            leg.fromZ,
            leg.level,
            leg.targetX,
            leg.targetZ,
            leg.level,
            tostring(job.pathfinder.closestX),
            tostring(job.pathfinder.closestZ),
            leg.level,
            tostring(job.pathfinder.closestDistance),
            tostring(routeError)
        )
        return nil, routeError, true
    end

    -- Only the final walking leg may move the user's destination. Transport
    -- entry legs can snap beside an interaction object without ending the route.
    if job.legIndex == #job.legs and job.pathfinder.adjustedTarget then
        job.resolvedTargetX = job.pathfinder.resolvedTargetX
        job.resolvedTargetZ = job.pathfinder.resolvedTargetZ
    end

    local leg = job.legs[job.legIndex]
    debug(
        job.debugLog,
        "leg %d/%d completed with %d route nodes%s",
        job.legIndex,
        #job.legs,
        #nodes,
        leg.transition and ("; applying " .. tostring(leg.transition.kind)) or ""
    )
    for index = 2, #nodes do
        job.route[#job.route + 1] = {
            x = nodes[index].x,
            z = nodes[index].z,
            level = leg.level,
        }
    end
    if leg.transition then
        job.route[#job.route + 1] = {
            x = leg.transition.walkDestinationX,
            z = leg.transition.walkDestinationZ,
            level = leg.transition.destinationLevel,
            transition = leg.transition,
        }
    end

    job.legIndex = job.legIndex + 1
    job.pathfinder = nil
    job.legVisited = 0
    if Walker.StartLeg(job) then
        if job.error then return nil, job.error, true end
        debug(job.debugLog, "route completed with %d nodes and %d visited tiles", #job.route, job.visited)
        return job.route, nil, true
    end
    return nil, nil, false
end

return Walker

local MapLinks = require("src/map_links")
local Pathfinder = require("src/pathfinder")
local TransportRegistry = require("src/transports/registry")

for _, provider in ipairs(require("src/transports/catalog")) do
    if not TransportRegistry.Get(provider.id) then
        TransportRegistry.Register(provider)
    end
end

local RoutePlanner = {}

local function debug(debugLog, format, ...)
    if debugLog then debugLog(string.format(format, ...)) end
end

function RoutePlanner.WarmStep(linkBudget)
    return MapLinks.WarmStep(linkBudget)
end

local function distance(x1, z1, x2, z2)
    return math.max(math.abs(x2 - x1), math.abs(z2 - z1))
end

local function newLeg(from, to, transition)
    return {
        fromX = from.x,
        fromZ = from.z,
        level = from.level,
        targetX = to.x,
        targetZ = to.z,
        transition = transition,
    }
end

local function appendTransportTransitions(plan, source, start)
    local transport = source.transport
    if not transport then return end
    local transitions = source.transportTransitions
    if not transitions then
        transitions = { {
            kind = transport.kind,
            name = transport.name,
            instruction = transport.instruction,
            itemTeleportKey = transport.itemTeleportKey,
            iconObjectID = transport.iconObjectID,
            iconSpriteID = transport.iconSpriteID,
            originX = source.originX or start.x,
            originZ = source.originZ or start.z,
            originLevel = source.originLevel or start.level,
            destinationX = source.x,
            destinationZ = source.z,
            destinationLevel = source.level,
            interactionRadius = source.interactionRadius,
            interactionTargetBlocked = source.interactionTargetBlocked,
            instructionRadius = source.instructionRadius,
            landingX = source.landingX,
            landingZ = source.landingZ,
        } }
    end
    for _, transition in ipairs(transitions) do
        local destinationFeature = MapLinks.FeatureAt(
            transition.destinationX,
            transition.destinationZ,
            transition.destinationLevel
        )
        local landingX = transition.landingX or transition.destinationX
        local landingZ = transition.landingZ or transition.destinationZ
        if not transition.landingX and destinationFeature then
            landingX, landingZ = MapLinks.ResolveEndpoint(
                transition.destinationX,
                transition.destinationZ,
                transition.destinationLevel,
                destinationFeature
            )
        end
        plan[#plan + 1] = {
            transportID = transport.id,
            kind = transition.kind or transport.kind,
            name = transition.name or transport.name,
            instruction = transition.instruction or transport.instruction,
            itemTeleportKey = transition.itemTeleportKey or transport.itemTeleportKey,
            iconObjectID = transition.iconObjectID or transport.iconObjectID,
            iconSpriteID = transition.iconSpriteID or transport.iconSpriteID,
            originX = transition.originX,
            originZ = transition.originZ,
            originLevel = transition.originLevel,
            walkOriginX = transition.originX,
            walkOriginZ = transition.originZ,
            destinationX = transition.destinationX,
            destinationZ = transition.destinationZ,
            destinationLevel = transition.destinationLevel,
            walkDestinationX = landingX,
            walkDestinationZ = landingZ,
            interactionRadius = transition.interactionRadius
                or source.interactionRadius,
            interactionTargetBlocked = transition.interactionTargetBlocked,
            instructionRadius = transition.instructionRadius
                or source.instructionRadius,
        }
    end
end

local function startLeg(job)
    local leg = job.legs[job.legIndex]
    if not leg then return true end
    debug(job.debugLog,
        "leg %d/%d start (%d,%d,%d) -> (%d,%d,%d) transition=%s",
        job.legIndex,
        #job.legs,
        leg.fromX,
        leg.fromZ,
        leg.level,
        leg.targetX,
        leg.targetZ,
        leg.level,
        leg.transition and leg.transition.kind or "walking")
    local options = {
        maxRouteTiles = job.maxRouteTiles,
        maxVisitedTiles = job.maxVisitedTiles,
        nearestTargetRadius = leg.nearestTargetRadius,
        targetBlocked = leg.targetBlocked,
        neighborMask = function(x, z)
            return job.neighborMask(x, z, leg.level)
        end,
    }
    local pathfinder, routeError = Pathfinder.Start(
        leg.fromX,
        leg.fromZ,
        leg.targetX,
        leg.targetZ,
        options
    )
    if not pathfinder then
        job.error = routeError
        debug(job.debugLog, "leg %d failed to start: %s",
            job.legIndex, tostring(routeError))
        return true
    end
    job.pathfinder = pathfinder
    return false
end

function RoutePlanner.Start(startX, startZ, startLevel, targetX, targetZ, targetLevel, options)
    options = options or {}
    local debugLog = type(options.debugLog) == "function" and options.debugLog or nil
    local directDistance = distance(startX, startZ, targetX, targetZ)
    local minimumTeleportDistance = math.max(
        0,
        math.tointeger(tonumber(options.minimumTeleportDistance) or 0) or 0
    )
    local walkingSource = {
        x = startX,
        z = startZ,
        level = startLevel,
    }
    debug(debugLog,
        "start (%d,%d,%d) feature=%s -> (%d,%d,%d) feature=%s distance=%d",
        startX,
        startZ,
        startLevel,
        tostring(MapLinks.FeatureAt(startX, startZ, startLevel)),
        targetX,
        targetZ,
        targetLevel,
        tostring(MapLinks.FeatureAt(targetX, targetZ, targetLevel)),
        directDistance)
    local sources = { walkingSource }
    local transportSources = TransportRegistry.GetSources({
        start = walkingSource,
        target = { x = targetX, z = targetZ, level = targetLevel },
        directDistance = directDistance,
        minimumTransportDistance = minimumTeleportDistance,
        options = options,
    })
    local originAccess = {}
    local originTargets = {}
    local originKeys = {}
    local accessSources = { walkingSource }
    for _, source in ipairs(transportSources) do
        if source.originX ~= nil then
            assert(type(source.originX) == "number"
                and type(source.originZ) == "number"
                and type(source.originLevel) == "number",
                "an origin-aware transport requires complete origin coordinates")
            local originKey = table.concat({
                source.originLevel, source.originX, source.originZ,
            }, ":")
            if originAccess[originKey] == nil then
                originAccess[originKey] = false
                originKeys[#originKeys + 1] = originKey
                originTargets[#originTargets + 1] = {
                    x = source.originX,
                    z = source.originZ,
                    level = source.originLevel,
                }
            end
        else
            accessSources[#accessSources + 1] = source
        end
    end
    if #originTargets > 0 then
        local accessResults = MapLinks.FindPlansToTargets(
            accessSources, originTargets, options)
        for index, result in ipairs(accessResults) do
            if result.plan then
                local accessPlan = {}
                appendTransportTransitions(
                    accessPlan, result.source, walkingSource)
                for _, link in ipairs(result.plan) do
                    accessPlan[#accessPlan + 1] = link
                end
                originAccess[originKeys[index]] = {
                    plan = accessPlan,
                    cost = result.cost,
                }
            end
        end
    end
    for _, source in ipairs(transportSources) do
        if source.originX ~= nil then
            local originKey = table.concat({
                source.originLevel, source.originX, source.originZ,
            }, ":")
            local access = originAccess[originKey]
            if access then
                source.cost = source.cost + access.cost
                source.originPlan = access.plan
                sources[#sources + 1] = source
            end
        else
            sources[#sources + 1] = source
        end
    end

    local plan, planError, estimatedCost, chosenSource
    plan, planError, estimatedCost, chosenSource = MapLinks.FindBestPlan(
        sources,
        targetX,
        targetZ,
        targetLevel,
        options
    )
    local startFeature = MapLinks.FeatureAt(startX, startZ, startLevel)
    local targetFeature = MapLinks.FeatureAt(targetX, targetZ, targetLevel)
    -- Straight-line distance is only a valid comparison when feature data
    -- proves both tiles belong to the same walkable component. A missing
    -- feature must not make direct walking override a transport plan.
    if startLevel == targetLevel
        and (options.preferDirectWalking == true
            or (startFeature ~= nil and startFeature == targetFeature)) then
        local directCost = directDistance
        if options.preferDirectWalking == true
            or not plan or directCost <= estimatedCost then
            plan = {}
            chosenSource = sources[1]
            estimatedCost = directCost
            if options.preferDirectWalking == true then
                debug(debugLog,
                    "selected direct walking because the destination is present in the current source region")
            else
                debug(debugLog,
                    "selected direct walking because its cost %d is no greater than the map plan",
                    directCost)
            end
        end
    end

    local chosenTransport = chosenSource and chosenSource.transport
    if chosenTransport then
        local combinedPlan = {}
        for _, link in ipairs(chosenSource.originPlan or {}) do
            combinedPlan[#combinedPlan + 1] = link
        end
        appendTransportTransitions(combinedPlan, chosenSource, walkingSource)
        for _, link in ipairs(plan) do
            combinedPlan[#combinedPlan + 1] = link
        end
        plan = combinedPlan
    end
    if not plan then
        if startLevel ~= targetLevel then
            debug(debugLog, "map planning failed: %s", tostring(planError))
            return nil, planError
        end
        debug(debugLog,
            "map planning returned no plan on the same level; falling back to walking: %s",
            tostring(planError))
        plan = {}
    end

    debug(debugLog, "selected %d map link(s), estimated cost=%s, source=%s",
        #plan,
        tostring(estimatedCost),
        chosenTransport and (chosenTransport.id .. ":" .. chosenTransport.name)
            or "walking")
    for index, link in ipairs(plan) do
        debug(debugLog,
            "link %d/%d %s: (%d,%d,%d)[%s] -> (%d,%d,%d)[%s]",
            index,
            #plan,
            tostring(link.kind),
            link.originX,
            link.originZ,
            link.originLevel,
            tostring(MapLinks.FeatureAt(
                link.originX, link.originZ, link.originLevel)),
            link.destinationX,
            link.destinationZ,
            link.destinationLevel,
            tostring(MapLinks.FeatureAt(
                link.destinationX, link.destinationZ, link.destinationLevel)))
    end

    local legs = {}
    local current = { x = startX, z = startZ, level = startLevel }
    for _, link in ipairs(plan) do
        local origin = {
            x = link.walkOriginX,
            z = link.walkOriginZ,
            level = link.originLevel,
        }
        local leg = newLeg(current, origin, link)
        if link.interactionRadius then
            leg.nearestTargetRadius = link.interactionRadius
            -- Interactive transports are not necessarily collision-blocked.
            -- Open gates and similar entries can be walked onto directly;
            -- object tiles such as fairy rings still need the nearby fallback.
            if link.interactionTargetBlocked ~= nil then
                leg.targetBlocked = link.interactionTargetBlocked
            else
                leg.targetBlocked = options.neighborMask(
                    origin.x,
                    origin.z,
                    origin.level) == 0
            end
        end
        legs[#legs + 1] = leg
        current = {
            x = link.walkDestinationX,
            z = link.walkDestinationZ,
            level = link.destinationLevel,
        }
    end
    -- Feature data is only needed to compare map-link regions. Its absence at
    -- the clicked tile must not suppress the ordinary walking leg after a
    -- transport; collision pathfinding can still reach that exact tile (or
    -- apply the configured nearest-target fallback).
    local finalLeg = newLeg(current, {
        x = targetX,
        z = targetZ,
        level = targetLevel,
    })
    finalLeg.nearestTargetRadius = options.nearestTargetRadius
    finalLeg.targetBlocked = options.targetBlocked
    legs[#legs + 1] = finalLeg

    local job = {
        legs = legs,
        legIndex = 1,
        route = { { x = startX, z = startZ, level = startLevel } },
        neighborMask = assert(options.neighborMask, "RoutePlanner requires neighborMask"),
        maxRouteTiles = options.maxRouteTiles,
        maxVisitedTiles = options.maxVisitedTiles or Pathfinder.DEFAULT_MAX_VISITED_TILES,
        visited = 0,
        linkCount = #plan,
        transport = chosenTransport,
        estimatedCost = estimatedCost,
        debugLog = debugLog,
    }
    startLeg(job)
    return job
end

function RoutePlanner.Step(job, expansionBudget)
    if job.error then return nil, job.error, true end
    if not job.pathfinder then return job.route, nil, true end

    local nodes, routeError, done = Pathfinder.Step(job.pathfinder, expansionBudget)
    job.visited = job.visited + (job.pathfinder.visited or 0) - (job.legVisited or 0)
    job.legVisited = job.pathfinder.visited or 0
    if not done then return nil, nil, false end
    if not nodes then
        local leg = job.legs[job.legIndex]
        debug(job.debugLog,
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
            tostring(routeError))
        return nil, routeError, true
    end

    -- Only the final walking leg may move the user's destination. Transport
    -- entry legs can snap beside an interaction object without ending the route.
    if job.legIndex == #job.legs and job.pathfinder.adjustedTarget then
        job.resolvedTargetX = job.pathfinder.resolvedTargetX
        job.resolvedTargetZ = job.pathfinder.resolvedTargetZ
    end

    local leg = job.legs[job.legIndex]
    debug(job.debugLog, "leg %d/%d completed with %d route nodes%s",
        job.legIndex,
        #job.legs,
        #nodes,
        leg.transition and ("; applying " .. tostring(leg.transition.kind)) or "")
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
    if startLeg(job) then
        if job.error then return nil, job.error, true end
        debug(job.debugLog, "route completed with %d nodes and %d visited tiles",
            #job.route, job.visited)
        return job.route, nil, true
    end
    return nil, nil, false
end

return RoutePlanner

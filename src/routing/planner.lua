local MapLinks = require("src/map_links/links")
local Pathfinder = require("src/routing/pathfinder")
local RoutePlan = require("src/routing/plan")
local RouteWalker = require("src/routing/walker")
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

function RoutePlanner.Start(startX, startZ, startLevel, targetX, targetZ, targetLevel, options)
    options = options or {}
    local debugLog = type(options.debugLog) == "function" and options.debugLog or nil
    local directDistance = distance(startX, startZ, targetX, targetZ)
    local minimumTeleportDistance = math.max(0, math.tointeger(tonumber(options.minimumTeleportDistance) or 0) or 0)
    local walkingSource = {
        x = startX,
        z = startZ,
        level = startLevel,
    }
    if debugLog then
        debug(
            debugLog,
            "start (%d,%d,%d) feature=%s -> (%d,%d,%d) feature=%s distance=%d",
            startX,
            startZ,
            startLevel,
            tostring(MapLinks.FeatureAt(startX, startZ, startLevel)),
            targetX,
            targetZ,
            targetLevel,
            tostring(MapLinks.FeatureAt(targetX, targetZ, targetLevel)),
            directDistance
        )
    end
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
            assert(
                type(source.originX) == "number"
                    and type(source.originZ) == "number"
                    and type(source.originLevel) == "number",
                "an origin-aware transport requires complete origin coordinates"
            )
            local originKey = table.concat({
                source.originLevel,
                source.originX,
                source.originZ,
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
    local startFeature = MapLinks.FeatureAt(startX, startZ, startLevel)
    local targetFeature = MapLinks.FeatureAt(targetX, targetZ, targetLevel)
    local directPlan, directPlanError, directBestCost, directChosenSource
    local accessCostLimit
    if #originTargets > 0 then
        directPlan, directPlanError, directBestCost, directChosenSource =
            MapLinks.FindBestPlan(accessSources, targetX, targetZ, targetLevel, options)
        if directPlan and directBestCost then accessCostLimit = directBestCost end
        local accessResults = MapLinks.FindPlansToTargets(accessSources, originTargets, options, accessCostLimit)
        for index, result in ipairs(accessResults) do
            if result.plan then
                local accessPlan = {}
                RoutePlan.AppendTransportTransitions(accessPlan, result.source, walkingSource)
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
    local bestSourceByDestination = {}
    local addedOriginSources = false
    for _, source in ipairs(transportSources) do
        local resolved = source
        if source.originX ~= nil then
            local originKey = table.concat({
                source.originLevel,
                source.originX,
                source.originZ,
            }, ":")
            local access = originAccess[originKey]
            if access and (not accessCostLimit or access.cost + source.cost <= accessCostLimit) then
                source.cost = source.cost + access.cost
                source.originPlan = access.plan
                addedOriginSources = true
            else
                resolved = nil
            end
        end
        if resolved then
            local destinationKey = table.concat({
                resolved.level,
                resolved.x,
                resolved.z,
                resolved.landingX or "",
                resolved.landingZ or "",
                resolved.featurelessWalkingRadius or 0,
            }, ":")
            local existingIndex = bestSourceByDestination[destinationKey]
            if not existingIndex then
                sources[#sources + 1] = resolved
                bestSourceByDestination[destinationKey] = #sources
            elseif resolved.cost < sources[existingIndex].cost then
                sources[existingIndex] = resolved
            end
        end
    end

    local plan, planError, estimatedCost, chosenSource
    if #originTargets > 0 and not addedOriginSources then
        plan, planError, estimatedCost, chosenSource =
            directPlan, directPlanError, directBestCost, directChosenSource
    else
        plan, planError, estimatedCost, chosenSource =
            MapLinks.FindBestPlan(sources, targetX, targetZ, targetLevel, options)
    end
    -- Straight-line distance is only a valid comparison when feature data
    -- proves both tiles belong to the same walkable component. A missing
    -- feature must not make direct walking override a transport plan.
    if
        startLevel == targetLevel
        and (options.preferDirectWalking == true or (startFeature ~= nil and startFeature == targetFeature))
    then
        local directCost = directDistance
        if options.preferDirectWalking == true or not plan or directCost <= estimatedCost then
            plan = {}
            chosenSource = sources[1]
            estimatedCost = directCost
            if options.preferDirectWalking == true then
                debug(
                    debugLog,
                    "selected direct walking because the destination is present in the current source region"
                )
            else
                debug(
                    debugLog,
                    "selected direct walking because its cost %d is no greater than the map plan",
                    directCost
                )
            end
        end
    end

    local chosenTransport = chosenSource and chosenSource.transport
    if chosenTransport then
        local combinedPlan = {}
        for _, link in ipairs(chosenSource.originPlan or {}) do
            combinedPlan[#combinedPlan + 1] = link
        end
        RoutePlan.AppendTransportTransitions(combinedPlan, chosenSource, walkingSource)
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
        debug(
            debugLog,
            "map planning returned no plan on the same level; falling back to walking: %s",
            tostring(planError)
        )
        plan = {}
    end

    debug(
        debugLog,
        "selected %d map link(s), estimated cost=%s, source=%s",
        #plan,
        tostring(estimatedCost),
        chosenTransport and (chosenTransport.id .. ":" .. chosenTransport.name) or "walking"
    )
    if debugLog then
        for index, link in ipairs(plan) do
            debug(
                debugLog,
                "link %d/%d %s: (%d,%d,%d)[%s] -> (%d,%d,%d)[%s]",
                index,
                #plan,
                tostring(link.kind),
                link.originX,
                link.originZ,
                link.originLevel,
                tostring(MapLinks.FeatureAt(link.originX, link.originZ, link.originLevel)),
                link.destinationX,
                link.destinationZ,
                link.destinationLevel,
                tostring(MapLinks.FeatureAt(link.destinationX, link.destinationZ, link.destinationLevel))
            )
        end
    end

    local legs = RoutePlan.BuildLegs(plan, startX, startZ, startLevel, targetX, targetZ, targetLevel, options)

    local job = {
        legs = legs,
        legIndex = 1,
        route = { { x = startX, z = startZ, level = startLevel } },
        neighborMask = assert(options.neighborMask, "RoutePlanner requires neighborMask"),
        maxRouteTiles = options.maxRouteTiles,
        maxVisitedTiles = options.maxVisitedTiles or Pathfinder.DEFAULT_MAX_VISITED_TILES,
        worldBounds = options.worldBounds,
        searchPadding = options.searchPadding,
        visited = 0,
        linkCount = #plan,
        transport = chosenTransport,
        estimatedCost = estimatedCost,
        debugLog = debugLog,
    }
    RouteWalker.StartLeg(job)
    return job
end

function RoutePlanner.Step(job, expansionBudget)
    return RouteWalker.Step(job, expansionBudget)
end

return RoutePlanner

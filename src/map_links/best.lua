local Best = {}
local Graph = require("src/map_links/graph")
local MapFeatures = require("src/map_links/features")
local Search = require("src/map_links/search")
local distance, heapPop, planFromState = Search.Distance, Search.Pop, Search.PlanFromState

function Best.Find(sources, targetX, targetZ, targetLevel, options)
    local targetFeature = MapFeatures.At(targetX, targetZ, targetLevel)
    options = options or {}

    local linksByFeature = Graph.Links()
    local open = {}
    local scores = {}
    local best
    local bestCost = math.huge
    for index, source in ipairs(sources) do
        local feature, resolvedSourceX, resolvedSourceZ = MapFeatures.ResolveNearby(source.x, source.z, source.level)
        if feature then
            Search.PushSource(open, scores, index, source, feature, resolvedSourceX, resolvedSourceZ)
        -- Featureless transport landings may opt into a small walking radius
        -- when their exact interaction-object tile is absent from the feature
        -- raster. Distant featureless landings are never assumed connected.
        elseif
            source.level == targetLevel
            and distance(source.x, source.z, targetX, targetZ)
                <= math.max(0, tonumber(source.featurelessWalkingRadius) or 0)
        then
            local targetCost = (source.cost or 0) + distance(source.x, source.z, targetX, targetZ)
            if targetCost < bestCost then
                best = {
                    x = source.x,
                    z = source.z,
                    level = source.level,
                    cost = source.cost or 0,
                    source = source,
                }
                bestCost = targetCost
            end
        end
    end
    if #open == 0 then
        if best then return {}, nil, bestCost, best.source end
        return nil, "No map-link region data is available for one of these tiles."
    end

    local usefulFeatures = targetFeature and Graph.ReachableFromTargets({ [targetFeature] = true }) or nil
    while #open > 0 do
        local state = heapPop(open)
        if scores[state.id] == state.cost then
            if state.cost >= bestCost then break end
            if
                (targetFeature and state.feature == targetFeature)
                or (not targetFeature and state.level == targetLevel)
            then
                local targetCost = state.cost + distance(state.x, state.z, targetX, targetZ)
                if targetCost < bestCost then
                    best = state
                    bestCost = targetCost
                end
            end
            Search.Expand(open, scores, state, linksByFeature, options, usefulFeatures)
        end
    end
    if not best then
        return nil, "No ladder, stair, entrance, or other physical map link connects these areas."
    end

    return planFromState(best), nil, bestCost, best.source
end

return Best

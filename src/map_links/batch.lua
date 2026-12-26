local Batch = {}
local Graph = require("src/map_links/graph")
local MapFeatures = require("src/map_links/features")
local Search = require("src/map_links/search")
local distance, heapPop, planFromState = Search.Distance, Search.Pop, Search.PlanFromState

-- Resolve multiple destinations in one graph traversal to stay within the UI callback budget.
function Batch.Find(sources, targets, options, costLimit)
    local linksByFeature = Graph.Links()
    options = options or {}
    local results = {}
    if sources.x ~= nil then sources = { sources } end

    local targetsByFeature = {}
    local featurelessTargetsByLevel = {}
    for index, target in ipairs(targets) do
        local targetFeature = MapFeatures.At(target.x, target.z, target.level)
        local bucket
        if targetFeature then
            bucket = targetsByFeature[targetFeature]
            if not bucket then
                bucket = {}
                targetsByFeature[targetFeature] = bucket
            end
        else
            bucket = featurelessTargetsByLevel[target.level]
            if not bucket then
                bucket = {}
                featurelessTargetsByLevel[target.level] = bucket
            end
        end
        bucket[#bucket + 1] = {
            index = index,
            target = target,
            bestCost = math.huge,
        }
    end

    local open = {}
    local scores = {}
    local sourceFeatures = {}
    for index, source in ipairs(sources) do
        local sourceFeature, resolvedSourceX, resolvedSourceZ =
            MapFeatures.ResolveNearby(source.x, source.z, source.level)
        if sourceFeature then
            sourceFeatures[sourceFeature] = true
            Search.PushSource(open, scores, index, source, sourceFeature, resolvedSourceX, resolvedSourceZ)
        else
            local matching = featurelessTargetsByLevel[source.level]
            for _, candidate in ipairs(matching or {}) do
                local sourceCost = (source.cost or 0)
                    + distance(source.x, source.z, candidate.target.x, candidate.target.z)
                if sourceCost < candidate.bestCost then
                    candidate.bestCost = sourceCost
                    candidate.best = {
                        x = source.x,
                        z = source.z,
                        level = source.level,
                        cost = sourceCost,
                        source = source,
                    }
                end
            end
        end
    end
    if #open == 0 then
        for level, bucket in pairs(featurelessTargetsByLevel) do
            for _, candidate in ipairs(bucket) do
                results[candidate.index] = candidate.best
                        and {
                            plan = {},
                            cost = candidate.bestCost,
                            source = candidate.best.source,
                        }
                    or {
                        error = "No map-link region data is available for one of these tiles.",
                    }
            end
            featurelessTargetsByLevel[level] = nil
        end
        for _, bucket in pairs(targetsByFeature) do
            for _, candidate in ipairs(bucket) do
                results[candidate.index] = {
                    error = "No map-link region data is available for one of these tiles.",
                }
            end
        end
        return results
    end

    local hasFeatureless = next(featurelessTargetsByLevel) ~= nil
    local usefulFeatures = not hasFeatureless and Graph.ReachableFromTargets(targetsByFeature) or nil
    local reachableCandidates = {}
    local remainingTargets = 0
    if not hasFeatureless then
        local reachableFeatures = Graph.ReachableFromSources(sourceFeatures, options)
        for feature, bucket in pairs(targetsByFeature) do
            if reachableFeatures[feature] then
                for _, candidate in ipairs(bucket) do
                    reachableCandidates[#reachableCandidates + 1] = candidate
                    if candidate.bestCost == math.huge then remainingTargets = remainingTargets + 1 end
                end
            end
        end
    end
    local maxBestCost = math.huge
    local function recomputeMaxBestCost()
        local highest = 0
        for _, candidate in ipairs(reachableCandidates) do
            if candidate.bestCost > highest then highest = candidate.bestCost end
        end
        maxBestCost = highest
    end
    if not hasFeatureless and remainingTargets == 0 then recomputeMaxBestCost() end

    while #open > 0 do
        local state = heapPop(open)
        if scores[state.id] == state.cost then
            if costLimit and state.cost > costLimit then break end
            if not hasFeatureless and remainingTargets == 0 and state.cost >= maxBestCost then break end
            local matching = targetsByFeature[state.feature]
            if matching then
                for _, candidate in ipairs(matching) do
                    local target = candidate.target
                    local targetCost = state.cost + distance(state.x, state.z, target.x, target.z)
                    if targetCost < candidate.bestCost then
                        local previous = candidate.bestCost
                        candidate.best = state
                        candidate.bestCost = targetCost
                        if not hasFeatureless then
                            if previous == math.huge then
                                remainingTargets = remainingTargets - 1
                                if remainingTargets == 0 then recomputeMaxBestCost() end
                            elseif remainingTargets == 0 and previous == maxBestCost then
                                recomputeMaxBestCost()
                            end
                        end
                    end
                end
            end
            matching = featurelessTargetsByLevel[state.level]
            if matching then
                for _, candidate in ipairs(matching) do
                    local target = candidate.target
                    local targetCost = state.cost + distance(state.x, state.z, target.x, target.z)
                    if targetCost < candidate.bestCost then
                        candidate.best = state
                        candidate.bestCost = targetCost
                    end
                end
            end
            Search.Expand(open, scores, state, linksByFeature, options, usefulFeatures)
        end
    end

    local function collectCandidates(buckets)
        for _, bucket in pairs(buckets) do
            for _, candidate in ipairs(bucket) do
                if candidate.best then
                    results[candidate.index] = {
                        plan = planFromState(candidate.best),
                        cost = candidate.bestCost,
                        source = candidate.best.source,
                    }
                else
                    results[candidate.index] = {
                        error = "No ladder, stair, entrance, or other physical map link connects these areas.",
                    }
                end
            end
        end
    end
    collectCandidates(targetsByFeature)
    collectCandidates(featurelessTargetsByLevel)
    return results
end

return Batch

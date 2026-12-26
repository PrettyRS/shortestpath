local Search = {}
local MapFeatures = require("src/map_links/features")
local LinkRequirements = require("src/map_links/requirements")

local function distance(x1, z1, x2, z2)
    return math.max(math.abs(x2 - x1), math.abs(z2 - z1))
end

local function heapPush(heap, state)
    local index = #heap + 1
    while index > 1 do
        local parent = index // 2
        if heap[parent].cost <= state.cost then break end
        heap[index] = heap[parent]
        index = parent
    end
    heap[index] = state
end

local function heapPop(heap)
    local root = heap[1]
    local tail = table.remove(heap)
    if #heap == 0 then return root end
    local index = 1
    while index * 2 <= #heap do
        local child = index * 2
        if child + 1 <= #heap and heap[child + 1].cost < heap[child].cost then
            child = child + 1
        end
        if tail.cost <= heap[child].cost then break end
        heap[index] = heap[child]
        index = child
    end
    heap[index] = tail
    return root
end

local function planFromState(state)
    local plan = {}
    while state and state.link do
        plan[#plan + 1] = state.link
        state = state.parent
    end
    local first, last = 1, #plan
    while first < last do
        plan[first], plan[last] = plan[last], plan[first]
        first = first + 1
        last = last - 1
    end
    for _, link in ipairs(plan) do
        link.walkOriginX, link.walkOriginZ =
            MapFeatures.ResolveEndpoint(link.originX, link.originZ, link.originLevel, link.originFeature)
        link.walkDestinationX, link.walkDestinationZ = MapFeatures.ResolveEndpoint(
            link.destinationX,
            link.destinationZ,
            link.destinationLevel,
            link.destinationFeature
        )
    end
    return plan
end

Search.Push = heapPush
Search.Pop = heapPop
Search.Distance = distance
Search.PlanFromState = planFromState

function Search.PushSource(open, scores, index, source, feature, x, z)
    local id = -index
    local cost = (source.cost or 0) + distance(source.x, source.z, x, z)
    scores[id] = cost
    heapPush(open, { id = id, feature = feature, x = x, z = z, level = source.level, cost = cost, source = source })
end

function Search.Expand(open, scores, state, linksByFeature, options, usefulFeatures)
    local outgoing = linksByFeature[state.feature]
    if not outgoing then return end
    local stateX, stateZ, stateCost = state.x, state.z, state.cost
    local minNextCost = stateCost + 1
    for index = 1, #outgoing do
        local link = outgoing[index]
        if not usefulFeatures or usefulFeatures[link.destinationFeature] then
            local existing = scores[link.id]
            if existing == nil or minNextCost < existing then
                if not link.requirement or LinkRequirements.IsAvailable(options, link.requirement) then
                    local dx = link.originX - stateX
                    if dx < 0 then dx = -dx end
                    local dz = link.originZ - stateZ
                    if dz < 0 then dz = -dz end
                    local cost = minNextCost + (dx > dz and dx or dz)
                    if existing == nil or cost < existing then
                        scores[link.id] = cost
                        heapPush(open, {
                            id = link.id,
                            feature = link.destinationFeature,
                            x = link.destinationX,
                            z = link.destinationZ,
                            level = link.destinationLevel,
                            cost = cost,
                            link = link,
                            parent = state,
                            source = state.source,
                        })
                    end
                end
            end
        end
    end
end

return Search

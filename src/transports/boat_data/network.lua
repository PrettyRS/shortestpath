local Common = require("src/transports/boat_data/common")
local route = Common.New
local Network = {}

local function endpointKey(x, z, level)
    return table.concat({ x, z, level or 0 }, ":")
end

local function appendUnique(target, seen, values)
    for _, value in ipairs(values or {}) do
        if not seen[value] then
            seen[value] = true
            target[#target + 1] = value
        end
    end
end

local function routeTransition(routeData)
    return {
        kind = routeData.kind,
        name = routeData.name,
        instruction = routeData.instruction,
        originX = routeData.originX,
        originZ = routeData.originZ,
        originLevel = routeData.originLevel,
        destinationX = routeData.x,
        destinationZ = routeData.z,
        destinationLevel = routeData.level,
        interactionRadius = routeData.interactionRadius,
        instructionRadius = routeData.instructionRadius,
        landingX = routeData.landingX,
        landingZ = routeData.landingZ,
    }
end

-- Complete a directed transport family with shortest multi-hop journeys. Only
-- direct services are used as graph edges, so generated routes never recurse
-- through other generated routes.
function Network.Complete(routes, family)
    local edgesByOrigin = {}
    local directPairs = {}
    local originKeys = {}
    local originRouteByKey = {}
    local generatedPairs = {}
    for _, routeData in ipairs(routes) do
        if routeData.family == family and not routeData.transitions then
            local originKey = endpointKey(routeData.originX, routeData.originZ, routeData.originLevel)
            local destinationKey = endpointKey(routeData.x, routeData.z, routeData.level)
            local edges = edgesByOrigin[originKey] or {}
            edgesByOrigin[originKey] = edges
            edges[#edges + 1] = routeData
            if not originRouteByKey[originKey] then
                originRouteByKey[originKey] = routeData
                originKeys[#originKeys + 1] = originKey
            end
            directPairs[originKey .. ">" .. destinationKey] = true
        end
    end

    for _, startKey in ipairs(originKeys) do
        local firstRoute = originRouteByKey[startKey]
        local queue = { { key = startKey, path = {} } }
        local queueHead = 1
        local visited = { [startKey] = true }
        while queueHead <= #queue do
            local current = queue[queueHead]
            queueHead = queueHead + 1
            for _, edge in ipairs(edgesByOrigin[current.key] or {}) do
                local destinationKey = endpointKey(edge.x, edge.z, edge.level)
                if not visited[destinationKey] then
                    visited[destinationKey] = true
                    local path = {}
                    for _, segment in ipairs(current.path) do
                        path[#path + 1] = segment
                    end
                    path[#path + 1] = edge
                    queue[#queue + 1] = { key = destinationKey, path = path }

                    if
                        #path > 1
                        and not directPairs[startKey .. ">" .. destinationKey]
                        and not generatedPairs[startKey .. ">" .. destinationKey]
                    then
                        generatedPairs[startKey .. ">" .. destinationKey] = true
                        local quests, started, achievements = {}, {}, {}
                        local seenQuests, seenStarted, seenAchievements = {}, {}, {}
                        local transitions = {}
                        local via = {}
                        for index, segment in ipairs(path) do
                            appendUnique(quests, seenQuests, segment.requiredQuests)
                            appendUnique(started, seenStarted, segment.requiredStartedQuests)
                            appendUnique(achievements, seenAchievements, segment.requiredAchievements)
                            if segment.requiredAchievement then
                                appendUnique(achievements, seenAchievements, { segment.requiredAchievement })
                            end
                            transitions[#transitions + 1] = routeTransition(segment)
                            if index < #path then via[#via + 1] = segment.destinationName end
                        end
                        local lastRoute = path[#path]
                        routes[#routes + 1] = route(
                            firstRoute.originName
                                .. " to "
                                .. lastRoute.destinationName
                                .. " via "
                                .. table.concat(via, " and "),
                            {
                                name = firstRoute.originName,
                                x = firstRoute.originX,
                                z = firstRoute.originZ,
                                level = firstRoute.originLevel,
                            },
                            {
                                name = lastRoute.destinationName,
                                x = lastRoute.x,
                                z = lastRoute.z,
                                level = lastRoute.level,
                            },
                            {
                                kind = firstRoute.kind,
                                family = family,
                                requiredQuests = quests,
                                requiredStartedQuests = started,
                                requiredAchievements = achievements,
                                transitions = transitions,
                                instruction = "Travel to " .. lastRoute.destinationName .. " via " .. table.concat(
                                    via,
                                    " and "
                                ),
                            }
                        )
                    end
                end
            end
        end
    end
end
return Network

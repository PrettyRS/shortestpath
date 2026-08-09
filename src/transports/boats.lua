local BoatRoutes = require("src/transports/boat_routes")
local Requirements = require("src/transports/requirements")

local Boats = {
    id = "boats",
    defaultTravelTime = 10,
    routes = BoatRoutes.routes,
    charterPorts = BoatRoutes.charterPorts,
}

local function isAvailable(routeData, options, completed, started, achievements)
    if routeData.family == "charter" and options.useCharterShips ~= true then
        return false
    end
    if routeData.family ~= "charter" and options.useBoatTransports == false then
        return false
    end
    local configured = options.availableBoatRoutes
    if type(configured) == "table" then
        return configured[routeData.name] == true
    end
    for _, questName in ipairs(routeData.requiredQuests or {}) do
        if not Requirements.Has(completed, questName) then return false end
    end
    for _, questName in ipairs(routeData.requiredStartedQuests or {}) do
        if not Requirements.Has(started, questName) then return false end
    end
    if routeData.requiredAchievement
        and not Requirements.Has(achievements, routeData.requiredAchievement) then
        return false
    end
    for _, achievementName in ipairs(routeData.requiredAchievements or {}) do
        if not Requirements.Has(achievements, achievementName) then return false end
    end
    return true
end

function Boats.IsEnabled(context)
    return context.options.useBoatTransports ~= false
        or context.options.useCharterShips == true
end

function Boats.GetSources(context)
    local routes = context.options.boatRoutes or Boats.routes
    local completed = Requirements.CompletedQuests(context.options)
    local started = Requirements.StartedQuests(context.options, completed)
    local achievements = Requirements.CompletedAchievements(context.options)
    local travelTime = (context.options.transportTimes or {})[Boats.id]
        or Boats.defaultTravelTime
    local sources = {}
    for _, routeData in ipairs(routes) do
        if isAvailable(routeData, context.options, completed, started, achievements) then
            sources[#sources + 1] = {
                originX = routeData.originX,
                originZ = routeData.originZ,
                originLevel = routeData.originLevel,
                x = routeData.x,
                z = routeData.z,
                level = routeData.level,
                cost = travelTime * math.max(1, #(routeData.transitions or {})),
                boatRoute = routeData,
                interactionRadius = routeData.interactionRadius,
                interactionTargetBlocked = routeData.interactionTargetBlocked,
                instructionRadius = routeData.instructionRadius or 6,
                featurelessWalkingRadius = routeData.featurelessWalkingRadius,
                landingX = routeData.landingX,
                landingZ = routeData.landingZ,
                transportTransitions = routeData.transitions,
                transport = {
                    id = Boats.id,
                    kind = routeData.kind,
                    name = routeData.name,
                    instruction = routeData.instruction,
                },
            }
        end
    end
    return sources
end

return Boats

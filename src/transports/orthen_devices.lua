local OrthenDevices = {
    id = "orthen_devices",
    defaultTravelTime = 1,
}

-- Client-world object coordinates from Mej's RuneScape map data. The Wiki's
-- rendered maps use display coordinates that do not match CoordGrid values.
OrthenDevices.destinations = {
    {
        name = "Base Camp",
        x = 5444,
        z = 2338,
        level = 0,
        -- The device occupies blocked tiles; this is its adjacent interaction
        -- and arrival tile in the same map feature.
        routeX = 5446,
        routeZ = 2337,
    },
    { name = "Crypt", x = 5316, z = 2410, level = 0 },
    {
        name = "Outpost",
        x = 5585,
        z = 2528,
        level = 0,
        -- Teleporting here places the player one tile north of the object.
        -- The adjacent western tile is in the map-feature raster and is used
        -- only to score the transport against nearby destinations.
        routeX = 5584,
        routeZ = 2529,
        landingX = 5585,
        landingZ = 2529,
        unlockVar = "arch_research_orthen_portals_1_completed",
    },
    {
        name = "Ritual Site",
        x = 1126,
        z = 204,
        level = 1,
        unlockVar = "arch_research_orthen_portals_2_completed",
    },
    {
        name = "Xolo City",
        x = 5655,
        z = 2157,
        level = 0,
        unlockVar = "arch_research_orthen_portals_3_completed",
    },
}

local function variableValue(varPlayers, name)
    local ok, value = pcall(function() return varPlayers[name].value end)
    if ok then return math.tointeger(value) end

    -- Some test/dev API builds expose generated config names in uppercase.
    ok, value = pcall(function() return varPlayers[name:upper()].value end)
    return ok and math.tointeger(value) or nil
end

function OrthenDevices.ReadUnlocks(varNamespaces)
    varNamespaces = varNamespaces or var
    if not varNamespaces or not varNamespaces.VarPlayer then
        return nil, "unavailable"
    end

    local unlocked = {
        ["Base Camp"] = true,
        ["Crypt"] = true,
    }
    local allAvailable = true
    for _, destination in ipairs(OrthenDevices.destinations) do
        if destination.unlockVar then
            local value = variableValue(varNamespaces.VarPlayer, destination.unlockVar)
            if value == nil then
                allAvailable = false
            elseif value > 0 then
                unlocked[destination.name] = true
            end
        end
    end
    return unlocked, allAvailable and "variables" or "partial"
end

function OrthenDevices.IsEnabled(context)
    return context.options.useOrthenDevices ~= false and context.directDistance > context.minimumTransportDistance
end

function OrthenDevices.GetSources(context)
    local options = context.options
    local unlocked = options.availableOrthenDevices
    if type(unlocked) ~= "table" then
        unlocked = OrthenDevices.ReadUnlocks()
    end
    if type(unlocked) ~= "table" then return {} end

    local destinations = options.orthenDeviceDestinations or OrthenDevices.destinations
    local available = {}
    for _, destination in ipairs(destinations) do
        if unlocked[destination.name] == true then
            available[#available + 1] = destination
        end
    end

    local travelTime = (options.transportTimes or {})[OrthenDevices.id] or OrthenDevices.defaultTravelTime
    local sources = {}
    for _, origin in ipairs(available) do
        for _, destination in ipairs(available) do
            if origin ~= destination then
                local originX = origin.routeX or origin.x
                local originZ = origin.routeZ or origin.z
                local destinationX = destination.routeX or destination.x
                local destinationZ = destination.routeZ or destination.z
                sources[#sources + 1] = {
                    originX = originX,
                    originZ = originZ,
                    originLevel = origin.level,
                    x = destinationX,
                    z = destinationZ,
                    level = destination.level,
                    landingX = destination.landingX,
                    landingZ = destination.landingZ,
                    cost = travelTime,
                    interactionRadius = 2,
                    interactionTargetBlocked = true,
                    instructionRadius = 6,
                    featurelessWalkingRadius = 32,
                    transport = {
                        id = OrthenDevices.id,
                        kind = "Orthen teleportation device",
                        name = origin.name .. " to " .. destination.name,
                        instruction = "Use the Orthen teleportation device to travel to " .. destination.name,
                    },
                }
            end
        end
    end
    return sources
end

return OrthenDevices

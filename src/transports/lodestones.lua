local Lodestones = {
    id = "lodestones",
    -- Route costs are walking-tile equivalents.
    defaultTravelTime = 1,
}

-- Coordinates are active lodestone object tiles from RuneScape Wiki map data.
Lodestones.destinations = {
    { name = "Al Kharid", x = 3296, z = 3184, level = 0, unlockBit = 2 },
    -- Verified arrival CoordGrid: 0,84,36,55,34.
    { name = "Anachronia", x = 5431, z = 2338, level = 0, unlockBit = 16 },
    { name = "Ardougne", x = 2633, z = 3348, level = 0, unlockBit = 3 },
    { name = "Ashdale", x = 2473, z = 2708, level = 0, unlockBit = 25 },
    { name = "Bandit Camp", x = 3213, z = 2954, level = 0, unlockBit = 0 },
    { name = "Burthorpe", x = 2898, z = 3544, level = 0, unlockBit = 4 },
    { name = "Canifis", x = 3516, z = 3515, level = 0, unlockBit = 18 },
    { name = "Catherby", x = 2810, z = 3449, level = 0, unlockBit = 5 },
    { name = "City of Um", x = 1083, z = 1768, level = 1, unlockBit = 27 },
    { name = "Draynor", x = 3104, z = 3298, level = 0, unlockBit = 6 },
    { name = "Eagles' Peak", x = 2365, z = 3479, level = 0, unlockBit = 19 },
    { name = "Edgeville", x = 3066, z = 3505, level = 0, unlockBit = 7 },
    { name = "Falador", x = 2966, z = 3403, level = 0, unlockBit = 8 },
    { name = "Fort Forinthry", x = 3298, z = 3528, level = 0, unlockBit = 14 },
    { name = "Fremennik Province", x = 2711, z = 3677, level = 0, unlockBit = 20 },
    { name = "Karamja", x = 2760, z = 3147, level = 0, unlockBit = 21 },
    { name = "Lumbridge", x = 3232, z = 3221, level = 0, unlockBit = 9 },
    { name = "Lunar Isle", x = 2084, z = 3914, level = 0, unlockBit = 1 },
    { name = "Menaphos", x = 3215, z = 2716, level = 0, unlockBit = 15 },
    { name = "Oo'glog", x = 2531, z = 2871, level = 0, unlockBit = 22 },
    { name = "Port Sarim", x = 3010, z = 3215, level = 0, unlockBit = 10 },
    { name = "Prifddinas", x = 2207, z = 3360, level = 1, unlockBit = 26 },
    { name = "Seers' Village", x = 2688, z = 3482, level = 0, unlockBit = 11 },
    { name = "Taverley", x = 2877, z = 3442, level = 0, unlockBit = 12 },
    { name = "Tirannwn", x = 2253, z = 3149, level = 0, unlockBit = 23 },
    { name = "Varrock", x = 3213, z = 3376, level = 0, unlockBit = 13 },
    { name = "Wendlewick", x = 3460, z = 1519, level = 0 },
    { name = "Wilderness Crater", x = 3142, z = 3635, level = 0, unlockBit = 24 },
    { name = "Yanille", x = 2528, z = 3094, level = 0, unlockBit = 17 },
}

local function variableValue(varPlayers, name)
    local ok, value = pcall(function() return varPlayers[name].value end)
    return ok and math.tointeger(value) or nil
end

function Lodestones.ReadUnlocks(varNamespaces)
    varNamespaces = varNamespaces or var
    if not varNamespaces or not varNamespaces.VarPlayer then
        return nil, "unavailable"
    end

    local primary = variableValue(varNamespaces.VarPlayer, "THAS_TELEPORT_HUBS_VAR1")
    local secondary = variableValue(varNamespaces.VarPlayer, "THAS_TELEPORT_HUBS_VAR2")
    local fort = variableValue(varNamespaces.VarPlayer, "PLAYER_FORT_LODESTONE")
    if primary == nil or secondary == nil or fort == nil then
        return nil, "not_ready"
    end

    local unlocked = {}
    for _, destination in ipairs(Lodestones.destinations) do
        local isUnlocked
        if destination.name == "Wendlewick" then
            isUnlocked = (secondary & 1) ~= 0
        elseif destination.unlockBit ~= nil then
            isUnlocked = (primary & (1 << destination.unlockBit)) ~= 0
        end
        if destination.name == "Fort Forinthry" then
            isUnlocked = isUnlocked and fort > 0
        end
        if isUnlocked then unlocked[destination.name] = true end
    end
    return unlocked, "variables"
end

function Lodestones.IsEnabled(context)
    return context.options.useLodestones ~= false
        and context.directDistance > context.minimumTransportDistance
end

function Lodestones.GetSources(context)
    local destinations = context.options.lodestones or Lodestones.destinations
    local unlocked = context.options.unlockedLodestones
    local configuredTimes = context.options.transportTimes or {}
    local travelTime = configuredTimes[Lodestones.id] or Lodestones.defaultTravelTime
    local homeSpriteID = (context.options.spellbookSprites or {})["Home Teleport"]
    local sources = {}
    for _, destination in ipairs(destinations) do
        if unlocked == nil or unlocked[destination.name] == true then
            sources[#sources + 1] = {
                x = destination.x,
                z = destination.z,
                level = destination.level,
                cost = travelTime,
                transport = {
                    id = Lodestones.id,
                    kind = "Lodestone teleport",
                    name = destination.name,
                    iconSpriteID = homeSpriteID,
                    instruction = "Use the " .. destination.name .. " lodestone",
                },
            }
        end
    end
    return sources
end

return Lodestones

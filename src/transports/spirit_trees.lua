local Requirements = require("src/transports/requirements")

local SpiritTrees = {
    id = "spirit_trees",
    defaultTravelTime = 1,
}

local MATURE_FARMING_SPIRIT_TREE_STATE = 20

SpiritTrees.destinations = {
    { name = "Tree Gnome Village", x = 2542, z = 3169, level = 0 },
    { name = "Tree Gnome Stronghold", x = 2462, z = 3444, level = 0 },
    { name = "Battlefield of Khazard", x = 2557, z = 3259, level = 0 },
    { name = "Grand Exchange", x = 3185, z = 3511, level = 0 },
    { name = "South Feldip Hills", x = 2416, z = 2851, level = 0 },
    {
        name = "Port Sarim",
        x = 3058, z = 3257, level = 0,
        farmingStateVar = "FARMING_SPIRIT_TREE_VARBIT_1",
    },
    {
        name = "Etceteria",
        x = 2613, z = 3855, level = 0,
        farmingStateVar = "FARMING_SPIRIT_TREE_VARBIT_2",
    },
    {
        name = "Brimhaven",
        x = 2800, z = 3203, level = 0,
        farmingStateVar = "FARMING_SPIRIT_TREE_VARBIT_3",
    },
    {
        name = "Poison Waste",
        x = 2338, z = 3109, level = 0,
        requiredQuest = "The Path of Glouphrie",
    },
    {
        name = "Prifddinas",
        x = 2275, z = 3371, level = 1,
        unlockVar = "ELFCITY_SPIRIT_TREE_UNLOCKED",
    },
    {
        name = "Manor Farm",
        x = 2661, z = 3383, level = 0,
        farmingStateVar = "FARMING_SPIRIT_TREE_VARBIT_4",
    },
}

local function hasCompleted(completed, questName)
    return Requirements.Has(completed, questName)
end

local function variableValue(varPlayers, name)
    local ok, value = pcall(function() return varPlayers[name].value end)
    return ok and math.tointeger(value) or nil
end

function SpiritTrees.ReadUnlocks(varNamespaces)
    varNamespaces = varNamespaces or var
    local varPlayers = varNamespaces and varNamespaces.VarPlayer
    if not varPlayers then return {} end
    local unlocked = {}
    for _, destination in ipairs(SpiritTrees.destinations) do
        local variable = destination.farmingStateVar or destination.unlockVar
        local value = variable and variableValue(varPlayers, variable) or nil
        local available = destination.farmingStateVar ~= nil
            and value == MATURE_FARMING_SPIRIT_TREE_STATE
            or destination.unlockVar ~= nil and value ~= nil and value > 0
        if available then
            unlocked[destination.name] = true
        end
    end
    unlocked["Player-owned house"] =
        (variableValue(varPlayers,
            "CONSTRUCTION_HOUSE_SPIRIT_TREE_MAPPED") or 0) > 0
    return unlocked
end

local function availableDestinations(options, completed)
    local configured = options.availableSpiritTrees
    local unlocks = type(configured) == "table"
        and configured or SpiritTrees.ReadUnlocks()
    local origins = {}
    local destinations = {}
    for _, destination in ipairs(
        options.spiritTreeDestinations or SpiritTrees.destinations) do
        local needsAvailability = destination.farmingStateVar ~= nil
            or destination.unlockVar ~= nil
        local unlocked = not needsAvailability
            or unlocks[destination.name] == true
        local available = unlocked
        if destination.requiredQuest then
            available = available
                and hasCompleted(completed, destination.requiredQuest)
        end
        if available then destinations[#destinations + 1] = destination end
        if available or (destination.name == "Prifddinas"
            and not destination.requiredQuest) then
            origins[#origins + 1] = destination
        end
    end

    -- House layouts are instanced, so consumers must supply its landing tile.
    local house = options.spiritTreeHouseDestination
    if unlocks["Player-owned house"] == true and type(house) == "table"
        and type(house.x) == "number" and type(house.z) == "number"
        and type(house.level) == "number" then
        destinations[#destinations + 1] = {
            name = "Player-owned house",
            x = house.x,
            z = house.z,
            level = house.level,
        }
        origins[#origins + 1] = destinations[#destinations]
    end
    return origins, destinations
end

local function transition(origin, destination)
    return {
        kind = "Spirit tree",
        name = origin.name .. " to " .. destination.name,
        instruction = "Travel through the spirit tree to " .. destination.name,
        originX = origin.x,
        originZ = origin.z,
        originLevel = origin.level,
        destinationX = destination.x,
        destinationZ = destination.z,
        destinationLevel = destination.level,
    }
end

function SpiritTrees.IsEnabled(context)
    return context.options.useSpiritTrees ~= false
        and context.directDistance > context.minimumTransportDistance
end

function SpiritTrees.GetSources(context)
    local options = context.options
    local completed = Requirements.CompletedQuests(options)
    if not hasCompleted(completed, "Tree Gnome Village") then return {} end

    local origins, destinations = availableDestinations(options, completed)
    local unrestricted = hasCompleted(completed, "The Path of Glouphrie")
    local strongholdHub = hasCompleted(completed, "The Grand Tree")
    local village
    for _, destination in ipairs(destinations) do
        if destination.name == "Tree Gnome Village" then
            village = destination
            break
        end
    end
    if not village then return {} end

    local travelTime = (options.transportTimes or {})[SpiritTrees.id]
        or SpiritTrees.defaultTravelTime
    local sources = {}
    for _, origin in ipairs(origins) do
        for _, destination in ipairs(destinations) do
            if origin ~= destination then
                local originIsHub = origin.name == "Tree Gnome Village"
                    or (strongholdHub
                        and origin.name == "Tree Gnome Stronghold")
                local destinationIsHub =
                    destination.name == "Tree Gnome Village"
                    or (strongholdHub
                        and destination.name == "Tree Gnome Stronghold")
                local transitions
                if unrestricted or originIsHub or destinationIsHub then
                    transitions = { transition(origin, destination) }
                else
                    transitions = {
                        transition(origin, village),
                        transition(village, destination),
                    }
                end
                sources[#sources + 1] = {
                    originX = origin.x,
                    originZ = origin.z,
                    originLevel = origin.level,
                    x = destination.x,
                    z = destination.z,
                    level = destination.level,
                    cost = travelTime * #transitions,
                    interactionRadius = 2,
                    instructionRadius = 6,
                    transportTransitions = transitions,
                    transport = {
                        id = SpiritTrees.id,
                        kind = "Spirit tree",
                        name = origin.name .. " to " .. destination.name,
                        instruction = transitions[1].instruction,
                    },
                }
            end
        end
    end
    return sources
end

return SpiritTrees

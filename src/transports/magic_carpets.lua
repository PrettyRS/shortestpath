local Requirements = require("src/transports/requirements")

local MagicCarpets = {
    id = "magic_carpets",
    defaultTravelTime = 1,
}

-- Client-world Rug merchant tiles from the RuneScape Wiki. Merchant tiles are
-- used because the scenery data omits the South Pollnivneach and Nardah rugs.
MagicCarpets.destinations = {
    { name = "Al Kharid", x = 3311, z = 3109, level = 0 },
    { name = "North Pollnivneach", x = 3350, z = 3001, level = 0 },
    { name = "South Pollnivneach", x = 3349, z = 2942, level = 0 },
    { name = "Nardah", x = 3401, z = 2918, level = 0 },
    { name = "Bedabin Camp", x = 3182, z = 3043, level = 0 },
    {
        name = "Uzer",
        x = 3467,
        z = 3110,
        level = 0,
        requiredQuest = "The Golem",
    },
    {
        name = "Monkey Colony",
        x = 3227,
        z = 2988,
        level = 0,
        requiredQuest = "Do No Evil",
        restrictedOrigin = true,
    },
    {
        name = "Menaphos",
        x = 3243,
        z = 2821,
        level = 0,
        requiredQuest = "Icthlarin's Little Helper",
    },
    {
        name = "Sophanem",
        x = 3309,
        z = 2822,
        level = 0,
        requiredQuest = "Icthlarin's Little Helper",
    },
}

local function available(destination, options, completed)
    local configured = options.availableMagicCarpetDestinations
    if type(configured) == "table" then
        return configured[destination.name] == true
    end
    return not destination.requiredQuest or Requirements.Has(completed, destination.requiredQuest)
end

local function monkeyDestinationAllowed(destination)
    return destination.name == "Al Kharid" or destination.name == "South Pollnivneach"
end

local function transition(origin, destination)
    return {
        kind = "Magic carpet",
        name = origin.name .. " to " .. destination.name,
        instruction = "Take the magic carpet to " .. destination.name,
        originX = origin.x,
        originZ = origin.z,
        originLevel = origin.level,
        destinationX = destination.x,
        destinationZ = destination.z,
        destinationLevel = destination.level,
        interactionRadius = 3,
        interactionTargetBlocked = true,
        instructionRadius = 6,
    }
end

function MagicCarpets.IsEnabled(context)
    return context.options.useMagicCarpets ~= false and context.directDistance > context.minimumTransportDistance
end

function MagicCarpets.GetSources(context)
    local options = context.options
    local completed = (context.requirements or Requirements).CompletedQuests(options)
    local destinations = options.magicCarpetDestinations or MagicCarpets.destinations
    local unlocked = {}
    for _, destination in ipairs(destinations) do
        if available(destination, options, completed) then
            unlocked[#unlocked + 1] = destination
        end
    end

    local southPollnivneach
    local alKharid
    for _, destination in ipairs(unlocked) do
        if destination.name == "South Pollnivneach" then
            southPollnivneach = destination
        elseif destination.name == "Al Kharid" then
            alKharid = destination
        end
    end

    local travelTime = (options.transportTimes or {})[MagicCarpets.id] or MagicCarpets.defaultTravelTime
    local sources = {}
    for _, origin in ipairs(unlocked) do
        for _, destination in ipairs(unlocked) do
            if origin ~= destination then
                local transitions
                local routeName = origin.name .. " to " .. destination.name
                if not origin.restrictedOrigin or monkeyDestinationAllowed(destination) then
                    transitions = { transition(origin, destination) }
                else
                    -- The Monkey Colony merchant only flies to Al Kharid and
                    -- South Pollnivneach. Model the onward carpet explicitly so
                    -- the latter can act as a transfer station during planning.
                    local transfer = southPollnivneach or alKharid
                    if transfer and transfer ~= destination then
                        transitions = {
                            transition(origin, transfer),
                            transition(transfer, destination),
                        }
                        routeName = routeName .. " via " .. transfer.name
                    end
                end
                if transitions then
                    sources[#sources + 1] = {
                        originX = origin.x,
                        originZ = origin.z,
                        originLevel = origin.level,
                        x = destination.x,
                        z = destination.z,
                        level = destination.level,
                        cost = travelTime * #transitions,
                        interactionRadius = 3,
                        interactionTargetBlocked = true,
                        instructionRadius = 6,
                        transportTransitions = transitions,
                        transport = {
                            id = MagicCarpets.id,
                            kind = "Magic carpet",
                            name = routeName,
                            instruction = transitions[1].instruction,
                        },
                    }
                end
            end
        end
    end
    return sources
end

return MagicCarpets

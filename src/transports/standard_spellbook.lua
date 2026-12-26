local SpellbookScanner = require("src/transports/spellbook_scanner")
local Requirements = require("src/transports/requirements")

local StandardSpellbook = {
    id = "standard_spellbook",
    defaultTravelTime = 1,
}

local maxGuildDestinations = {
    garden = { x = 2276, z = 3327, level = 1 },
    tower = { x = 2276, z = 3313, level = 1 },
}

-- Availability is deliberately supplied separately: unknown teleports must
-- never become route sources. Home Teleport belongs to the lodestone provider.
-- House and Anachronia teleports are omitted because their landing tile varies.
StandardSpellbook.destinations = {
    { name = "South Feldip Hills Teleport", x = 2413, z = 2847, level = 0 },
    { name = "Taverley Teleport", x = 2912, z = 3423, level = 0 },
    { name = "Varrock Teleport", x = 3211, z = 3434, level = 0 },
    {
        name = "Wendlewick Teleport",
        x = 3482,
        z = 1554,
        level = 0,
        instruction = "Cast Wendlewick Teleport to Wendlewick town square",
    },
    {
        name = "Wendlewick Teleport (Marigold Farm)",
        x = 3562,
        z = 1488,
        level = 0,
        spellName = "Wendlewick Teleport",
        requiredQuest = "Wiz Kid",
        instruction = "Cast Wendlewick Teleport to Marigold Farm",
    },
    { name = "Lumbridge Teleport", x = 3219, z = 3248, level = 0 },
    { name = "Falador Teleport", x = 2965, z = 3379, level = 0 },
    { name = "Camelot Teleport", x = 2759, z = 3478, level = 0 },
    { name = "Ardougne Teleport", x = 2660, z = 3303, level = 0 },
    { name = "Watchtower Teleport", x = 2547, z = 3115, level = 2 },
    { name = "Trollheim Teleport", x = 2880, z = 3669, level = 0 },
    { name = "Ape Atoll Teleport", x = 2798, z = 2799, level = 1 },
    { name = "God Wars Dungeon Teleport", x = 2908, z = 3714, level = 0 },
    { name = "Mazcab Teleport", x = 4317, z = 819, level = 0 },
    { name = "North-western Anachronia Teleport", x = 3780, z = 4414, level = 0 },
    { name = "Eastern Anachronia Teleport", x = 4064, z = 4251, level = 0 },
    { name = "Northern Lost Grove Teleport", x = 1980, z = 3229, level = 0 },
    { name = "War's Retreat Teleport", x = 3294, z = 10127, level = 0 },
    { name = "Manor Farm Teleport", x = 2671, z = 3376, level = 0 },
    { name = "Kandarin Monastery Teleport", x = 2606, z = 3219, level = 0 },
    { name = "Skeletal Horror Teleport", x = 3362, z = 3503, level = 0 },
    { name = "Max Guild Teleport", x = 2276, z = 3327, level = 1 },
}

local function maxGuildToggle(options, varNamespaces)
    if options.maxGuildTeleportToggle ~= nil then
        return math.tointeger(options.maxGuildTeleportToggle)
    end
    varNamespaces = varNamespaces or var
    local ok, value = pcall(
        function()
            return varNamespaces.VarPlayer.ELFCITY_MAX_GUILD_TELE_TOGGLE.value
        end
    )
    return ok and math.tointeger(value) or nil
end

function StandardSpellbook.ResolveDestination(destination, options, varNamespaces)
    if destination.name ~= "Max Guild Teleport" then return destination end
    local selected = maxGuildToggle(options or {}, varNamespaces) == 1 and maxGuildDestinations.tower
        or maxGuildDestinations.garden
    return {
        name = destination.name,
        x = selected.x,
        z = selected.z,
        level = selected.level,
    }
end

function StandardSpellbook.IsEnabled(context)
    return context.options.useSpellbookTeleports == true
        and type(context.options.availableSpellbookTeleports) == "table"
        and context.directDistance > context.minimumTransportDistance
end

function StandardSpellbook.GetSources(context)
    local available = context.options.availableSpellbookTeleports or {}
    local sprites = context.options.spellbookSprites or {}
    local destinations = context.options.standardSpellbookTeleports or StandardSpellbook.destinations
    local travelTime = (context.options.transportTimes or {})[StandardSpellbook.id]
        or StandardSpellbook.defaultTravelTime
    local sources = {}
    local completed
    local requirements = context.requirements or Requirements
    for _, destination in ipairs(destinations) do
        local spellName = destination.spellName or destination.name
        local castable = available[spellName] == true
        if castable and destination.requiredQuest then
            completed = completed or requirements.CompletedQuests(context.options)
            castable = Requirements.Has(completed, destination.requiredQuest)
        end
        if castable then
            destination = StandardSpellbook.ResolveDestination(destination, context.options)
            sources[#sources + 1] = {
                x = destination.x,
                z = destination.z,
                level = destination.level,
                cost = travelTime,
                transport = {
                    id = StandardSpellbook.id,
                    kind = "Standard spellbook teleport",
                    name = destination.name,
                    iconSpriteID = sprites[spellName],
                    instruction = destination.instruction or ("Cast " .. destination.name),
                },
            }
        end
    end
    return sources
end

function StandardSpellbook.ReadCastable(interfaces, ids)
    return SpellbookScanner.ReadCastable(StandardSpellbook.destinations, interfaces, ids)
end

return StandardSpellbook

local LunarSpellbook = {
    id = "lunar_spellbook",
    defaultTravelTime = 1,
}

LunarSpellbook.destinations = {
    { name = "Moonclan Teleport", x = 2113, z = 3917, level = 0 },
    { name = "Ourania Teleport", x = 2468, z = 3246, level = 0 },
    { name = "South Falador Teleport", x = 3052, z = 3304, level = 0 },
    { name = "Waterbirth Teleport", x = 2546, z = 3757, level = 0 },
    { name = "Barbarian Teleport", x = 2544, z = 3572, level = 0 },
    { name = "North Ardougne Teleport", x = 2672, z = 3375, level = 0 },
    { name = "Khazard Teleport", x = 2637, z = 3166, level = 0 },
    { name = "Western Kharazi Jungle Teleport", x = 2802, z = 2916, level = 0 },
    { name = "Mountain Camp Teleport", x = 2785, z = 3664, level = 0 },
    { name = "Fishing Guild Teleport", x = 2610, z = 3389, level = 0 },
    { name = "Catherby Teleport", x = 2800, z = 3448, level = 0 },
    { name = "Ice Plateau Teleport", x = 2973, z = 3939, level = 0 },
    { name = "Trollheim Farm Teleport", x = 2817, z = 3676, level = 0 },
}

function LunarSpellbook.IsEnabled(context)
    return context.options.useSpellbookTeleports == true
        and type(context.options.availableSpellbookTeleports) == "table"
        and context.directDistance > context.minimumTransportDistance
end

function LunarSpellbook.GetSources(context)
    local available = context.options.availableSpellbookTeleports or {}
    local sprites = context.options.spellbookSprites or {}
    local destinations = context.options.lunarSpellbookTeleports
        or LunarSpellbook.destinations
    local travelTime = (context.options.transportTimes or {})[LunarSpellbook.id]
        or LunarSpellbook.defaultTravelTime
    local sources = {}
    for _, destination in ipairs(destinations) do
        local spellName = destination.spellName or destination.name
        if available[spellName] == true then
            sources[#sources + 1] = {
                x = destination.x,
                z = destination.z,
                level = destination.level,
                cost = travelTime,
                transport = {
                    id = LunarSpellbook.id,
                    kind = "Lunar spellbook teleport",
                    name = destination.name,
                    iconSpriteID = sprites[spellName],
                    instruction = "Cast " .. destination.name,
                },
            }
        end
    end
    return sources
end

return LunarSpellbook

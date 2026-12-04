local AncientSpellbook = {
    id = "ancient_spellbook",
    defaultTravelTime = 1,
}

AncientSpellbook.destinations = {
    { name = "Paddewwa Teleport", x = 3098, z = 9882, level = 0 },
    { name = "Senntisten Teleport", x = 3321, z = 3335, level = 0 },
    { name = "Kharyrll Teleport", x = 3492, z = 3471, level = 0 },
    { name = "Lassar Teleport", x = 3006, z = 3471, level = 0 },
    { name = "Dareeyak Teleport", x = 2968, z = 3696, level = 0 },
    { name = "Carrallangar Teleport", x = 3155, z = 3667, level = 0 },
    { name = "Annakarl Teleport", x = 3288, z = 3886, level = 0 },
    { name = "Ghorrock Teleport", x = 2977, z = 3873, level = 0 },
}

function AncientSpellbook.IsEnabled(context)
    return context.options.useSpellbookTeleports == true
        and type(context.options.availableSpellbookTeleports) == "table"
        and context.directDistance > context.minimumTransportDistance
end

function AncientSpellbook.GetSources(context)
    local available = context.options.availableSpellbookTeleports or {}
    local sprites = context.options.spellbookSprites or {}
    local destinations = context.options.ancientSpellbookTeleports
        or AncientSpellbook.destinations
    local travelTime = (context.options.transportTimes or {})[AncientSpellbook.id]
        or AncientSpellbook.defaultTravelTime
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
                    id = AncientSpellbook.id,
                    kind = "Ancient Magicks teleport",
                    name = destination.name,
                    iconSpriteID = sprites[spellName],
                    instruction = "Cast " .. destination.name,
                },
            }
        end
    end
    return sources
end

return AncientSpellbook

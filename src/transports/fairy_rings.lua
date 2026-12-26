local Requirements = require("src/transports/requirements")

local FairyRings = {
    id = "fairy_rings",
    defaultTravelTime = 1,
}

FairyRings.destinations = {
    { code = "AIP", name = "Zanaris", x = 2412, z = 4434, level = 0, localOriginOnly = true },
    { code = "AIQ", name = "Mudskipper Point", x = 2996, z = 3114, level = 0 },
    {
        code = "AJQ",
        name = "Dorgesh-Kaan dark cave",
        x = 2735,
        z = 5221,
        level = 0,
        requiredQuest = "Death to the Dorgeshuun",
    },
    { code = "AJR", name = "Fremennik Slayer Dungeon", x = 2780, z = 3613, level = 0 },
    { code = "AKQ", name = "Piscatoris Hunter area", x = 2319, z = 3619, level = 0 },
    { code = "AKS", name = "Feldip Hunter area", x = 2571, z = 2956, level = 0 },
    {
        code = "ALP",
        name = "Gu'Tanoth",
        x = 2468,
        z = 4189,
        level = 0,
        partialQuest = "A Fairy Tale III - Battle at Ork's Rift",
    },
    { code = "ALQ", name = "Haunted Woods", x = 3597, z = 3495, level = 0 },
    { code = "ALS", name = "McGrubor's Wood", x = 2644, z = 3495, level = 0 },
    { code = "BIP", name = "Polypore Dungeon", x = 3410, z = 3324, level = 0 },
    { code = "BIQ", name = "Kalphite Hive", x = 3251, z = 3095, level = 0 },
    { code = "BJP", name = "Fort Forinthry", x = 3347, z = 3540, level = 0, requiresUnlock = true },
    { code = "BJQ", name = "Ancient Cavern", x = 9, z = 158, level = 0, requiresUnlock = true },
    { code = "BJR", name = "Fisher Realm", x = 2650, z = 4730, level = 0, requiredQuest = "Holy Grail" },
    { code = "BJS", name = "The Lost Grove", x = 1935, z = 3139, level = 0, requiresUnlock = true },
    { code = "BKP", name = "Castle Wars", x = 2385, z = 3035, level = 0 },
    { code = "BKR", name = "Mort Myre Swamp", x = 3469, z = 3431, level = 0 },
    -- Havenhythe is copied from 4303,3202 into this source-world zone.
    {
        code = "BKS",
        name = "Havenhythe",
        x = 3599,
        z = 1410,
        level = 0,
        requiredQuest = "Visions of Havenhythe",
    },
    { code = "BLP", name = "TzHaar City", x = 4622, z = 5147, level = 0 },
    { code = "BLR", name = "Legends' Guild", x = 2740, z = 3351, level = 0 },
    {
        code = "CIP",
        name = "Miscellania",
        x = 2513,
        z = 3884,
        level = 0,
        requiredQuest = "The Fremennik Trials",
    },
    { code = "CIQ", name = "Yanille", x = 2528, z = 3127, level = 0 },
    { code = "CJR", name = "Sinclair Mansion east", x = 2705, z = 3576, level = 0 },
    { code = "CJS", name = "Kharazi Jungle", x = 2901, z = 2930, level = 0, requiresUnlock = true },
    { code = "CKQ", name = "Menaphos", x = 3086, z = 2704, level = 0, requiredQuest = "The Jack of Spades" },
    { code = "CKR", name = "Tai Bwo Wannai", x = 2801, z = 3003, level = 0 },
    { code = "CKS", name = "Canifis", x = 3447, z = 3470, level = 0 },
    {
        code = "CLR",
        name = "Ape Atoll",
        x = 2735,
        z = 2742,
        level = 0,
        partialQuest = "A Fairy Tale III - Battle at Ork's Rift",
    },
    { code = "CLS", name = "Jungle spiders", x = 2682, z = 3081, level = 0 },
    {
        code = "DIP",
        name = "Mos Le'Harmless",
        x = 3763,
        z = 2930,
        level = 0,
        partialQuest = "A Fairy Tale III - Battle at Ork's Rift",
    },
    { code = "DIS", name = "Wizards' Tower", x = 3092, z = 3137, level = 0 },
    { code = "DJP", name = "Tower of Life", x = 2658, z = 3230, level = 0 },
    { code = "DJR", name = "Sinclair Mansion west", x = 2676, z = 3587, level = 0 },
    { code = "DJS", name = "Prifddinas", x = 2130, z = 3369, level = 1, requiredQuest = "Plague's End" },
    { code = "DKP", name = "Musa Point", x = 2900, z = 3111, level = 0 },
    {
        code = "DKQ",
        name = "Glacor Cave",
        x = 4183,
        z = 5726,
        level = 0,
        requiredQuest = "Ritual of the Mahjarrat",
    },
    { code = "DKR", name = "Edgeville", x = 3129, z = 3496, level = 0 },
    { code = "DKS", name = "Snowy Hunter area", x = 2744, z = 3719, level = 0 },
    -- Amberfell is copied from 4446,3393 into this source-world zone.
    -- Routing and collision data use the source coordinate.
    { code = "DLP", name = "Amberfell", x = 3742, z = 1601, level = 0, partialQuest = "Secrets of Amberfell" },
    { code = "DLQ", name = "Nardah", x = 3423, z = 3016, level = 0 },
    {
        code = "DLS",
        name = "Myreque Hideout",
        x = 3501,
        z = 9821,
        level = 3,
        requiredQuest = "In Search of the Myreque",
    },
    { code = "AIR", name = "Witchaven island", x = 2700, z = 3247, level = 0, localOriginOnly = true },
    {
        code = "AIS",
        name = "Naragi",
        x = 2030,
        z = 5982,
        level = 0,
        requiredQuest = "The World Wakes",
        localOriginOnly = true,
    },
    { code = "AJS", name = "Penguin island", x = 2500, z = 3896, level = 0, localOriginOnly = true },
    { code = "ALR", name = "Abyss", x = 3059, z = 4875, level = 0, localOriginOnly = true },
    {
        code = "BIR",
        name = "Sparse Plane",
        x = 2455,
        z = 4396,
        level = 0,
        partialQuest = "A Fairy Tale III - Battle at Ork's Rift",
        localOriginOnly = true,
    },
    { code = "BIS", name = "Ardougne Zoo", x = 2635, z = 3266, level = 0, localOriginOnly = true },
    { code = "BKQ", name = "Enchanted Valley", x = 3041, z = 4532, level = 0, localOriginOnly = true },
    {
        code = "BLQ",
        name = "Yu'biusk",
        x = 2229,
        z = 4244,
        level = 0,
        requiredQuest = "Land of the Goblins",
        localOriginOnly = true,
    },
    { code = "CIS", name = "ScapeRune", x = 3419, z = 4772, level = 0, localOriginOnly = true },
    { code = "CKP", name = "Cosmic Entity's plane", x = 2075, z = 4848, level = 0, localOriginOnly = true },
    { code = "CLP", name = "Draynor island", x = 3082, z = 3206, level = 0, localOriginOnly = true },
    { code = "DIR", name = "Gorak Plane", x = 3038, z = 5348, level = 0, localOriginOnly = true },
    { code = "DLR", name = "Poison Waste", x = 2213, z = 3099, level = 0, localOriginOnly = true },
}

local function hasNetworkAccess(options, states)
    if type(options.fairyRingAccess) == "boolean" then
        return options.fairyRingAccess
    end
    if Requirements.QuestIs(states, "A Fairy Tale III - Battle at Ork's Rift", "completed") then
        return true
    end
    if options.hasFairyRingStaff == false then
        return false
    end
    if Requirements.QuestIs(states, "A Fairy Tale II - Cure a Queen", "started") then
        return true
    end
    return false
end

local function isAvailable(destination, options, states)
    local configured = options.availableFairyRings
    if
        type(configured) == "table"
        and (configured[destination.code] == false or configured[destination.name] == false)
    then
        return false
    end
    if destination.requiredQuest and not Requirements.QuestIs(states, destination.requiredQuest, "completed") then
        return false
    end
    if destination.partialQuest and not Requirements.QuestIs(states, destination.partialQuest, "started") then
        return type(configured) == "table"
            and (configured[destination.code] == true or configured[destination.name] == true)
    end
    if destination.requiresUnlock then
        return type(configured) == "table"
            and (configured[destination.code] == true or configured[destination.name] == true)
    end
    return true
end

function FairyRings.IsEnabled(context)
    return context.options.useFairyRings ~= false
end

function FairyRings.GetSources(context)
    local options = context.options
    local states = (context.requirements or Requirements).QuestStates(options)
    if not hasNetworkAccess(options, states) then return {} end
    local excludedOrigins = options.excludedFairyRingOrigins or {}
    local excludedDestinations = options.excludedFairyRingDestinations or {}
    local start = context.start

    local origins = {}
    local destinations = {}
    for _, destination in ipairs(options.fairyRingDestinations or FairyRings.destinations) do
        if isAvailable(destination, options, states) then
            destinations[#destinations + 1] = destination
            local playerIsNearby = start
                and start.level == destination.level
                and math.max(math.abs(start.x - destination.x), math.abs(start.z - destination.z)) <= 24
            if
                (destination.localOriginOnly ~= true or playerIsNearby)
                and excludedOrigins[destination.code] ~= true
            then
                origins[#origins + 1] = destination
            end
        end
    end
    local house = options.fairyRingHouseDestination
    if
        type(house) == "table"
        and type(house.x) == "number"
        and type(house.z) == "number"
        and type(house.level) == "number"
    then
        destinations[#destinations + 1] = {
            code = "AKP",
            name = "Player-owned house",
            x = house.x,
            z = house.z,
            level = house.level,
        }
        origins[#origins + 1] = destinations[#destinations]
    end

    local travelTime = (options.transportTimes or {})[FairyRings.id] or FairyRings.defaultTravelTime
    local sources = {}
    for _, origin in ipairs(origins) do
        for _, destination in ipairs(destinations) do
            if origin ~= destination and excludedDestinations[destination.code] ~= true then
                local instruction = "Use fairy ring " .. destination.code .. " to travel to " .. destination.name
                sources[#sources + 1] = {
                    originX = origin.x,
                    originZ = origin.z,
                    originLevel = origin.level,
                    x = destination.x,
                    z = destination.z,
                    level = destination.level,
                    cost = travelTime,
                    interactionRadius = 2,
                    interactionTargetBlocked = true,
                    instructionRadius = 6,
                    featurelessWalkingRadius = 16,
                    transport = {
                        id = FairyRings.id,
                        kind = "Fairy ring",
                        name = origin.code .. " to " .. destination.code,
                        instruction = instruction,
                        originCode = origin.code,
                        destinationCode = destination.code,
                    },
                }
            end
        end
    end
    return sources
end

return FairyRings

-- Current RS3 item pages, pinned by revision. Coordinates are source-world tiles:
-- wiki y -> z, and map/plane pastes inverted against worldmap_pastes.json
-- (2026-10-12-a). This is offline data; no live API is read when loaded.
local families = {}

local function source(title, revision)
    local slug = title:gsub(" ", "_"):gsub("'", "%%27")
    return "https://runescape.wiki/w/" .. slug .. "?oldid=" .. revision
end

local function id(title)
    return title:lower():gsub("'", ""):gsub("[^a-z0-9]+", "_"):gsub("^_", ""):gsub("_$", "")
end

local function destination(name, x, z, level, action, requirements)
    local value = { id = id(name), name = name, x = x, z = z, level = level, action = action or "Use" }
    for key, entry in pairs(requirements or {}) do
        value[key] = entry
    end
    return value
end

local function family(stableID, label, itemIDs, members, specialised, title, revision, destinations, requirements)
    local value = {
        id = stableID,
        label = label,
        itemIDs = itemIDs,
        members = members,
        specialised = specialised,
        equippedOnly = false,
        source = source(title, revision),
        destinations = destinations,
    }
    for key, entry in pairs(requirements or {}) do
        value[key] = entry
    end
    families[#families + 1] = value
end

local quest = function(name) return { requiredQuests = { name } } end

-- Ordinary jewellery, in the fixed Passage of the Abyss selector order.
-- Compacted jewellery is deliberately omitted: the same object ID can outlive
-- its charges (unknownCharges). Uncharged 1704/2572/11113/11126 are excluded.
-- Trimmed glory's positive-charge IDs come from Amulet of glory (t), rev 37240990.
family(
    "amulet_of_glory",
    "Amulet of glory",
    { 1706, 1708, 1710, 1712, 10360, 10358, 10356, 10354 },
    true,
    false,
    "Amulet of glory",
    37239595,
    {
        destination("Edgeville", 3087, 3496, 0),
        destination("Karamja", 2918, 3176, 0),
        destination("Draynor", 3080, 3250, 0),
        destination("Al Kharid", 3305, 3123, 0),
    }
)
family("combat_bracelet", "Combat bracelet", { 11124, 11122, 11120, 11118 }, true, false, "Combat bracelet", 37241097, {
    destination("Warriors' Guild", 2880, 3542, 0),
    destination("Champions' Guild", 3191, 3365, 0),
    destination("Edgeville Monastery", 3052, 3488, 0),
    destination("Ranging Guild", 2655, 3441, 0),
})
family("delvers_anklet", "Delver's anklet", { 59238, 59241 }, true, false, "Delver's anklet", 37264392, {
    destination("Fremennik Slayer Dungeon", 2729, 10021, 0),
})
family(
    "dig_site_pendant",
    "Dig Site pendant",
    { 11190, 11191, 11192, 11193, 11194 },
    true,
    false,
    "Dig Site pendant",
    37241246,
    {
        destination("Dig site", 3358, 3396, 0),
        destination("Senntisten Temple", 3378, 3444, 0),
        destination("Exam Centre", 3362, 3345, 0),
    },
    quest("The Dig Site")
)
family("enlightened_amulet", "Enlightened amulet", { 39385, 39387 }, true, false, "Enlightened amulet", 37256192, {
    destination("Lumbridge Swamp", 3216, 3180, 0),
    destination("Graveyard of Shadows", 3232, 3657, 0),
    destination("Desert bandit camp", 3168, 2993, 0),
})
-- Morvran requires a separately purchased teleport upgrade (unknownUnlock).
family(
    "ferocious_ring",
    "Ferocious ring",
    { 15402, 15401, 15400, 15399, 15398 },
    true,
    false,
    "Ferocious ring",
    37244572,
    {
        destination("Kuradal", 1738, 5312, 1),
    }
)
-- Burgh de Rott requires the undocumented-to-client Temple Trekking companion
-- level total (unknownUnlock); all other gated destinations are explicit.
family(
    "games_necklace",
    "Games necklace",
    { 3867, 3865, 3863, 3861, 3859, 3857, 3855, 3853 },
    false,
    false,
    "Games necklace",
    37239588,
    {
        destination("Troll Invasion", 2877, 3560, 0),
        destination("Barbarian Outpost", 2520, 3571, 0, nil, { members = true }),
        destination("Gamers' Grotto", 2967, 9678, 0),
        destination("Agoroth", 3860, 6827, 0, nil, quest("A Shadow over Ashdale")),
        destination("Tears of Guthix", 3250, 9517, 2, nil, { members = true, requiredQuests = { "Tears of Guthix" } }),
    }
)
family(
    "ring_of_duelling",
    "Ring of duelling",
    { 2566, 2564, 2562, 2560, 2558, 2556, 2554, 2552 },
    true,
    false,
    "Ring of duelling",
    37239843,
    {
        destination("Castle Wars", 2442, 3089, 0),
        destination("Warforge", 2413, 2847, 0),
        destination("Fist of Guthix", 1694, 5601, 0),
    }
)
-- Camelot needs Knight Waves training unlock (unknownUnlock), not merely quests.
family("ring_of_respawn", "Ring of respawn", { 39364, 39366 }, true, false, "Ring of respawn", 37256184, {
    destination("Lumbridge", 3223, 3222, 0),
    destination("Falador", 2971, 3340, 0, nil, quest("Recruitment Drive")),
    destination("Burthorpe", 2890, 3539, 0),
})
family(
    "ring_of_slaying",
    "Ring of slaying",
    { 13288, 13287, 13286, 13285, 13284, 13283, 13282, 13281 },
    true,
    false,
    "Ring of slaying",
    37243073,
    {
        destination("Sumona", 3360, 2993, 0),
        destination("Slayer Tower", 3420, 3525, 0),
        destination("Fremennik Slayer Dungeon", 2792, 3615, 0),
    }
)
-- Luck-ring Miscellania teleports land in the upstairs throne room (plane 1),
-- not on the surface beneath it: https://runescape.wiki/w/Miscellania_Castle
family("ring_of_wealth", "Ring of Wealth", { 20653, 20655, 20657, 20659 }, true, false, "Ring of Wealth", 37239938, {
    destination("Grand Exchange", 3162, 3464, 0),
    destination("Miscellania", 2508, 3861, 1, nil, quest("Throne of Miscellania")),
})
family("skills_necklace", "Skills necklace", { 11111, 11109, 11107, 11105 }, true, false, "Skills necklace", 37241104, {
    destination("Fishing Guild", 2615, 3385, 0),
    destination("Mining Guild", 3016, 3338, 0),
    destination("Crafting Guild", 2933, 3290, 0),
    destination("Cooking Guild", 3143, 3442, 0),
    destination("Invention Guild", 2997, 3437, 0),
    destination("Farming Guild", 2646, 3355, 0),
})
family("travellers_necklace", "Traveller's necklace", { 39370, 39372 }, true, false, "Traveller's necklace", 37256186, {
    destination("Wizards' Tower", 3101, 3180, 0),
    destination("Outpost", 2444, 3348, 0),
    destination("Uzer", 3421, 3141, 0),
})

-- Treasure-trail scrolls are single-use, members, and read. Lighthouse has
-- no traversable landing at (2508,3634,0), missingRoutingData (rev 37257383).
-- IDs 19480/19475 are Fort Forinthry/Pollnivneach, not historical names.
local scrolls = {
    { "Bandit Camp", 19476, 3172, 2983, 37245744 },
    { "Clocktower", 41803, 2593, 3254, 37257382 },
    { "Fort Forinthry", 19480, 3302, 3550, 37245742 },
    { "Grand Exchange", 41801, 3160, 3456, 37257380 },
    { "Gu'Tanoth", 41802, 2523, 3063, 37257381 },
    { "Miscellania", 19477, 2513, 3860, 37245741, quest("The Fremennik Trials") },
    { "Phoenix Lair", 19478, 2292, 3620, 37245747 },
    { "Pollnivneach", 19475, 3361, 2970, 37245746 },
    { "Tai Bwo Wannai", 19479, 2805, 3086, 37245749 },
}
for _, row in ipairs(scrolls) do
    local title = row[1] .. " Teleport"
    family(id(title), title, { row[2] }, true, false, title, row[5], {
        destination(row[1], row[3], row[4], 0, "Read", row[6]),
    })
end

-- One-use tablet candidates from the nav template and Magic tablet#Teleportation.
-- Acquisition/creation levels, quest rewards and reputation are not use gates.
-- The named original item page anchors each row; map conversions are already
-- resolved here, so no client-side map/plane transform or HTTP is required.
local tablets = {
    -- Standard Varrock/Camelot/Watchtower destination toggles are unobserved
    -- (unknownConfiguration); ordinary house address is dynamicDestination.
    { "Lumbridge teleport", "Lumbridge teleport (item)", 8008, 3219, 3248, 0, 37243368, "Lumbridge" },
    { "Falador teleport", "Falador teleport (item)", 8009, 2965, 3379, 0, 37240485, "Falador" },
    {
        "Ardougne teleport",
        "Ardougne teleport (item)",
        8011,
        2660,
        3303,
        0,
        37240007,
        "East Ardougne",
        quest("Plague City"),
    },
    {
        "God wars teleport",
        "God wars teleport",
        31665,
        2908,
        3714,
        0,
        37250770,
        "God Wars Dungeon",
        quest("The Mighty Fall"),
    },
    -- Mazcab codex purchase/read is not exposed (unknownUnlock).
    -- Chipped tablets are created after Evil Dave's Big Day Out; a charged,
    -- untradeable copy proves that one-off creation prerequisite.
    { "Chipped Varrock teleport", "'Chipped' Varrock teleport", 42605, 3254, 3449, 0, 37224336, "Varrock Museum" },
    { "Chipped Lumbridge teleport", "'Chipped' Lumbridge teleport", 42606, 3168, 3199, 0, 37224335, "Lumbridge Swamp" },
    {
        "Chipped Falador teleport",
        "'Chipped' Falador teleport",
        42607,
        3007,
        3318,
        0,
        37224334,
        "Falador southern gate",
    },
    { "Chipped Camelot teleport", "'Chipped' Camelot teleport", 42608, 2796, 3419, 0, 37224333, "Catherby docks" },
    { "Chipped Ardougne teleport", "'Chipped' Ardougne teleport", 42609, 2537, 3308, 0, 37224332, "West Ardougne" },
    { "Chipped Watchtower teleport", "'Chipped' Watchtower teleport", 42610, 2444, 3178, 0, 37224337, "Observatory" },
    -- Ancient tablets require Desert Treasure to use, not the Magic level used
    -- to create them. The Ice Plateau wilderness destination is unrelated.
    {
        "Paddewwa teleport",
        "Paddewwa teleport (item)",
        38463,
        3097,
        9884,
        0,
        37241957,
        "Edgeville Dungeon",
        quest("Desert Treasure"),
    },
    {
        "Senntisten teleport",
        "Senntisten teleport (item)",
        38464,
        3377,
        3402,
        0,
        37255771,
        "Exam Centre",
        quest("Desert Treasure"),
    },
    {
        "Kharyrll teleport",
        "Kharyrll teleport (item)",
        38465,
        3499,
        3482,
        0,
        37244522,
        "Canifis",
        quest("Desert Treasure"),
    },
    {
        "Lassar teleport",
        "Lassar teleport (item)",
        38466,
        3006,
        3472,
        0,
        37255772,
        "Ice Mountain",
        quest("Desert Treasure"),
    },
    {
        "Dareeyak teleport",
        "Dareeyak teleport (item)",
        38467,
        2967,
        3696,
        0,
        37241954,
        "Dareeyak",
        quest("Desert Treasure"),
    },
    {
        "Carrallangar teleport",
        "Carrallangar teleport (item)",
        38468,
        3220,
        3667,
        0,
        37255773,
        "Graveyard of Shadows",
        quest("Desert Treasure"),
    },
    {
        "Annakarl teleport",
        "Annakarl teleport (item)",
        38469,
        3289,
        3884,
        0,
        37249280,
        "Demonic Ruins",
        quest("Desert Treasure"),
    },
    {
        "Ghorrock teleport",
        "Ghorrock teleport (item)",
        38470,
        2978,
        3872,
        0,
        37250457,
        "Frozen Waste Plateau",
        quest("Desert Treasure"),
    },
    -- Lunar use requires Lunar Diplomacy, except spells documented otherwise.
    -- Livid Farm unlocks for Trollheim farm/North Ardougne/South Falador
    -- remain unobservable (unknownUnlock), so those actions are omitted.
    {
        "Ice plateau teleport",
        "Ice plateau teleport (item)",
        50561,
        2973,
        3940,
        0,
        37260799,
        "Ice Plateau",
        quest("Lunar Diplomacy"),
    },
    {
        "Catherby teleport",
        "Catherby teleport (item)",
        50560,
        2789,
        3454,
        0,
        37260798,
        "Catherby",
        quest("Lunar Diplomacy"),
    },
    {
        "Fishing guild teleport",
        "Fishing guild teleport (item)",
        50559,
        2612,
        3381,
        0,
        37260797,
        "Fishing Guild",
        quest("Lunar Diplomacy"),
    },
    {
        "Khazard teleport",
        "Khazard teleport (item)",
        50558,
        2635,
        3168,
        0,
        37260796,
        "Port Khazard",
        quest("Lunar Diplomacy"),
    },
    {
        "Barbarian teleport",
        "Barbarian teleport (item)",
        50556,
        2542,
        3571,
        0,
        37260794,
        "Barbarian Outpost",
        quest("Lunar Diplomacy"),
    },
    {
        "Waterbirth teleport",
        "Waterbirth teleport (item)",
        50555,
        2546,
        3756,
        0,
        37260793,
        "Waterbirth Island",
        quest("Lunar Diplomacy"),
    },
    {
        "Ourania teleport",
        "Ourania teleport (item)",
        50553,
        2467,
        3245,
        0,
        37260789,
        "Ourania Cave",
        quest("Lunar Diplomacy"),
    },
    {
        "Moonclan teleport",
        "Moonclan teleport (item)",
        50552,
        2112,
        3916,
        0,
        37260788,
        "Lunar Isle",
        quest("Lunar Diplomacy"),
    },
    {
        "Mountain camp teleport",
        "Mountain camp teleport (item)",
        58449,
        2785,
        3664,
        0,
        37298163,
        "Mountain Camp",
        quest("Lunar Diplomacy"),
    },
    {
        "Western kharazi jungle teleport",
        "Western kharazi jungle teleport (item)",
        58448,
        2803,
        2917,
        0,
        37264153,
        "Western Kharazi Jungle",
        quest("Lunar Diplomacy"),
    },
    -- Chipped house tabs have fixed portals; Love Story gates creation, not
    -- use of an already-created tablet. Anachronia needs a Lodge tier (unknownUnlock).
    { "Rimmington tablet", "Rimmington tablet", 18809, 2954, 3225, 0, 37282779, "Rimmington" },
    { "Taverley tablet", "Taverley tablet", 18810, 2882, 3451, 0, 37282778, "Taverley" },
    { "Pollnivneach tablet", "Pollnivneach tablet", 18811, 3339, 3004, 0, 37282781, "Pollnivneach" },
    { "Rellekka tablet", "Rellekka tablet", 18812, 2668, 3631, 0, 37282782, "Rellekka" },
    { "Brimhaven tablet", "Brimhaven tablet", 18813, 2757, 3177, 0, 37282787, "Brimhaven" },
    { "Yanille tablet", "Yanille tablet", 18814, 2546, 3095, 0, 37282791, "Yanille" },
    { "Trollheim tablet", "Trollheim tablet", 20175, 2891, 3676, 0, 37282800, "Trollheim" },
    { "Menaphos tablet", "Menaphos tablet", 40671, 3124, 2634, 0, 37282804, "Menaphos", quest("The Jack of Spades") },
    -- Arc tablets: bought per item, consumed except on the destination island.
    { "Aminishi teleport", "Aminishi teleport", 38575, 4069, 1612, 0, 37255853, "Aminishi" },
    -- Reputation unlocks manufacturing, not breaking a Menaphos district tab.
    {
        "Imperial district teleport",
        "Imperial district teleport",
        40260,
        3175,
        2731,
        0,
        37256687,
        "Imperial district",
        quest("The Jack of Spades"),
    },
    {
        "Merchant district teleport",
        "Merchant district teleport",
        40261,
        3207,
        2781,
        0,
        37256688,
        "Merchant district",
        quest("The Jack of Spades"),
    },
    {
        "Port district teleport",
        "Port district teleport",
        40262,
        3184,
        2654,
        0,
        37256689,
        "Port district",
        quest("The Jack of Spades"),
    },
    {
        "Worker district teleport",
        "Worker district teleport",
        40259,
        3158,
        2796,
        0,
        37256690,
        "Worker district",
        quest("The Jack of Spades"),
    },
    {
        "Sophanem Slayer Dungeon teleport",
        "Sophanem Slayer Dungeon teleport",
        40263,
        3288,
        2706,
        0,
        37256691,
        "Sophanem Slayer Dungeon",
    },
    {
        "Menaphos shifting tombs teleport",
        "Menaphos shifting tombs teleport",
        40264,
        2076,
        6951,
        0,
        37256692,
        "Shifting Tombs",
        quest("The Jack of Spades"),
    },
    -- Runecrafting tablets teleport *outside* the altar, not into the altar.
    -- Guild tokens/Runespan points buy tablets; 50 RC is not a use requirement.
    { "Air altar teleport", "Air altar teleport", 13599, 3125, 3406, 0, 37313590, "Air altar" },
    { "Mind altar teleport", "Mind altar teleport", 13600, 2980, 3513, 0, 37313592, "Mind altar" },
    { "Water altar teleport", "Water altar teleport", 13601, 3181, 3158, 0, 37313594, "Water altar" },
    { "Earth altar teleport", "Earth altar teleport", 13602, 3303, 3477, 0, 37313596, "Earth altar" },
    { "Fire altar teleport", "Fire altar teleport", 13603, 3309, 3251, 0, 37313597, "Fire altar" },
    { "Body altar teleport", "Body altar teleport", 13604, 3051, 3441, 0, 37313598, "Body altar" },
    {
        "Cosmic altar teleport",
        "Cosmic altar teleport",
        13605,
        2407,
        4383,
        0,
        37313599,
        "Cosmic altar",
        quest("Lost City"),
    },
    { "Chaos altar teleport", "Chaos altar teleport", 13606, 3058, 3594, 0, 37313600, "Chaos altar" },
    {
        "Astral altar teleport",
        "Astral altar teleport",
        13611,
        2150,
        3862,
        0,
        37313601,
        "Astral altar",
        quest("Lunar Diplomacy"),
    },
    { "Nature altar teleport", "Nature altar teleport", 13607, 2865, 3022, 0, 37313602, "Nature altar" },
    {
        "Death altar teleport",
        "Death altar teleport",
        13609,
        1864,
        4638,
        0,
        37313604,
        "Death altar",
        quest("Mourning's End Part II"),
    },
    {
        "Blood altar teleport",
        "Blood altar teleport",
        13610,
        3559,
        9778,
        0,
        37313605,
        "Blood altar",
        quest("Legacy of Seergaze"),
    },
    -- Law altar tablet rejects weapons/armour across both containers, a
    -- restriction not expressible as a finite forbidden-ID list (unknownUnlock).
    -- Omni tablet destination is selected inside an interface (dynamicDestination).
    -- Heart miniquest, thieves' guild and Magister are omitted pending proof of
    -- their unlock/action and retained sub-map topology (unknownUnlock).
    {
        "Dragonkin Laboratory teleport",
        "Dragonkin Laboratory teleport",
        43375,
        3369,
        3888,
        0,
        37258014,
        "Dragonkin Laboratory",
    },
    { "Shadow Reef teleport", "Shadow Reef teleport", 47529, 3510, 3693, 0, 37259382, "Shadow Reef" },
}
for _, row in ipairs(tablets) do
    local label, title, objectID, x, z, level, revision, landing, requirements = table.unpack(row)
    local members = true
    if title:find("altar teleport", 1, true) or title == "Runecrafting guild teleport" then
        members = title ~= "Air altar teleport"
            and title ~= "Mind altar teleport"
            and title ~= "Water altar teleport"
            and title ~= "Earth altar teleport"
            and title ~= "Fire altar teleport"
            and title ~= "Body altar teleport"
            and title ~= "Runecrafting guild teleport"
    end
    family(id(label), label, { objectID }, members, false, title, revision, {
        destination(landing, x, z, level, "Break"),
    }, requirements)
end

-- Additional unlimited, or one-use specialised equipment. The family switch
-- applies to all documented variants; no option is inferred from a generic
-- skillcape, support cape, or unverified configuration.
family(
    "ring_of_kinship",
    "Ring of kinship",
    { 15707 },
    false,
    true,
    "Ring of kinship",
    37308386,
    { destination("Daemonheim", 3442, 3694, 0) }
)
family(
    "ectophial",
    "Ectophial",
    { 4251 },
    true,
    true,
    "Ectophial",
    37239668,
    { destination("Ectofuntus", 3657, 3524, 0, "Empty") },
    quest("Ghosts Ahoy")
) -- Does not empty on use since 2018.
family(
    "archaeology_journal",
    "Archaeology journal",
    { 49429 },
    false,
    true,
    "Archaeology journal",
    37260398,
    { destination("Archaeology Guild", 3336, 3378, 0) }
)
family(
    "mystical_sand_seed",
    "Mystical sand seed",
    { 54004 },
    true,
    true,
    "Mystical sand seed",
    37262059,
    { destination("Garden of Kharid", 3320, 3307, 0, "Plant") }
)
family(
    "sand_seed",
    "Sand seed",
    { 54003 },
    true,
    true,
    "Sand seed",
    37262058,
    { destination("Garden of Kharid", 3320, 3307, 0, "Plant") }
)
-- Ali's quest pendant has its own two-item menu, unlike the three-option
-- standard Dig Site pendant; all five IDs are positive-charge versions.
family("alis_pendant", "Ali's pendant", { 15393, 15394, 15395, 15396, 15397 }, true, true, "Ali's pendant", 37246488, {
    destination("Dig site", 3358, 3396, 0),
    destination("Senntisten Temple", 3378, 3444, 0),
}, { requiredStartedQuests = { "The Temple at Senntisten" } })
family(
    "void_knight_seal",
    "Void knight seal",
    { 11673, 11672, 11671, 11670, 11669, 11668, 11667, 11666 },
    true,
    true,
    "Void knight seal",
    37241563,
    { destination("Void Knights' Outpost", 2658, 2660, 0, "Teleport") }
)
-- The seal dissolves when its eighth charge is spent.
family(
    "skull_of_remembrance",
    "Skull of Remembrance",
    { 28927 },
    false,
    true,
    "Skull of Remembrance",
    37249572,
    { destination("Black Knights' Fortress", 3035, 3577, 3, "Teleport") },
    quest("The Death of Chivalry")
)
-- The device's activated teleport remains available after the quest and has
-- a fixed hideout landing; it is not the differently named Extinction device.
family(
    "communication_device",
    "Communication device",
    { 34182 },
    true,
    true,
    "Communication device",
    37251764,
    { destination("Zamorak's hideout", 3488, 6169, 0, "Activate") },
    { requiredStartedQuests = { "Dishonour among Thieves" } }
)
family(
    "bonesack_e",
    "Bonesack(e)",
    { 15215 },
    true,
    true,
    "Bonesack(e)",
    37244381,
    { destination("Skeletal Horror", 3362, 3503, 0) }
)
family(
    "ram_skull_helm_e",
    "Ram skull helm(e)",
    { 15214 },
    true,
    true,
    "Ram skull helm(e)",
    37244380,
    { destination("Skeletal Horror", 3362, 3503, 0) }
)
family("ring_of_fortune", "Ring of Fortune", { 39808, 44558 }, true, true, "Ring of Fortune", 37247394, {
    destination("Grand Exchange", 3162, 3464, 0),
    destination("Miscellania", 2508, 3861, 1, nil, quest("Throne of Miscellania")),
})
-- Keldagrim introduction has no documented quest/achievement signal;
-- Dark Facet of Luck is an unobserved enchantment (unknownUnlock).
family("luck_of_the_dwarves", "Luck of the Dwarves", { 39812, 44559 }, true, true, "Luck of the Dwarves", 37256425, {
    destination("Grand Exchange", 3162, 3464, 0),
    destination("Miscellania", 2508, 3861, 1, nil, quest("Throne of Miscellania")),
})
family(
    "hazelmeres_signet_ring",
    "Hazelmere's signet ring",
    { 39814, 44560 },
    true,
    true,
    "Hazelmere's signet ring",
    37256428,
    {
        destination("Grand Exchange", 3162, 3464, 0),
        destination("Miscellania", 2508, 3861, 1, nil, quest("Throne of Miscellania")),
    }
)
-- The charged TokKul-Zo ID is distinct from its uncharged 23644; charges
-- deplete only while attacking, and the teleport itself consumes no charges.
family("tokkul_zo", "TokKul-Zo", { 23643 }, true, true, "TokKul-Zo", 37247873, {
    destination("Main Plaza", 4672, 5154, 0),
    destination("Fight Pit", 4601, 5062, 0),
    destination("Fight Cave", 4611, 5129, 0),
    destination("Fight Kiln", 4744, 5171, 0),
    destination("Fight Cauldron", 4787, 5127, 0, nil, quest("The Brink of Extinction")),
}, quest("The Elder Kiln"))
-- Dungeon-floor teleports require collecting each floor's unobservable reward
-- (unknownUnlock). The outside teleport is always available, unlimited.
family(
    "skull_sceptre",
    "Skull sceptre",
    { 9013 },
    false,
    true,
    "Skull sceptre",
    37240406,
    { destination("Outside", 3081, 3421, 0) }
)
-- Wicked hood's altar teleports use opaque charges/talisman unlocks;
-- its unlimited Runecrafting Guild action lacks retained walking topology.
-- Wilderness sword tiers share one switch. Edgeville and the herb patch are
-- free on every tier; Forinthry/agility need tier-specific access not modeled
-- by this shared family (unknownConfiguration). Event search is dynamic.
family(
    "wilderness_sword",
    "Wilderness sword",
    { 37904, 37905, 37906, 37907, 41376 },
    true,
    true,
    "Wilderness sword 1",
    37255630,
    { destination("Edgeville", 3084, 3502, 0), destination("Wilderness herb patch", 3141, 3816, 0) }
)
-- Augmented Wilderness sword 4 (rev 37257188) retains its teleport perk only
-- while charged; its uncharged ID 41377 is excluded (unknownCharges).
family(
    "explorers_ring",
    "Explorer's ring",
    { 19760 },
    false,
    true,
    "Explorer's ring 4",
    37245987,
    { destination("Falador farm", 3053, 3291, 0) }
)
-- Tier 4 has an unlimited Falador farm teleport; tier 3's charges are opaque.
family(
    "desert_amulet",
    "Desert amulet",
    { 27094, 27095, 27096 },
    true,
    true,
    "Desert amulet 2",
    37248921,
    { destination("Nardah", 3433, 2917, 0) }
)
-- Tier 4 additionally has Uzer, which cannot be offered to tier 2/3 using
-- the shared family without a tier-ID gate (unknownConfiguration).
family(
    "morytania_legs",
    "Morytania legs",
    { 24137 },
    true,
    true,
    "Morytania legs 4",
    37247963,
    { destination("Slime Pit", 3683, 9888, 0) }
)
-- Tier 4 has unlimited slime-pit uses since March 2026; tier 2/3 remain
-- daily-limited (unknownCharges).
family(
    "fremennik_sea_boots",
    "Fremennik sea boots",
    { 19766 },
    true,
    true,
    "Fremennik sea boots 4",
    37246006,
    { destination("Rellekka marketplace", 2643, 3678, 0) }
)
-- Tier 2/3 lyre teleports are daily-limited and depend on another item.
family(
    "ardougne_cloak",
    "Ardougne cloak",
    { 15345, 15347, 15349, 19748 },
    true,
    true,
    "Ardougne cloak 1",
    37244513,
    { destination("Kandarin Monastery", 2606, 3219, 0) }
)
-- Tier 4's Manor Farm teleport is unlimited, but lower tiers share a daily
-- cooldown and the family cannot safely expose that tier-only action.
family(
    "arc_journal",
    "Arc journal",
    { 37729 },
    true,
    true,
    "Arc journal",
    37255947,
    { destination("Port Sarim", 3052, 3247, 0) },
    quest("Impressing the Locals")
) -- Arc-island tablets stored in book: unknownCharges.
family(
    "grand_seed_pod",
    "Grand seed pod",
    { 9469 },
    true,
    true,
    "Grand seed pod",
    37241083,
    { destination("Grand Tree (squash)", 2465, 3495, 0, "Squash") }
)

-- These are independently consumed/always available actions of nonstandard
-- scrolls, distinct from the ten treasure-trail scrolls above.
family(
    "archaeology_teleport",
    "Archaeology teleport",
    { 49935 },
    false,
    true,
    "Archaeology teleport",
    37260459,
    { destination("Archaeology Campus", 3336, 3378, 0, "Teleport") }
)
-- Other dig sites/collectors depend on dig-site/collector unlocks, not merely
-- possessing the scroll or one's current Archaeology level (unknownUnlock).
family(
    "shattered_worlds_teleport_scroll",
    "Shattered Worlds teleport scroll",
    { 50218 },
    true,
    true,
    "Shattered Worlds teleport scroll",
    37260681,
    { destination("Shattered Worlds", 2677, 2677, 0) }
)
family(
    "waterfall_fishing_teleport",
    "Waterfall fishing teleport",
    { 42752 },
    true,
    true,
    "Waterfall fishing teleport",
    37257803,
    { destination("Prifddinas Waterfall Fishing", 2290, 3408, 2, "Activate") }
)

family("clan_vexillum", "Clan vexillum", { 20709 }, false, true, "Clan vexillum", 37247089, {
    -- Clan Camp was moved to the Grand Exchange in January 2026.
    destination("Grand Exchange", 3181, 3472, 0),
})
family("sixth_age_circuit", "Sixth-Age circuit", { 27477 }, true, true, "Sixth-Age circuit", 37249005, {
    destination("Guthix memorial", 2264, 3554, 0),
    destination("Guthix Temple", 2540, 5773, 0),
    -- World Gate must additionally be activated by talking to the high
    -- druid after Fate of the Gods (unknownUnlock).
}, quest("The World Wakes"))
family("leelas_favour", "Leela's favour", { 58702 }, true, true, "Leela's favour", 37264199, {
    destination("Imperial district", 3175, 2731, 0),
    destination("Merchant district", 3207, 2781, 0),
    destination("Port district", 3184, 2654, 0),
    destination("Worker district", 3158, 2796, 0),
    destination("Shifting Tombs", 2076, 6951, 0),
    destination("Sophanem Slayer Dungeon", 3288, 2706, 0),
    -- Active soul obelisk location changes (dynamicDestination).
}, quest("Pharaoh's Folly"))

-- Both Quest Cape (normal/retro/hooded/inverted hooded) and master Quest Cape
-- inherit these same fixed quest perk teleports; item sources are rev 37242576
-- and 37291709 respectively. Live Quest Cape achievement status guards a
-- retained cape in the backpack after a newly released quest.
local questCapeSource = source("Template:Skill cape perks", 37293013)
local questCape = {
    destination("Ancient Guthix Temple", 2540, 5773, 0),
    destination("Champions' Guild", 3189, 3360, 0),
    destination("Glacor Cave", 4194, 5751, 0),
    destination("Fountain of Heroes", 2919, 9894, 0),
    destination("Legends' Guild", 2728, 3348, 0),
    destination("Tears of Guthix", 3251, 9517, 2),
    destination("Varrock Museum", 3254, 3449, 0),
    destination("World Gate", 2367, 3354, 0),
}
for _, row in ipairs(questCape) do
    row.source = questCapeSource
end
family(
    "quest_cape",
    "Quest Cape",
    { 9813, 34967, 34670, 53824, 36166 },
    true,
    true,
    "Quest Cape",
    37242576,
    questCape,
    { requiredAchievements = { "Quest Cape" } }
)

-- Dungeoneering cape: 21 wiki-template landings, retained subset; source
-- Template:Dungeoneering cape teleports, rev 37129017.
local dungeonSource = source("Template:Dungeoneering cape teleports", 37129017)
local dungeons = {
    destination("Edgeville Dungeon chaos druids dungeon", 3132, 9915, 0),
    destination("Dwarven Mine resource dungeon", 3035, 9772, 0),
    destination("Edgeville Dungeon hill giant resource dungeon", 3104, 9826, 0),
    destination("Karamja Volcano resource dungeon", 2843, 9557, 0),
    destination("Daemonheim Peninsula Island", 3511, 3666, 0),
    destination("Mining Guild resource dungeon", 3022, 9739, 0),
    destination("Varrock Sewers resource dungeon", 3164, 9878, 0),
    destination("Brimhaven Dungeon resource dungeon", 2696, 9448, 0),
    destination("Polypore Dungeon resource dungeon", 4661, 5491, 3),
    destination("Asgarnian Ice Dungeon resource dungeon", 3033, 9599, 0),
    destination("Kal'gerion resource dungeon", 3401, 3665, 0),
}
-- Baxtorian Falls partial Waterfall Quest, Braindeath Island story progress,
-- Chaos Tunnels' forbidden cannon items: unknownUnlock (not unconditional).
for _, row in ipairs(dungeons) do
    row.source = dungeonSource
end
family(
    "dungeoneering_cape",
    "Dungeoneering cape",
    { 18508, 18509, 34660, 34662, 34294, 34295, 34661, 34663, 19709, 53792, 53820, 53849 },
    true,
    true,
    "Dungeoneering cape",
    37244747,
    dungeons
)

-- Slayer cape destinations: Template:Skill cape perks, rev 37293013.
-- The quest/combat/Slayer gates for *master access* are in Slayer Masters,
-- https://runescape.wiki/w/Slayer_Masters?oldid=37202709.
local slayerSource = source("Template:Skill cape perks", 37293013)
local slayer = {
    destination("Mandrith", 3051, 3953, 0, nil, { requiredSkills = { SLAYER = 95 }, requiredCombatLevel = 120 }),
    -- Laniakea introductory sequence is not in quest completion APIs
    -- (unknownUnlock), despite a known landing at 4132,4058.
    destination("Kuradal", 1738, 5312, 1, nil, { requiredSkills = { SLAYER = 75 }, requiredCombatLevel = 110 }),
    destination(
        "Sumona",
        3358,
        2993,
        0,
        nil,
        { requiredQuests = { "Smoking Kills" }, requiredSkills = { SLAYER = 35 }, requiredCombatLevel = 90 }
    ),
    destination("Chaeldar", 2444, 4431, 0, nil, { requiredQuests = { "Lost City" }, requiredCombatLevel = 75 }),
    destination("Mazchna", 3512, 3509, 0, nil, { requiredCombatLevel = 50 }),
    destination("Vannaka", 3091, 3478, 0, nil, { requiredCombatLevel = 30 }),
    destination("Jacquelyn", 3221, 3221, 0),
}
for _, row in ipairs(slayer) do
    row.source = slayerSource
end
family(
    "slayer_cape",
    "Slayer cape",
    { 9786, 9787, 34610, 34612, 34274, 34275, 34611, 34613, 31282, 53782, 53810, 53839 },
    true,
    true,
    "Slayer cape",
    37241160,
    slayer
)

-- Finite candidate audit: all candidate item links in Template:Teleportation
-- items, Magic tablet#Teleportation and Teleport scroll, plus explicitly
-- linked hooded/trimmed/master/imbued variants and destination templates.
-- missingRoutingData (resolved source tile x,z,plane; retained collision/
-- feature topology cannot produce a walking suffix):
-- Delver's anklet Brimhaven Dungeon (2645,9595,2), Polypore Dungeon
-- (4654,5427,1); Games necklace Corporeal Beast (2885,4372,0);
-- Ring of duelling Het's Oasis (3315,3235,0); Ring of respawn Soul Wars
-- (2210,2858,0); Ring of slaying Tarn's Lair (3185,4598,0); Skills
-- necklace Runecrafting Guild (3102,3152,3). Delver source rev 37264392.
-- Wendlewick tablet (4186,3346,0), north-western/eastern Anachronia tablets
-- (3780,4414,0)/(4064,4251,0), Northern Lost Grove tablet (1980,3229,0),
-- Prifddinas tablet (2166,3336,0), Runecrafting Guild tablet
-- (1696,5465,2), Waiko (3804,1952,0), Whale's Maw (4044,2136,0),
-- Cyclosis (4300,1560,0), Tuai Leit (3784,2297,0), Islands That Once
-- Were Turtles (4263,1839,0), Goshima (4446,1882,0), Thieves' Guild
-- (4762,5764,0), Dagannoth Kings (1958,4376,1), The Heart
-- (3200,6942,0) tablets.
-- Hazelmere's signet ring Hazelmere (2423,3399,0); Kethsi ring adamant/
-- rune dragons (4517,6046,0)/(4767,6077,0); Passing bracelet Hanging
-- Gardens/Haunt on the Hill/Reflection Pool (1169,1780,2)/(1164,1832,2)/
-- (1134,1717,2); Wicked hood guild (3109,3156,3); Anachronia Dinosaur
-- Farm scroll (3665,4294,0); Clan vexillum Prifddinas (2219,3373,0);
-- Sixth-Age circuit Guthix's Shrine (1923,5987,0); Underworld Grimoire
-- Um Smithy (1146,1807,2); Quest Cape Behind the Scenes (1183,5396,1)
-- and Empty Throne Room (2826,12624,2).
-- Dungeoneering cape Taverley blue dragon (2909,9811,0), Dragontooth
-- (3810,3530,0), Al Kharid (3297,3308,0), Morytania Slayer Tower
-- (3434,3532,0), Gorajo (2236,3423,0), Edimmu (2236,3396,0).
-- Slayer cape Morvran (2194,3327,0), Duradel (2869,2982,1),
-- The Raptor (3290,3540,0), Turael (2890,3548,0); Invitation box
-- Empyrean Citadel (3787,4360,1).
-- Witchdoctor mask and Juju teleport spiritbag (2953,2933,0); Ancient seed
-- (4076,4375,0); Monty the rubber duckie's Paddlington (2280,1622,0).
-- Revision provenance: https://runescape.wiki/w/Delver%27s_anklet?oldid=37264392,
-- /w/Wendlewick_teleport_(item)?oldid=37264821,
-- /w/Thieves%27_Guild_teleport?oldid=37257728,
-- /w/Dagannoth_Kings_teleport?oldid=37255731,
-- /w/Kethsi_ring?oldid=37252065,
-- /w/Passing_bracelet?oldid=37262962,
-- /w/Wicked_hood?oldid=37299349,
-- /w/Anachronia_Dinosaur_Farm_teleport?oldid=37261624,
-- /w/Underworld_Grimoire_1?oldid=37262714,
-- /w/Template:Dungeoneering_cape_teleports?oldid=37129017,
-- /w/Template:Skill_cape_perks?oldid=37293013.
-- /w/Witchdoctor_mask?oldid=37283359,
-- /w/Juju_teleport_spiritbag?oldid=37246219,
-- /w/Ancient_seed?oldid=37259999,
-- /w/Monty_the_rubber_duckie?oldid=37264216,
-- /w/Invitation_box?oldid=37249880.
-- unknownCharges: compacted jewellery (can survive zero), crystal/attuned
-- teleport seeds, enchanted lyre, Pharaoh's/Sceptre of the gods, Drakan's
-- medallion, Explorer's ring 3, Morytania legs 2/3, Fremennik boots 2/3,
-- Karamja gloves, Tirannwn quivers, Seal of passage, Camulet/Cramulet,
-- Stonevein amulet, Dominion medallion, The Book of Char, dragon trinkets
-- (teleport consumes >=5, not a single positive stack), Globetrotter arm
-- guards/jacket and Dave's spellbook (stored scroll/tablet charges),
-- Menaphos journal's banked tablets, Arc journal's banked island tablets,
-- wicked hood's altar charges, Big Book o' Piracy's conditional charges.
-- unknownUnlock: Hoardstalker ring (each dungeon must already be visited),
-- locator grades, Pontifex shadow ring, Varrock armour, Slayer helmets/masks,
-- master farmer/camouflage hats, ethereal/golem/divination/trapper/sentinel
-- heads, Archaeology teleport's other sites, Max/Completionist/Support cape
-- perk slots, spirit tree re-rooter, obelisk shards, Livid Farm's Trollheim
-- farm/North Ardougne/South Falador tablets, Heart miniquest completion,
-- Anachronia Lodge tablet, Otot portal, Sixth-Age circuit World Gate high-
-- druid activation, broomstick's individual witch enchantments.
-- unknownConfiguration: Varrock/Camelot/Watchtower ordinary tablets,
-- ordinary house location, Cape of legends inside/outside, Grace of the
-- elves portal, defaulted fairy ring, Wilderness sword tier-only
-- Forinthry/agility, Desert amulet tier-4 Uzer, Ardougne cloak tier-4 Manor
-- Farm and Underworld Grimoire tier-only Ritual/Ungael/Lupe destinations.
-- Pirate spell sheet requires an origin on one of two islands, an
-- unobstructed northern tile, and a ground-level outdoor position
-- (unknownConfiguration).
-- dynamicDestination: locators, portable fairy ring, Goblin/Dorgesh-kaan/
-- Bandos spheres, Runesphere/yellow wizard, teleport-to-friend, private
-- clan vexillum, active soul obelisks, engrams/memory strands, runecrafting
-- Omni altar, necklace of nature, ring of life, event tickets/invitations,
-- Remora's necklace (the same ID targets different tiles in F2P/members).
-- historical: discontinued Magister teleport tablet, historical item IDs,
-- Lumber Yard/Nardah scroll identities, Wilderness Warbands; notPlayerActivated:
-- emergency teleports, quest-script travel, currency, rental token,
-- inventory-only proof items, map-only actions, 10th squad sigil's instanced
-- quest-boss destination, event/faction tokens. unresolvedMapCoordinates:
-- Captain's Log inside port, Worldbearer ring's Faraway Place, and red/blue
-- Rum's Trouble Brewing landing (8940/8941). No ambiguous or unmapped paste
-- conversion is emitted among included actions.

return { families = families }

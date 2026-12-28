-- Runtime state used by map-link metadata and conditional collision passages.
-- See README.md ("Contributing Missing Traversable Objects") before adding or editing entries.
local definitions = {
    {
        id = "templeTrekkingRewardShortcut",
        namespace = "VarPlayer",
        variable = "FOLLOWER_FOOD_TRACK_2",
        mask = 0x40000000,
        equals = 0x40000000,
    },
    {
        id = "ghostsAhoyCompleted",
        quest = "Ghosts Ahoy",
        questState = "completed",
    },
    {
        id = "ghostsAhoyIncomplete",
        quest = "Ghosts Ahoy",
        questState = "completed",
        negate = true,
    },

    -- Guild entry requirements (RS3 Wiki: Guilds).
    { id = "championsGuild", questPoints = 33 },
    { id = "craftingGuild", skill = "CRAFTING", level = 40 },
    { id = "rangingGuild", skill = "RANGED", level = 40 },
    { id = "magicGuild", skill = "MAGIC", level = 66 },
    { id = "fishingGuild", skill = "FISHING", level = 68 },
    {
        id = "warriorsGuild",
        any = {
            { skill = "ATTACK", level = 99 },
            { skill = "STRENGTH", level = 99 },
            { skillSum = { skills = { "ATTACK", "STRENGTH" }, minimum = 130 } },
        },
    },
    { id = "heroesGuild", quest = "Heroes' Quest" },
    { id = "legendsQuestStarted", quest = "Legends' Quest", questState = "started" },
    { id = "legendsGuild", quest = "Legends' Quest" },

    -- Quest-gated area gates, doors, and fences.
    { id = "shiloVillageCompleted", quest = "Shilo Village" },
    { id = "swanSongCompleted", quest = "Swan Song" },
    { id = "watchtowerStarted", quest = "Watchtower", questState = "started" },
    { id = "biohazardStarted", quest = "Biohazard", questState = "started" },
    { id = "branchesOfDarkmeyerStarted", quest = "The Branches of Darkmeyer", questState = "started" },

    -- Composite Agility shortcuts (skill + quest / achievement / grapple skills).
    { id = "agility19GrandTree", skill = "AGILITY", level = 19, quest = "The Grand Tree" },
    { id = "agility37GrandTree", skill = "AGILITY", level = 37, quest = "The Grand Tree" },
    { id = "agility60TrollStronghold", skill = "AGILITY", level = 60, quest = "Troll Stronghold" },
    {
        id = "agility64PrisonerOfGlouphrie",
        skill = "AGILITY",
        level = 64,
        quest = "The Prisoner of Glouphrie",
        questState = "started",
    },
    {
        id = "agility73HeraldsOfCrimson",
        skill = "AGILITY",
        level = 73,
        quest = "Heralds of Crimson",
        questState = "started",
    },
    {
        id = "agility74KaramjaElite",
        skill = "AGILITY",
        level = 74,
        achievement = "Elite Karamja",
    },
    { id = "agility92GhostsAhoy", skill = "AGILITY", level = 92, quest = "Ghosts Ahoy" },
    { id = "grappleRiverLum", skills = { AGILITY = 8, RANGED = 37, STRENGTH = 19 } },
    { id = "grappleFaladorWall", skills = { AGILITY = 11, RANGED = 19, STRENGTH = 37 } },
    {
        id = "grappleCatherby",
        skills = { AGILITY = 32, RANGED = 35, STRENGTH = 35 },
        quest = "Fishing Contest",
    },
    { id = "grappleWaterObelisk", skills = { AGILITY = 36, RANGED = 39, STRENGTH = 22 } },
    { id = "grappleYanilleWall", skills = { AGILITY = 39, RANGED = 21, STRENGTH = 38 } },
    { id = "grappleKaramjaVolcano", skills = { AGILITY = 53, RANGED = 42, STRENGTH = 21 } },
}

for _, level in ipairs({
    5,
    10,
    12,
    13,
    14,
    15,
    16,
    18,
    20,
    21,
    22,
    23,
    25,
    26,
    27,
    28,
    29,
    30,
    32,
    33,
    34,
    35,
    38,
    40,
    41,
    42,
    43,
    44,
    45,
    46,
    47,
    48,
    49,
    50,
    51,
    52,
    54,
    55,
    58,
    60,
    61,
    63,
    64,
    65,
    66,
    67,
    70,
    71,
    72,
    73,
    79,
    80,
    81,
    83,
    86,
    90,
    94,
}) do
    definitions[#definitions + 1] = {
        id = "agility" .. level,
        skill = "AGILITY",
        level = level,
    }
end

-- Temporary smoke test requirement (do not merge).
definitions[#definitions + 1] = { id = "smokeTestPreviewGate", skill = "AGILITY", level = 1 }

return definitions

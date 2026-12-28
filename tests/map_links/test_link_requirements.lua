package.path = "./?.lua;./?/init.lua;" .. package.path

local LinkRequirements = require("src/map_links/requirements")

local lockedRequirements = LinkRequirements.Read({ VarPlayer = {
    FOLLOWER_FOOD_TRACK_2 = { value = 1067466368 },
} })
local unlockedRequirements =
    LinkRequirements.Read({ VarPlayer = {
        FOLLOWER_FOOD_TRACK_2 = { value = 2141208192 },
    } })
assert(
    not lockedRequirements.templeTrekkingRewardShortcut and unlockedRequirements.templeTrekkingRewardShortcut,
    "declarative variable masks should detect link requirement changes"
)
local incompleteQuestRequirements = LinkRequirements.Read(nil, {
    completedQuests = {},
})
local completeQuestRequirements = LinkRequirements.Read(nil, {
    completedQuests = { ["Ghosts Ahoy"] = true },
})
assert(
    not incompleteQuestRequirements.ghostsAhoyCompleted
        and incompleteQuestRequirements.ghostsAhoyIncomplete
        and completeQuestRequirements.ghostsAhoyCompleted
        and not completeQuestRequirements.ghostsAhoyIncomplete,
    "declarative quest requirements should detect completed quests"
)
local activeQuestRequirements = LinkRequirements.Read(nil, {
    startedQuests = { ["Ghosts Ahoy"] = true },
    completedQuests = {},
})
assert(
    activeQuestRequirements.ghostsAhoyIncomplete,
    "an active Ghosts Ahoy quest should still require the barrier toll"
)

-- Skill levels, multi-skill grapple clauses, and live Player/SkillType lookups.
local lowSkills = LinkRequirements.Read(nil, {
    skillLevels = { AGILITY = 60, CRAFTING = 39, MAGIC = 65, FISHING = 67, RANGED = 39 },
})
assert(
    not lowSkills.agility61
        and lowSkills.agility60
        and not lowSkills.craftingGuild
        and not lowSkills.magicGuild
        and not lowSkills.fishingGuild
        and not lowSkills.rangingGuild,
    "skill requirements should stay locked one level below their threshold"
)
local metSkills = LinkRequirements.Read(nil, {
    skillTypes = { AGILITY = 17, CRAFTING = 13, MAGIC = 7, FISHING = 11, RANGED = 5, STRENGTH = 3 },
    player = {
        GetLevelCapped = function(skillType)
            local levels = { [17] = 61, [13] = 40, [7] = 66, [11] = 68, [5] = 40, [3] = 35 }
            return levels[skillType]
        end,
    },
    completedQuests = { ["Fishing Contest"] = true },
})
assert(
    metSkills.agility61
        and metSkills.craftingGuild
        and metSkills.magicGuild
        and metSkills.fishingGuild
        and metSkills.rangingGuild
        and metSkills.grappleCatherby,
    "live Player.GetLevelCapped lookups should unlock matching skill and composite grapple requirements"
)

-- Composite skillSum / any (Warriors' Guild: 99 Attack, 99 Strength, or 130 combined).
assert(
    not LinkRequirements.Read(nil, { skillLevels = { ATTACK = 64, STRENGTH = 65 } }).warriorsGuild,
    "Warriors' Guild must reject 129 combined Attack + Strength"
)
assert(
    LinkRequirements.Read(nil, { skillLevels = { ATTACK = 65, STRENGTH = 65 } }).warriorsGuild,
    "Warriors' Guild must unlock at 130 combined Attack + Strength"
)
assert(
    LinkRequirements.Read(nil, { skillLevels = { ATTACK = 99, STRENGTH = 1 } }).warriorsGuild
        and LinkRequirements.Read(nil, { skillLevels = { ATTACK = 1, STRENGTH = 99 } }).warriorsGuild,
    "Warriors' Guild must unlock at 99 Attack or 99 Strength"
)

-- Quest point checks (override and live config.Quest summation skipping deprecated quests).
assert(
    not LinkRequirements.Read(nil, { questPoints = 32 }).championsGuild
        and LinkRequirements.Read(nil, { questPoints = 33 }).championsGuild,
    "Champions' Guild must require 33 quest points"
)
local previousConfig = _G.config
_G.config = {
    Quest = {
        Q1 = { name = "Quest One", questPoints = 20, hasFinishedQuest = true },
        Q2 = { name = "Quest Two", questPoints = 13, hasFinishedQuest = true },
        Q3 = { name = "Incomplete Quest", questPoints = 5, hasFinishedQuest = false },
        Q4 = { name = "Deprecated Quest", questPoints = 10, hasFinishedQuest = true, deprecated = true },
    },
}
assert(
    LinkRequirements.Read().championsGuild,
    "completed non-deprecated quests totalling 33 quest points should unlock Champions' Guild"
)
_G.config = {
    Quest = {
        Q1 = { name = "Quest One", questPoints = 20, hasFinishedQuest = true },
        Q2 = { name = "Quest Two", questPoints = 12, hasFinishedQuest = true },
        Q3 = { name = "Deprecated Quest", questPoints = 10, hasFinishedQuest = true, deprecated = true },
    },
}
assert(
    not LinkRequirements.Read().championsGuild,
    "deprecated quest points must not count toward Champions' Guild"
)
_G.config = previousConfig

-- Composite skill + quest and skill + achievement shortcuts.
assert(
    not LinkRequirements.Read(nil, { skillLevels = { AGILITY = 19 }, completedQuests = {} }).agility19GrandTree
        and LinkRequirements.Read(
            nil,
            { skillLevels = { AGILITY = 19 }, completedQuests = { ["The Grand Tree"] = true } }
        ).agility19GrandTree,
    "Grand Tree shortcuts must require both Agility level and The Grand Tree quest"
)
assert(
    not LinkRequirements.Read(nil, { skillLevels = { AGILITY = 73 }, startedQuests = {} }).agility73HeraldsOfCrimson
        and LinkRequirements.Read(
            nil,
            { skillLevels = { AGILITY = 73 }, startedQuests = { ["Heralds of Crimson"] = true } }
        ).agility73HeraldsOfCrimson,
    "Havenhythe Slippery stone shortcut must require 73 Agility and Heralds of Crimson started"
)
assert(
    not LinkRequirements.Read(nil, { skillLevels = { AGILITY = 74 }, completedAchievements = {} }).agility74KaramjaElite
        and LinkRequirements.Read(
            nil,
            { skillLevels = { AGILITY = 74 }, completedAchievements = { ["Elite Karamja"] = true } }
        ).agility74KaramjaElite,
    "Shilo Village north wall shortcut must require 74 Agility and Elite Karamja achievement"
)

print("link requirement tests passed")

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

print("link requirement tests passed")

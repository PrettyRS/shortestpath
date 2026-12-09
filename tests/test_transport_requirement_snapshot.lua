package.path = "./?.lua;./?/init.lua;" .. package.path

local Registry = require("src/transports/registry")
local Requirements = require("src/transports/requirements")
for _, provider in ipairs({
    (require("src/transports/boats")),
    (require("src/transports/spirit_trees")),
    (require("src/transports/fairy_rings")),
    (require("src/transports/magic_carpets")),
    (require("src/transports/standard_spellbook")),
}) do
    Registry.Register(provider)
end

local reads = { quests = 0, achievements = 0 }
local progress = { completed = false, started = false, achievement = false }
local questConfigs = {
    { name = "Tree Gnome Village", hasFinishedQuest = function() return progress.completed end },
    { name = "The Golem", hasFinishedQuest = function() return progress.completed end },
    { name = "Unlock", hasFinishedQuest = function() return progress.completed end },
    { name = "Island Quest", hasFinishedQuest = function() return progress.started end },
}
for _, quest in ipairs(questConfigs) do
    local finished = quest.hasFinishedQuest
    setmetatable(quest, {
        __index = function(_, key)
            if key == "hasFinishedQuest" then return finished() end
            if key == "hasStartedQuest" then return false end
        end,
    })
    quest.hasFinishedQuest = nil
end
local achievement = setmetatable({ name = "Canoe Fix It? Yes You Can!" }, {
    __index = function(_, key)
        if key == "progress" then return progress.achievement and -2 or -1 end
    end,
})
local oldConfig = config
config = {
    Quest = setmetatable(questConfigs, {
        __pairs = function(entries)
            reads.quests = reads.quests + 1
            return next, entries, nil
        end,
    }),
    Achievement = setmetatable({ achievement }, {
        __pairs = function(entries)
            reads.achievements = reads.achievements + 1
            return next, entries, nil
        end,
    }),
}

local baseOptions = {
    useBoatTransports = true,
    useCharterShips = false,
    boatRoutes = {
        {
            name = "Test ferry",
            family = "ferry",
            kind = "Boat",
            originX = 1,
            originZ = 1,
            originLevel = 0,
            x = 2,
            z = 2,
            level = 0,
            requiredQuests = { "Unlock" },
            requiredStartedQuests = { "Island Quest" },
            requiredAchievement = "Canoe Fix It? Yes You Can!",
        },
    },
    useSpiritTrees = true,
    availableSpiritTrees = {},
    useFairyRings = true,
    fairyRingAccess = true,
    fairyRingDestinations = {
        { name = "Open ring", code = "AAA", x = 1, z = 1, level = 0 },
        { name = "Island ring", code = "BBB", x = 2, z = 2, level = 0, partialQuest = "Island Quest" },
    },
    useMagicCarpets = true,
    magicCarpetDestinations = {
        { name = "Al Kharid", x = 1, z = 1, level = 0 },
        { name = "Uzer", x = 2, z = 2, level = 0, requiredQuest = "The Golem" },
    },
    useSpellbookTeleports = true,
    availableSpellbookTeleports = { ["Quest spell"] = true },
    standardSpellbookTeleports = { { name = "Quest spell", x = 2, z = 2, level = 0, requiredQuest = "Unlock" } },
}

local function collect(options)
    local context = {
        start = { x = 1, z = 1, level = 0 },
        directDistance = 100,
        minimumTransportDistance = 0,
        options = options,
    }
    local sources = Registry.GetSources(context)
    assert(context.requirements == nil and options.requirements == nil, "collection must not annotate its caller")
    local found = {}
    for _, source in ipairs(sources) do
        found[source.transport.id .. ":" .. source.transport.name] = true
    end
    return found
end
local function has(found, provider, name)
    return found[provider .. ":" .. name] == true
end

local disabled = collect({
    useBoatTransports = false,
    useCharterShips = false,
    useSpiritTrees = false,
    useFairyRings = false,
    useMagicCarpets = false,
    useSpellbookTeleports = false,
})
assert(
    next(disabled) == nil and reads.quests == 0 and reads.achievements == 0,
    "disabled providers must not access quest or achievement configs"
)

local locked = collect(baseOptions)
assert(reads.quests == 1 and reads.achievements == 1, "providers must share one read of each live config family")
assert(not has(locked, "boats", "Test ferry") and not has(locked, "standard_spellbook", "Quest spell"))
assert(not has(locked, "magic_carpets", "Al Kharid to Uzer"))
assert(not has(locked, "fairy_rings", "AAA to BBB"))
assert(not has(locked, "spirit_trees", "Tree Gnome Village to Grand Exchange"))

progress.completed, progress.started, progress.achievement = true, true, true
local unlocked = collect(baseOptions)
assert(reads.quests == 2 and reads.achievements == 2, "later requests must re-read changed live state")
assert(has(unlocked, "boats", "Test ferry"))
assert(has(unlocked, "standard_spellbook", "Quest spell"))
assert(has(unlocked, "magic_carpets", "Al Kharid to Uzer"))
assert(has(unlocked, "fairy_rings", "AAA to BBB"))
assert(has(unlocked, "spirit_trees", "Tree Gnome Village to Grand Exchange"))

local suppressed = {}
for key, value in pairs(baseOptions) do
    suppressed[key] = value
end
suppressed.completedQuests, suppressed.startedQuests, suppressed.completedAchievements = {}, {}, {}
local explicitLocked = collect(suppressed)
assert(
    reads.quests == 3 and reads.achievements == 2,
    "quest states still use live configs, but explicit completed-achievement overrides must skip their scan"
)
assert(not has(explicitLocked, "boats", "Test ferry") and not has(explicitLocked, "standard_spellbook", "Quest spell"))
assert(not has(explicitLocked, "magic_carpets", "Al Kharid to Uzer"))
assert(not has(explicitLocked, "spirit_trees", "Tree Gnome Village to Grand Exchange"))

progress.completed, progress.started, progress.achievement = false, false, false
local explicitUnlocked = {}
for key, value in pairs(baseOptions) do
    explicitUnlocked[key] = value
end
explicitUnlocked.completedQuests =
    { ["Tree Gnome Village"] = true, ["The Golem"] = true, Unlock = true, ["Island Quest"] = true }
explicitUnlocked.startedQuests = {}
explicitUnlocked.completedAchievements = { ["Canoe Fix It? Yes You Can!"] = true }
local overridden = collect(explicitUnlocked)
assert(reads.quests == 4 and reads.achievements == 2)
assert(has(overridden, "boats", "Test ferry"), "a completed quest also satisfies started requirements")
assert(has(overridden, "standard_spellbook", "Quest spell"))
assert(has(overridden, "magic_carpets", "Al Kharid to Uzer"))
assert(has(overridden, "fairy_rings", "AAA to BBB"))
assert(has(overridden, "spirit_trees", "Tree Gnome Village to Grand Exchange"))
assert(
    baseOptions.completedQuests == nil and baseOptions.startedQuests == nil,
    "explicit overrides must not leak into another caller"
)

local standalone = Requirements.CompletedQuests({ completedQuests = { ["Tree Gnome Village"] = true } })
assert(Requirements.Has(standalone, "Tree Gnome Village"), "standalone requirement helpers remain usable")
config = oldConfig

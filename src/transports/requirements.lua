local Requirements = {}
local questIndexByTable = setmetatable({}, { __mode = "k" })
local achievementIndexByTable = setmetatable({}, { __mode = "k" })

function Requirements.Normalize(value)
    return type(value) == "string" and value:lower():gsub("[^%w]", "") or nil
end

local function addFlag(states, name)
    if type(name) ~= "string" then return end
    states[name] = true
    states[Requirements.Normalize(name)] = true
end

local function readQuestName(quest) return quest.name end
local function readQuestFinished(quest) return quest.hasFinishedQuest end
local function readQuestStarted(quest) return quest.hasStartedQuest end
local function readQuestPoints(quest) return quest.questPoints end
local function readQuestDeprecated(quest) return quest.deprecated end
local function readQuestState(quest) return quest.name, quest.hasStartedQuest, quest.hasFinishedQuest end
local function readAchievementName(achievement) return achievement.name end
local function readAchievementProgress(achievement) return achievement.progress end
local function readAchievementState(achievement) return achievement.name, achievement.progress end

local function questIndexFor(questTable)
    if not questTable then return nil end
    local index = questIndexByTable[questTable]
    if index then return index end
    local byName = {}
    local withPoints = {}
    for _, quest in pairs(questTable) do
        local ok, name = pcall(readQuestName, quest)
        if ok and type(name) == "string" then
            byName[Requirements.Normalize(name)] = quest
        end
        local depOK, deprecated = pcall(readQuestDeprecated, quest)
        local qpOK, points = pcall(readQuestPoints, quest)
        if (not depOK or deprecated ~= true) and qpOK and type(points) == "number" and points > 0 then
            withPoints[#withPoints + 1] = { quest = quest, points = points }
        end
    end
    index = { byName = byName, withPoints = withPoints }
    questIndexByTable[questTable] = index
    return index
end

local function achievementIndexFor(achievementTable)
    if not achievementTable then return nil end
    local index = achievementIndexByTable[achievementTable]
    if index then return index end
    index = {}
    for _, achievement in pairs(achievementTable) do
        local ok, name = pcall(readAchievementName, achievement)
        if ok and type(name) == "string" then
            index[Requirements.Normalize(name)] = achievement
        end
    end
    achievementIndexByTable[achievementTable] = index
    return index
end

function Requirements.QuestStatus(name, options)
    options = options or {}
    local normalized = Requirements.Normalize(name)
    if not normalized then return false, false end
    local completedOverride = type(options.completedQuests) == "table" and options.completedQuests or nil
    local startedOverride = type(options.startedQuests) == "table" and options.startedQuests or nil
    if completedOverride then
        for key, isCompleted in pairs(completedOverride) do
            if isCompleted == true and (key == name or Requirements.Normalize(key) == normalized) then
                return true, true
            end
        end
    end
    local liveStarted, liveCompleted = false, false
    local questTable = config and config.Quest
    local index = questIndexFor(questTable)
    local quest = index and index.byName[normalized]
    if quest then
        local okStarted, started = pcall(readQuestStarted, quest)
        local okFinished, finished = pcall(readQuestFinished, quest)
        liveCompleted = okFinished and finished == true
        liveStarted = (okStarted and started == true) or liveCompleted
    end
    if not liveStarted and startedOverride then
        for key, hasStarted in pairs(startedOverride) do
            if hasStarted == true and (key == name or Requirements.Normalize(key) == normalized) then
                liveStarted = true
                break
            end
        end
    end
    return liveStarted, liveCompleted
end

function Requirements.QuestPoints(options)
    options = options or {}
    if type(options.questPoints) == "number" then return options.questPoints end
    local questTable = config and config.Quest
    local index = questIndexFor(questTable)
    if not index then return 0 end
    local total = 0
    for _, entry in ipairs(index.withPoints) do
        local ok, finished = pcall(readQuestFinished, entry.quest)
        if ok and finished == true then total = total + entry.points end
    end
    return total
end

function Requirements.AchievementCompleted(name, options)
    options = options or {}
    local normalized = Requirements.Normalize(name)
    if not normalized then return false end
    if type(options.completedAchievements) == "table" then
        for key, isCompleted in pairs(options.completedAchievements) do
            if isCompleted == true and (key == name or Requirements.Normalize(key) == normalized) then
                return true
            end
        end
        return false
    end
    local achievementTable = config and config.Achievement
    local index = achievementIndexFor(achievementTable)
    local achievement = index and index[normalized]
    if not achievement then return false end
    local ok, progress = pcall(readAchievementProgress, achievement)
    return ok and progress == -2
end

function Requirements.ClearCaches()
    questIndexByTable = setmetatable({}, { __mode = "k" })
    achievementIndexByTable = setmetatable({}, { __mode = "k" })
end

function Requirements.CompletedQuests(options)
    options = options or {}
    if type(options.completedQuests) == "table" then
        local completed = {}
        for name, isCompleted in pairs(options.completedQuests) do
            if isCompleted == true then addFlag(completed, name) end
        end
        return completed
    end
    local completed = {}
    if not config or not config.Quest then return completed end
    for _, quest in pairs(config.Quest) do
        local ok, name, _, finished = pcall(readQuestState, quest)
        if not ok then
            local nameOK
            nameOK, name = pcall(readQuestName, quest)
            local finishedOK
            finishedOK, finished = pcall(readQuestFinished, quest)
            ok = nameOK and finishedOK
        end
        if ok and finished == true then addFlag(completed, name) end
    end
    return completed
end

function Requirements.StartedQuests(options, completed)
    options = options or {}
    local started = {}
    for name, isCompleted in pairs(completed or {}) do
        if isCompleted == true then started[name] = true end
    end
    if type(options.startedQuests) == "table" then
        for name, hasStarted in pairs(options.startedQuests) do
            if hasStarted == true then addFlag(started, name) end
        end
        return started
    end
    if not config or not config.Quest then return started end
    for _, quest in pairs(config.Quest) do
        local ok, name, hasStarted, hasFinished = pcall(readQuestState, quest)
        if ok and (hasStarted == true or hasFinished == true) then
            addFlag(started, name)
        end
    end
    return started
end

function Requirements.QuestStates(options)
    options = options or {}
    local states = {}
    if config and config.Quest then
        for _, quest in pairs(config.Quest) do
            local ok, name, started, completed = pcall(readQuestState, quest)
            if ok and type(name) == "string" then
                states[Requirements.Normalize(name)] = {
                    started = started == true or completed == true,
                    completed = completed == true,
                }
            end
        end
    end
    for name, completed in pairs(options.completedQuests or {}) do
        if completed == true then
            states[Requirements.Normalize(name)] = {
                started = true,
                completed = true,
            }
        end
    end
    for name, started in pairs(options.startedQuests or {}) do
        local key = Requirements.Normalize(name)
        if started == true and not states[key] then
            states[key] = { started = true, completed = false }
        end
    end
    return states
end

function Requirements.QuestIs(states, name, field)
    local state = states[Requirements.Normalize(name)]
    return state and state[field] == true
end

function Requirements.Has(states, name)
    return states[name] == true or states[Requirements.Normalize(name)] == true
end

function Requirements.CompletedAchievements(options)
    options = options or {}
    if type(options.completedAchievements) == "table" then
        local completed = {}
        for name, isCompleted in pairs(options.completedAchievements) do
            if isCompleted == true then addFlag(completed, name) end
        end
        return completed
    end

    local achievements = config and config.Achievement
    if not achievements then return {} end
    local completed = {}
    for _, achievement in pairs(achievements) do
        local ok, name, progress = pcall(readAchievementState, achievement)
        if ok and progress == -2 then addFlag(completed, name) end
    end
    return completed
end

-- One collection's live state, populated only if a provider needs it.
-- Standalone helpers above remain independent reads for standalone providers.
function Requirements.ForRequest(options)
    options = options or {}
    local request = {}
    local liveCompleted, liveStarted, liveStates
    local completed, started, states, achievements

    local function readQuests()
        if liveCompleted then return end
        liveCompleted, liveStarted, liveStates = {}, {}, {}
        if not config or not config.Quest then return end
        for _, quest in pairs(config.Quest) do
            local nameOK, name = pcall(readQuestName, quest)
            if nameOK and type(name) == "string" then
                local finishedOK, finished = pcall(readQuestFinished, quest)
                local startedOK, begun = pcall(readQuestStarted, quest)
                if finishedOK and finished == true then addFlag(liveCompleted, name) end
                if finishedOK and startedOK then
                    if begun == true or finished == true then addFlag(liveStarted, name) end
                    liveStates[Requirements.Normalize(name)] = {
                        started = begun == true or finished == true,
                        completed = finished == true,
                    }
                end
            end
        end
    end

    function request.CompletedQuests()
        if not completed then
            if type(options.completedQuests) == "table" then
                completed = Requirements.CompletedQuests(options)
            else
                readQuests()
                completed = liveCompleted
            end
        end
        return completed
    end

    function request.StartedQuests(_, providedCompleted)
        if not started then
            local finished = providedCompleted or request.CompletedQuests()
            if type(options.startedQuests) == "table" then
                started = Requirements.StartedQuests(options, finished)
            else
                readQuests()
                started = {}
                for name in pairs(liveStarted) do
                    started[name] = true
                end
                for name, value in pairs(finished) do
                    if value == true then started[name] = true end
                end
            end
        end
        return started
    end

    function request.QuestStates()
        if not states then
            readQuests()
            states = {}
            for name, state in pairs(liveStates) do
                states[name] = state
            end
            for name, isCompleted in pairs(options.completedQuests or {}) do
                if isCompleted == true then
                    states[Requirements.Normalize(name)] = { started = true, completed = true }
                end
            end
            for name, hasStarted in pairs(options.startedQuests or {}) do
                local key = Requirements.Normalize(name)
                if hasStarted == true and not states[key] then
                    states[key] = { started = true, completed = false }
                end
            end
        end
        return states
    end

    function request.CompletedAchievements()
        if not achievements then achievements = Requirements.CompletedAchievements(options) end
        return achievements
    end
    return request
end

return Requirements

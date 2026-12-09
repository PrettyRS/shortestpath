local Requirements = {}

function Requirements.Normalize(value)
    return type(value) == "string" and value:lower():gsub("[^%w]", "") or nil
end

local function addFlag(states, name)
    if type(name) ~= "string" then return end
    states[name] = true
    states[Requirements.Normalize(name)] = true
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
        local ok, name, finished = pcall(function()
            return quest.name, quest.hasFinishedQuest
        end)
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
        local ok, name, hasStarted, hasFinished = pcall(
            function()
                return quest.name, quest.hasStartedQuest, quest.hasFinishedQuest
            end
        )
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
            local ok, name, started, completed = pcall(
                function()
                    return quest.name, quest.hasStartedQuest, quest.hasFinishedQuest
                end
            )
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
        local ok, name, progress = pcall(
            function()
                return achievement.name, achievement.progress
            end
        )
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
            local nameOK, name = pcall(function() return quest.name end)
            if nameOK and type(name) == "string" then
                local finishedOK, finished = pcall(function() return quest.hasFinishedQuest end)
                local startedOK, begun = pcall(function() return quest.hasStartedQuest end)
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

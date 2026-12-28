local LinkRequirements = {}
local TransportRequirements = require("src/transports/requirements")

local definitions

local function hasClause(definition)
    local hasVariable = type(definition.namespace) == "string" and type(definition.variable) == "string"
    local hasQuest = type(definition.quest) == "string" and definition.quest ~= ""
    local hasQuests = type(definition.quests) == "table" and #definition.quests > 0
    local hasAchievement = type(definition.achievement) == "string" and definition.achievement ~= ""
    local hasAchievements = type(definition.achievements) == "table" and #definition.achievements > 0
    local hasSkill = type(definition.skill) == "string" and type(definition.level) == "number"
    local hasSkills = type(definition.skills) == "table" and next(definition.skills) ~= nil
    local hasSkillSum = type(definition.skillSum) == "table"
        and type(definition.skillSum.skills) == "table"
        and type(definition.skillSum.minimum) == "number"
    local hasQuestPoints = type(definition.questPoints) == "number"
    local hasAny = type(definition.any) == "table" and #definition.any > 0
    return hasVariable
        or hasQuest
        or hasQuests
        or hasAchievement
        or hasAchievements
        or hasSkill
        or hasSkills
        or hasSkillSum
        or hasQuestPoints
        or hasAny
end

local function loadDefinitions()
    if definitions then return definitions end
    local loaded, configured = pcall(require, "data/curated/requirements")
    definitions = loaded and type(configured) == "table" and configured or {}
    for _, definition in ipairs(definitions) do
        assert(type(definition.id) == "string" and definition.id ~= "", "a link requirement requires an id")
        assert(
            hasClause(definition),
            "link requirement '" .. definition.id .. "' requires at least one condition clause"
        )
    end
    return definitions
end

local function readVariable(varNamespaces, namespace, variable)
    return varNamespaces[namespace][variable].value
end

local function variableValue(varNamespaces, definition)
    local ok, value = pcall(readVariable, varNamespaces, definition.namespace, definition.variable)
    return ok and math.tointeger(tonumber(value)) or nil
end

local function evaluateVariable(value, definition)
    if value == nil then return false end
    if definition.mask then value = value & definition.mask end
    if definition.equals ~= nil then return value == definition.equals end
    if definition.minimum ~= nil then return value >= definition.minimum end
    if definition.maximum ~= nil then return value <= definition.maximum end
    return value ~= 0
end

local function skillLevelFor(skill, context)
    local cached = context.skillLevels[skill]
    if cached ~= nil then return cached or nil end
    local overrides = context.options.skillLevels
    if type(overrides) == "table" and type(overrides[skill]) == "number" then
        context.skillLevels[skill] = overrides[skill]
        return overrides[skill]
    end
    local skillTypes = context.options.skillTypes or SkillType
    local skillType = skillTypes and skillTypes[skill]
    local playerAPI = context.options.player or Player
    local level
    if skillType ~= nil and playerAPI then
        local getter = playerAPI.GetLevelCapped or playerAPI.GetLevelUncapped
        if getter then
            local ok, value = pcall(getter, skillType)
            if ok and type(value) == "number" then level = value end
        end
    end
    context.skillLevels[skill] = level or false
    return level
end

local function questPointsFor(context)
    if context.questPoints == nil then
        context.questPoints = TransportRequirements.QuestPoints(context.options)
    end
    return context.questPoints
end

local function checkQuest(name, expectedState, context)
    local started, completed = TransportRequirements.QuestStatus(name, context.options)
    if (expectedState or "completed") == "started" then return started end
    return completed
end

local function evaluateClause(clause, context)
    if type(clause.namespace) == "string" and type(clause.variable) == "string" then
        if not evaluateVariable(variableValue(context.varNamespaces, clause), clause) then return false end
    end
    if type(clause.quest) == "string" and clause.quest ~= "" then
        if not checkQuest(clause.quest, clause.questState, context) then return false end
    end
    if type(clause.quests) == "table" then
        for _, entry in ipairs(clause.quests) do
            if type(entry) == "string" then
                if not checkQuest(entry, "completed", context) then return false end
            elseif type(entry) == "table" and type(entry.name) == "string" then
                if not checkQuest(entry.name, entry.state or entry.questState, context) then return false end
            end
        end
    end
    if type(clause.achievement) == "string" and clause.achievement ~= "" then
        if not TransportRequirements.AchievementCompleted(clause.achievement, context.options) then return false end
    end
    if type(clause.achievements) == "table" then
        for _, name in ipairs(clause.achievements) do
            if not TransportRequirements.AchievementCompleted(name, context.options) then return false end
        end
    end
    if type(clause.skill) == "string" and type(clause.level) == "number" then
        local level = skillLevelFor(clause.skill, context)
        if not level or level < clause.level then return false end
    end
    if type(clause.skills) == "table" then
        for skill, minimum in pairs(clause.skills) do
            local level = skillLevelFor(skill, context)
            if not level or level < minimum then return false end
        end
    end
    if type(clause.skillSum) == "table" then
        local total = 0
        for _, skill in ipairs(clause.skillSum.skills or {}) do
            local level = skillLevelFor(skill, context)
            if not level then return false end
            total = total + level
        end
        if total < clause.skillSum.minimum then return false end
    end
    if type(clause.questPoints) == "number" then
        if questPointsFor(context) < clause.questPoints then return false end
    end
    if type(clause.any) == "table" and #clause.any > 0 then
        local matched = false
        for _, subClause in ipairs(clause.any) do
            if evaluateClause(subClause, context) then
                matched = true
                break
            end
        end
        if not matched then return false end
    end
    return true
end

function LinkRequirements.Read(varNamespaces, options)
    local context = {
        varNamespaces = varNamespaces or var or {},
        options = options or {},
        skillLevels = {},
        questPoints = nil,
    }
    local states = {}
    for _, definition in ipairs(loadDefinitions()) do
        local available = evaluateClause(definition, context)
        if definition.negate == true then available = not available end
        states[definition.id] = available
    end
    return states
end

function LinkRequirements.CacheKey(options)
    local enabled, seen = {}, {}
    for id, available in pairs((options or {}).linkRequirements or {}) do
        if available == true then
            local requirementID = tostring(id)
            enabled[#enabled + 1] = requirementID
            seen[requirementID] = true
        end
    end
    for _, definition in ipairs(loadDefinitions()) do
        if not seen[definition.id] and LinkRequirements.IsAvailable(options, definition.id) then
            enabled[#enabled + 1] = definition.id
        end
    end
    table.sort(enabled)
    return table.concat(enabled, ",")
end

function LinkRequirements.IsAvailable(options, requirementID)
    options = options or {}
    local states = options.linkRequirements
    if type(states) == "table" and states[requirementID] ~= nil then
        return states[requirementID] == true
    end
    return false
end

function LinkRequirements.Same(left, right)
    left, right = left or {}, right or {}
    for key, value in pairs(left) do
        if right[key] ~= value then return false end
    end
    for key, value in pairs(right) do
        if left[key] ~= value then return false end
    end
    return true
end

function LinkRequirements.Describe(states)
    local entries = {}
    for _, definition in ipairs(loadDefinitions()) do
        entries[#entries + 1] = definition.id .. "=" .. tostring(states and states[definition.id] == true)
    end
    return table.concat(entries, " ")
end

return LinkRequirements

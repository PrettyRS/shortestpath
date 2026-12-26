local LinkRequirements = {}
local TransportRequirements = require("src/transports/requirements")

local definitions

local function loadDefinitions()
    if definitions then return definitions end
    local loaded, configured = pcall(require, "data/curated/requirements")
    definitions = loaded and type(configured) == "table" and configured or {}
    for _, definition in ipairs(definitions) do
        assert(type(definition.id) == "string" and definition.id ~= "", "a link requirement requires an id")
        local hasVariable = type(definition.namespace) == "string" and type(definition.variable) == "string"
        local hasQuest = type(definition.quest) == "string" and definition.quest ~= ""
        assert(
            hasVariable or hasQuest,
            "link requirement '" .. definition.id .. "' requires either a variable or quest"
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

local function evaluate(value, definition)
    if value == nil then return false end
    if definition.mask then value = value & definition.mask end
    if definition.equals ~= nil then return value == definition.equals end
    if definition.minimum ~= nil then return value >= definition.minimum end
    if definition.maximum ~= nil then return value <= definition.maximum end
    return value ~= 0
end

function LinkRequirements.Read(varNamespaces, options)
    varNamespaces = varNamespaces or var or {}
    local states = {}
    local questOptions = options or {}
    for _, definition in ipairs(loadDefinitions()) do
        local available
        if definition.quest then
            local started, completed = TransportRequirements.QuestStatus(definition.quest, questOptions)
            if (definition.questState or "completed") == "started" then
                available = started
            else
                available = completed
            end
        else
            available = evaluate(variableValue(varNamespaces, definition), definition)
        end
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

local Scanner = {}

local abilityLayerNames = {
    "TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER",
    "TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER",
}

local function normalizedSpellName(value)
    if type(value) ~= "string" then return nil end
    value = value:gsub("<[^>]*>", "")
    value = value:lower():gsub("[^%w]", "")
    return value ~= "" and value or nil
end

local function readOpConfig(component) return component.opConfig end
local function readOpBaseName(opConfig) return opConfig.opBaseName end
local function readOpName(opConfig, index) return opConfig:GetOpName(index) end
local function readNumOpNames(opConfig) return opConfig.numOpNames end
local function readSpriteFromID(spriteIDs, spriteID) return spriteIDs.FromID(spriteID) end
local function readSpriteID(component) return component.spriteID end
local function readRGBA(component) return component.rgba end
local function readVisible(component) return component.visible end
local function iterateStatic(component, fn) component:IterateStaticComponents(fn) end
local function iterateDynamic(component, fn) component:IterateDynamicComponents(fn) end

local function castSpellName(component, known)
    local ok, opConfig = pcall(readOpConfig, component)
    if not ok or not opConfig then return nil end
    local baseOK, baseName = pcall(readOpBaseName, opConfig)
    if not baseOK or type(baseName) ~= "string" or baseName == "" then return nil end
    local destinationName = known[normalizedSpellName(baseName)]
    if not destinationName then return nil end
    local countOK, numOps = pcall(readNumOpNames, opConfig)
    local lastIndex = countOK and type(numOps) == "number" and math.min(10, math.max(0, numOps - 1)) or 10
    for index = 0, lastIndex do
        local nameOK, name = pcall(readOpName, opConfig, index)
        if nameOK and type(name) == "string" and string.lower(name) == "cast" then
            return destinationName
        end
    end
    return nil
end

local function spriteName(ids, spriteID)
    if type(spriteID) ~= "number" or not ids or not ids.Sprite then return nil end
    local ok, name = pcall(readSpriteFromID, ids.Sprite, spriteID)
    return ok and type(name) == "string" and name or nil
end

local function componentSpriteID(component)
    local ok, spriteID = pcall(readSpriteID, component)
    return ok and type(spriteID) == "number" and spriteID >= 0 and spriteID or nil
end

local function hasLockedSprite(spriteID, ids)
    local name = spriteName(ids, spriteID)
    return name and name:upper():match("_LOCKED$") ~= nil
end

local function abilityLayers(interfaces, ids)
    interfaces = interfaces or (ui and ui.Interfaces)
    ids = ids or id
    if not interfaces or not ids or not ids.Component then return {} end

    local layers = {}
    for _, candidateName in ipairs(abilityLayerNames) do
        local componentID = ids.Component[candidateName]
        local candidate = componentID ~= nil and interfaces:GetComponent(componentID) or nil
        if candidate then layers[#layers + 1] = candidate end
    end
    return layers
end

local function scanAbilityTree(root, known, ids)
    local castable = {}
    local sprites = {}
    local recognized = 0
    local visited = 0
    local queue = { root }
    local seen = { [root] = true }
    local inspected = {}
    local queueIndex = 1

    local function inspect(component)
        if not component or inspected[component] then return end
        inspected[component] = true
        visited = visited + 1
        local destinationName = castSpellName(component, known)
        if destinationName then
            recognized = recognized + 1
            local colourOK, rgba = pcall(readRGBA, component)
            local isCastable = colourOK and type(rgba) == "number" and (rgba & 0xFFFFFFFF) == 0xFFFFFFFF
            local spriteID = isCastable and componentSpriteID(component) or nil
            if isCastable and not hasLockedSprite(spriteID, ids) then
                castable[destinationName] = true
                if spriteID ~= nil then sprites[destinationName] = spriteID end
            end
        end
    end

    local function enqueue(component)
        -- Consume metadata while the iterator's dynamic component is current.
        inspect(component)
        if component and not seen[component] then
            seen[component] = true
            queue[#queue + 1] = component
        end
        return false
    end

    while queueIndex <= #queue and visited < 2048 do
        local component = queue[queueIndex]
        queueIndex = queueIndex + 1
        inspect(component)
        pcall(iterateStatic, component, enqueue)
        pcall(iterateDynamic, component, enqueue)
    end
    return castable, sprites, recognized, visited
end

function Scanner.ReadCastable(destinations, interfaces, ids)
    ids = ids or id
    local layers = abilityLayers(interfaces, ids)
    if #layers == 0 then
        return nil, "unavailable", { layers = 0, recognized = 0, sprites = {} }
    end
    local known = {}
    for _, destination in ipairs(destinations or {}) do
        known[normalizedSpellName(destination.name)] = destination.name
    end
    local bestCastable
    local bestSprites
    local bestRecognized = 0
    local bestCastableCount = -1
    local bestVisible = false
    local bestVisited = 0
    for _, layer in ipairs(layers) do
        local castable, sprites, recognized, visited = scanAbilityTree(layer, known, ids)
        local visibleOK, visible = pcall(readVisible, layer)
        visible = visibleOK and visible == true
        local castableCount = 0
        for _, available in pairs(castable) do
            if available == true then castableCount = castableCount + 1 end
        end
        if recognized > 0 then
            local isBetter = bestCastable == nil
                or (visible and not bestVisible)
                or (visible == bestVisible and recognized > bestRecognized)
                or (visible == bestVisible and recognized == bestRecognized and castableCount > bestCastableCount)
            if isBetter then
                bestCastable = castable
                bestSprites = sprites
                bestRecognized = recognized
                bestCastableCount = castableCount
                bestVisible = visible
                bestVisited = visited
            end
        end
    end
    if bestCastable then
        return bestCastable,
            "live",
            {
                layers = #layers,
                recognized = bestRecognized,
                visited = bestVisited,
                sprites = bestSprites,
            }
    end
    return nil,
        "not_ready",
        {
            layers = #layers,
            recognized = 0,
            visited = 0,
            sprites = {},
        }
end

return Scanner

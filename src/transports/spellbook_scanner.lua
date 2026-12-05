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

local function castSpellName(component)
    local ok, opConfig = pcall(function() return component.opConfig end)
    if not ok or not opConfig then return nil end
    for index = 0, 10 do
        local nameOK, name = pcall(function() return opConfig:GetOpName(index) end)
        if nameOK and type(name) == "string" and string.lower(name) == "cast" then
            local baseOK, baseName = pcall(function() return opConfig.opBaseName end)
            if baseOK and type(baseName) == "string" and baseName ~= "" then
                return baseName
            end
            return nil
        end
    end
    return nil
end

local function spriteName(ids, spriteID)
    if type(spriteID) ~= "number" or not ids or not ids.Sprite then return nil end
    local ok, name = pcall(function() return ids.Sprite.FromID(spriteID) end)
    return ok and type(name) == "string" and name or nil
end

local function componentSpriteID(component)
    local ok, spriteID = pcall(function() return component.spriteID end)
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
        local spellName = castSpellName(component)
        local destinationName = spellName and known[normalizedSpellName(spellName)] or nil
        if destinationName then
            recognized = recognized + 1
            local colourOK, rgba = pcall(function() return component.rgba end)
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
        pcall(function() component:IterateStaticComponents(enqueue) end)
        pcall(function() component:IterateDynamicComponents(enqueue) end)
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
        local visibleOK, visible = pcall(function() return layer.visible end)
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

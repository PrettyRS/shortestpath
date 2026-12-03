local Inspector = {}
Inspector.__index = Inspector

local MENU_EVENT_ID = "shortestpath_inspect_world_map_menu"
local KEY_EVENT_ID = "shortestpath_inspect_world_map_key"
local LIFECYCLE_EVENT_ID = "shortestpath_inspect_world_map_lifecycle"
local CAPTURE_MODIFIERS = ModifierKey.CONTROL | ModifierKey.SHIFT
local PREFIX = "[ShortestPath map inspect] "
local MAX_DESCENDANTS = 16
local TARGETS = {
    "WORLDMAP_V2__GAME_WORLD",
    "WORLDMAP_V2_UI__MAINWIN",
    "WORLDMAP_V2_UI__YOU_ARE_HERE",
    "WORLDMAP_V2_UI__ZOOM_LEVEL",
    "WORLDMAP_V2_UI__MAPNAME",
    "WORLDMAP_V2_UI__ARROW_WAYPOINT",
    "WORLDMAP_V2_UI__WORLDMAP_OVERLAY",
    "WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER",
}
local COLLECTIONS = {
    [ui.ComponentType.LAYER] = true,
    [ui.ComponentType.PANEL] = true,
    [ui.ComponentType.GRID] = true,
    [ui.ComponentType.PAGED_LAYER] = true,
    [ui.ComponentType.PAGED_CAROUSEL] = true,
    [ui.ComponentType.GROUP_BOX] = true,
}

local function mapName(name)
    return type(name) == "string" and name:upper():find("WORLD_?MAP") ~= nil
end

local function mapOpen()
    local viewport = ui.Interfaces:GetComponent(id.Component.WORLDMAP_V2__GAME_WORLD)
    return viewport ~= nil and viewport.visibleGlobal and viewport.width > 0 and viewport.height > 0
end

local function emit(format, ...)
    log(PREFIX .. string.format(format, ...))
end

local function coordinateText(coordinate)
    if not coordinate then return "unavailable" end
    return string.format("level=%d x=%d z=%d packed=%d", coordinate.level, coordinate.x,
        coordinate.z, coordinate:ToPacked())
end

local function componentText(component)
    local position = component.xyGlobal
    local text = string.format("interface=%d static=%d category=%d dynamic=%d type=%s uiXY=(%s,%s) size=(%s,%s)",
        component.interfaceID, component.staticID, component.categoryID, component.dynamicID,
        tostring(component.type), tostring(position.x), tostring(position.y),
        tostring(component.width), tostring(component.height))
    if component.type == ui.ComponentType.SPRITE then
        text = text .. " sprite=" .. tostring(component.spriteID)
    elseif component.type == ui.ComponentType.LABEL then
        text = text .. " text=" .. string.format("%q", component.content)
    end
    return text
end

local function reportEntry(index, entry)
    emit("entry[%d] source=%s action=%s verb=%q subject=%q extra=%q hash=%s text=%q",
        index, tostring(entry.actionEntryType), tostring(entry.actionType), entry.verbText,
        entry.subjectText, entry.extraText, tostring(entry.subjectHash), entry.fullText)
    local map = entry.mapElementData
    if map then emit("  map element=%s category=%s", tostring(map.mapElementID), tostring(map.categoryID)) end
    local ground = entry.groundData
    if ground then
        emit("  ground x=%s z=%s minimap=%s", tostring(ground.coordGridX), tostring(ground.coordGridZ),
            tostring(ground.fromMiniMap))
    end
    local component = entry.componentData
    if component then
        emit("  op=%s %s", tostring(component.opIndex), componentText(component.component))
    end
end

local function reportVariables()
    for _, domain in ipairs({ "VarClient", "VarPlayer" }) do
        for variableID, name in pairs(id[domain]) do
            if mapName(name) then
                local variable = var[domain].FromID(variableID)
                local value = variable.value
                -- VarType.ValueType.COORDGRID is documented as 22.
                local text = variable.valueType == 22 and coordinateText(value) or tostring(value)
                emit("var %s.%s id=%d type=%s value=%s", domain, name, variableID,
                    tostring(variable.valueType), text)
            end
        end
    end
end

local function reportDescendants(name, root)
    local seen = {}
    local visited, reported = 0, 0
    local limited = false
    local visit
    visit = function(component)
        if not component or not component.visibleGlobal then return false end
        local key = string.format("%d:%d:%d:%d", component.interfaceID, component.staticID,
            component.categoryID, component.dynamicID)
        if seen[key] then return false end
        if visited == MAX_DESCENDANTS then
            limited = true
            return true
        end
        seen[key] = true
        visited = visited + 1
        if component.width > 0 and component.height > 0 then
            reported = reported + 1
            emit("target-child %s %s", name, componentText(component))
        end
        if COLLECTIONS[component.type] then
            component:IterateStaticComponents(visit)
            if not limited then component:IterateDynamicComponents(visit) end
        end
        return limited
    end
    root:IterateStaticComponents(visit)
    if not limited then root:IterateDynamicComponents(visit) end
    emit("target-children %s reported=%d visited=%d%s", name, reported, visited,
        limited and " (child sample limit reached)" or "")
end

local function reportComponents()
    for interfaceID, name in pairs(id.Interface) do
        local upper = name:upper()
        if upper:find("MAP", 1, true) and not upper:find("MINIMAP", 1, true)
            and ui.Interfaces:GetInterface(interfaceID) then
            emit("loaded map interface id=%d name=%s", interfaceID, name)
        end
    end
    -- Report every anchor/control before sampling any descendants. A crowded
    -- legend must never consume the budget for the player pin or zoom label.
    local targets = {}
    for index, name in ipairs(TARGETS) do
        local component = ui.Interfaces:GetComponent(id.Component[name])
        targets[index] = component
        if component then
            emit("target %s visible=%s %s", name, tostring(component.visibleGlobal), componentText(component))
        else
            emit("target %s unloaded", name)
        end
    end
    for index, name in ipairs(TARGETS) do
        local component = targets[index]
        if component and component.visibleGlobal and COLLECTIONS[component.type] then
            reportDescendants(name, component)
        end
    end
end

function Inspector:_Capture(trigger, menu)
    self.mapSeen = true
    self.captureIndex = self.captureIndex + 1
    emit("BEGIN capture=%d trigger=%s entries=%s mapOpen=%s; component positions use UI units, mouse uses pixels",
        self.captureIndex, trigger, menu and tostring(menu.entryCount) or "unavailable", tostring(mapOpen()))
    if Player.IsAvailable() then emit("player %s", coordinateText(Player.GetEntity().coordGrid)) end
    local mouse = Mouse.GetPosition()
    if mouse then emit("mouse pixels=(%s,%s)", tostring(mouse.x), tostring(mouse.y)) end
    if menu then
        for index, entry in ipairs(menu.entries) do reportEntry(index, entry) end
    end
    reportVariables()
    reportComponents()
    if self.getSelectorDiagnostic then
        for line in self.getSelectorDiagnostic():gmatch("[^\r\n]+") do emit("selector %s", line) end
    end
    emit("END; Ctrl+Shift+F8 captures again while the map is open")
    self.onCaptured(self.captureIndex)
end

function Inspector.new(onCaptured, onStopped, getSelectorDiagnostic)
    local self = setmetatable({
        active = false, mapSeen = false, captureIndex = 0,
        onCaptured = onCaptured, onStopped = onStopped,
        getSelectorDiagnostic = getSelectorDiagnostic,
    }, Inspector)
    Event.MiniMenuOpened.Subscribe(MENU_EVENT_ID, function(event)
        if self.active and mapOpen() then self:_Capture("MiniMenuOpened", event.miniMenu) end
    end)
    Event.KeyDown.Subscribe(KEY_EVENT_ID, function(event)
        if self.active and event.gameKey == GameKey.F8 and not event.isRepeat
            and event.modifiers == CAPTURE_MODIFIERS and mapOpen() then
            self:_Capture("Ctrl+Shift+F8")
        end
    end)
    Event.Logic.Subscribe(LIFECYCLE_EVENT_ID, function()
        if not self.active then return end
        if mapOpen() then
            self.mapSeen = true
        elseif self.mapSeen then
            self.active = false
            self.mapSeen = false
            self.onStopped()
        end
    end)
    return self
end

function Inspector:Arm()
    self.active = true
    self.mapSeen = false
    self.captureIndex = 0
end

function Inspector:Destroy()
    self.active = false
    self.mapSeen = false
    Event.MiniMenuOpened.Unsubscribe(MENU_EVENT_ID)
    Event.KeyDown.Unsubscribe(KEY_EVENT_ID)
    Event.Logic.Unsubscribe(LIFECYCLE_EVENT_ID)
end

return Inspector

local Probe = require("src/world_map_probe")
local Filters = require("src/world_map_diagnostic_filters")

local Snapshot = {}
local MAX_DESCENDANTS = 16
local MAX_LANDMARK_VISITS = 256
local MAX_LANDMARK_CANDIDATES = 32
local LANDMARK_ROOTS = {
    WORLDMAP_V2__GAME_WORLD = true,
    WORLDMAP_V2_UI__WORLDMAP_OVERLAY = true,
    WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER = true,
}
local ANCHOR_ROOTS = { "WORLDMAP_V2_UI__YOU_ARE_HERE", "WORLDMAP_V2_UI__ARROW_WAYPOINT" }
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

local function mapName(name)
    return type(name) == "string" and name:upper():find("WORLD_?MAP") ~= nil
end

local function coordinateText(coordinate)
    if not coordinate then return "unavailable" end
    return string.format(
        "level=%d x=%d z=%d packed=%d",
        coordinate.level,
        coordinate.x,
        coordinate.z,
        coordinate:ToPacked()
    )
end

local function componentText(component)
    local position = component.xyGlobal
    local text = string.format(
        "interface=%d static=%d category=%d dynamic=%d type=%s uiXY=(%s,%s) size=(%s,%s)",
        component.interfaceID,
        component.staticID,
        component.categoryID,
        component.dynamicID,
        tostring(component.type),
        tostring(position.x),
        tostring(position.y),
        tostring(component.width),
        tostring(component.height)
    )
    if Probe.IsCollection(component.type) then
        text = text
            .. string.format(
                " scrollable=%s scrollXY=(%s,%s) scrollSize=(%s,%s)",
                tostring(component.scrollable),
                tostring(component.scrollX),
                tostring(component.scrollY),
                tostring(component.scrollWidth),
                tostring(component.scrollHeight)
            )
    end
    if component.type == ui.ComponentType.SPRITE then
        text = text .. " sprite=" .. tostring(component.spriteID)
    elseif component.type == ui.ComponentType.LABEL then
        text = text .. " text=" .. string.format("%q", component.content)
    end
    return text
end

local function reportEntry(index, entry)
    Probe.Emit(
        "entry[%d] source=%s action=%s verb=%q subject=%q extra=%q hash=%s text=%q",
        index,
        tostring(entry.actionEntryType),
        tostring(entry.actionType),
        entry.verbText,
        entry.subjectText,
        entry.extraText,
        tostring(entry.subjectHash),
        entry.fullText
    )
    local map = entry.mapElementData
    if map then Probe.Emit("  map element=%s category=%s", tostring(map.mapElementID), tostring(map.categoryID)) end
    local ground = entry.groundData
    if ground then
        Probe.Emit(
            "  ground x=%s z=%s minimap=%s",
            tostring(ground.coordGridX),
            tostring(ground.coordGridZ),
            tostring(ground.fromMiniMap)
        )
    end
    local component = entry.componentData
    if component then
        Probe.Emit("  op=%s %s", tostring(component.opIndex), componentText(component.component))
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
                Probe.Emit(
                    "var %s.%s id=%d type=%s value=%s",
                    domain,
                    name,
                    variableID,
                    tostring(variable.valueType),
                    text
                )
            end
        end
    end
end

local componentKey = Probe.ComponentKey

local function reportDescendants(name, root)
    local seen = {}
    local visited, reported = 0, 0
    local limited = false
    local visit
    visit = function(component)
        if not component or not component.visibleGlobal then return false end
        local key = componentKey(component)
        if seen[key] then return false end
        if visited == MAX_DESCENDANTS then
            limited = true
            return true
        end
        seen[key] = true
        visited = visited + 1
        if component.width > 0 and component.height > 0 then
            reported = reported + 1
            Probe.Emit("target-child %s %s", name, componentText(component))
        end
        if Probe.IsCollection(component.type) then
            component:IterateStaticComponents(visit)
            if not limited then component:IterateDynamicComponents(visit) end
        end
        return limited
    end
    root:IterateStaticComponents(visit)
    if not limited then root:IterateDynamicComponents(visit) end
    Probe.Emit(
        "target-children %s reported=%d visited=%d%s",
        name,
        reported,
        visited,
        limited and " (child sample limit reached)" or ""
    )
end

local function reportLandmarks(targets)
    if not targets then
        targets = {}
        for name in pairs(LANDMARK_ROOTS) do
            targets[name] = ui.Interfaces:GetComponent(id.Component[name])
        end
    end
    local viewport = targets.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER or targets.WORLDMAP_V2__GAME_WORLD
    if not viewport.visibleGlobal or viewport.width <= 0 or viewport.height <= 0 then
        viewport = targets.WORLDMAP_V2__GAME_WORLD
    end
    local origin = viewport.xyGlobal
    local right, bottom = origin.x + viewport.width, origin.y + viewport.height
    local queue, seen, excluded = {}, {}, {}
    local roots, visited, candidates, skipped = 0, 0, 0, 0
    local limitReason

    for _, name in ipairs(TARGETS) do
        local combinedID = id.Component[name]
        if not LANDMARK_ROOTS[name] and combinedID then excluded[combinedID] = true end
        local component = targets[name]
        if LANDMARK_ROOTS[name] and component and component.visibleGlobal and Probe.IsCollection(component.type) then
            local key = componentKey(component)
            if not seen[key] then
                seen[key] = true
                queue[#queue + 1] = component
                roots = roots + 1
            end
        end
    end

    local parentKey
    local function visit(component)
        visited = visited + 1
        if visited == MAX_LANDMARK_VISITS then limitReason = "visits" end
        if not component.visibleGlobal then return limitReason ~= nil end
        local key = componentKey(component)
        if seen[key] then return limitReason ~= nil end
        seen[key] = true
        -- Skip whole known control subtrees, not individual tooltip sprites.
        if excluded[(component.interfaceID << 16) | component.staticID] then
            skipped = skipped + 1
            return limitReason ~= nil
        end
        if Probe.IsCollection(component.type) then
            -- Zero-sized containers can still have visible map children.
            queue[#queue + 1] = component
        elseif
            (
                component.type == ui.ComponentType.SPRITE
                or (component.type == ui.ComponentType.LABEL and component.content ~= "")
            )
            and component.width > 0
            and component.height > 0
        then
            local xy = component.xyGlobal
            if
                xy.x < right
                and xy.y < bottom
                and xy.x + component.width > origin.x
                and xy.y + component.height > origin.y
            then
                Probe.Emit("landmark-candidate parent=%s %s", parentKey, componentText(component))
                candidates = candidates + 1
                if candidates == MAX_LANDMARK_CANDIDATES then limitReason = "candidates" end
            end
        end
        return limitReason ~= nil
    end

    -- Breadth-first traversal reaches sibling landmarks before deep UI branches.
    -- All roots share identity and work budgets, including hidden/duplicate callbacks.
    local head = 1
    while head <= #queue and not limitReason do
        local component = queue[head]
        head = head + 1
        parentKey = componentKey(component)
        component:IterateStaticComponents(visit)
        if not limitReason then component:IterateDynamicComponents(visit) end
    end
    Probe.Emit(
        "landmark-summary roots=%d visited=%d candidates=%d skippedSubtrees=%d limit=%s",
        roots,
        visited,
        candidates,
        skipped,
        limitReason or "none"
    )
end

local function reportComponents()
    for interfaceID, name in pairs(id.Interface) do
        local upper = name:upper()
        if
            upper:find("MAP", 1, true)
            and not upper:find("MINIMAP", 1, true)
            and ui.Interfaces:GetInterface(interfaceID)
        then
            Probe.Emit("loaded map interface id=%d name=%s", interfaceID, name)
        end
    end
    -- Report every anchor/control before sampling any descendants. A crowded
    -- legend must never consume the budget for the player pin or zoom label.
    local targets = {}
    for _, name in ipairs(TARGETS) do
        local component = ui.Interfaces:GetComponent(id.Component[name])
        targets[name] = component
        if component then
            Probe.Emit("target %s visible=%s %s", name, tostring(component.visibleGlobal), componentText(component))
        else
            Probe.Emit("target %s unloaded", name)
        end
    end
    for _, name in ipairs(ANCHOR_ROOTS) do
        local component = targets[name]
        if component and component.visibleGlobal and Probe.IsCollection(component.type) then
            reportDescendants(name, component)
        end
    end
    return targets
end

function Snapshot.Capture(index, trigger, menu, enabled, getSelectorDiagnostic)
    Probe.Emit(
        "BEGIN capture=%d trigger=%s entries=%s mapOpen=%s; component positions use UI units, mouse uses pixels",
        index,
        trigger,
        menu and tostring(menu.entryCount) or "unavailable",
        tostring(Probe.MapOpen())
    )
    local projection = enabled("mapDiagnosticProjection")
    local trace = enabled("mapDiagnosticTrace")
    if projection then
        if Player.IsAvailable() then Probe.Emit("player %s", coordinateText(Player.GetEntity().coordGrid)) end
        local mouse = Mouse.GetPosition()
        if mouse then Probe.Emit("mouse pixels=(%s,%s)", tostring(mouse.x), tostring(mouse.y)) end
    end
    if enabled("mapDiagnosticMenu") and menu then
        for entryIndex, entry in ipairs(menu.entries) do
            reportEntry(entryIndex, entry)
        end
    end
    if enabled("mapDiagnosticVariables") then reportVariables() end
    local targets
    if enabled("mapDiagnosticComponents") then targets = reportComponents() end
    if enabled("mapDiagnosticLandmarks") then reportLandmarks(targets) end
    if getSelectorDiagnostic and (projection or trace) then
        for line in getSelectorDiagnostic(projection, trace):gmatch("[^\r\n]+") do
            Probe.Emit("selector %s", line)
        end
    end
    Probe.Emit("END; Ctrl+Shift+F8 captures again while the map is open")
end

function Snapshot.NewSession(onCaptured, onStopped, getSelectorDiagnostic, getFilter)
    local defaults = {}
    for _, filter in ipairs(Filters) do
        defaults[filter.key] = filter.default
    end
    local session = {
        kind = "snapshot",
        captureIndex = 0,
        mapSeen = false,
        onCaptured = onCaptured,
        onStopped = onStopped,
    }
    local function enabled(key)
        if getFilter then return getFilter(key) end
        return defaults[key]
    end
    function session:Capture(trigger, menu)
        self.mapSeen = true
        self.captureIndex = self.captureIndex + 1
        Snapshot.Capture(self.captureIndex, trigger, menu, enabled, getSelectorDiagnostic)
        self.onCaptured(self.captureIndex)
    end
    function session:OnMenu(event)
        if Probe.MapOpen() then self:Capture("MiniMenuOpened", event.miniMenu) end
        return false
    end
    function session:OnKey()
        if Probe.MapOpen() then self:Capture("Ctrl+Shift+F8") end
        return false
    end
    function session:OnLogic()
        if Probe.MapOpen() then
            self.mapSeen = true
        elseif self.mapSeen then
            self.mapSeen = false
            self.onStopped()
            return true
        end
        return false
    end
    return session
end

return Snapshot

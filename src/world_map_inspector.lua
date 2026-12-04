local Inspector = {}
Inspector.__index = Inspector

local diagnosticFilters = require("src/world_map_diagnostic_filters")
local POITracker = require("src/world_map_poi_tracker")
local POIDefinitions = require("src/world_map_element_inspector")
local Coordinates = require("src/coordinates")
local MapCoordinates = require("src/world_map_coordinates")
local defaultFilters = {}
for _, filter in ipairs(diagnosticFilters) do defaultFilters[filter.key] = filter.default end

local MENU_EVENT_ID = "shortestpath_inspect_world_map_menu"
local KEY_EVENT_ID = "shortestpath_inspect_world_map_key"
local LIFECYCLE_EVENT_ID = "shortestpath_inspect_world_map_lifecycle"
local CAPTURE_MODIFIERS = ModifierKey.CONTROL | ModifierKey.SHIFT
local PREFIX = "[ShortestPath map inspect] "
local MAX_DESCENDANTS = 16
local MAX_LANDMARK_VISITS = 256
local MAX_LANDMARK_CANDIDATES = 32
local POI_SAMPLE_INTERVAL = 10
local POI_DURATION = 15 * 50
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
    if COLLECTIONS[component.type] then
        text = text .. string.format(" scrollable=%s scrollXY=(%s,%s) scrollSize=(%s,%s)",
            tostring(component.scrollable), tostring(component.scrollX), tostring(component.scrollY),
            tostring(component.scrollWidth), tostring(component.scrollHeight))
    end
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

local function componentKey(component)
    return string.format("%d:%d:%d:%d", component.interfaceID, component.staticID,
        component.categoryID, component.dynamicID)
end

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

local function reportLandmarks(targets)
    if not targets then
        targets = {}
        for name in pairs(LANDMARK_ROOTS) do
            targets[name] = ui.Interfaces:GetComponent(id.Component[name])
        end
    end
    local viewport = targets.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
        or targets.WORLDMAP_V2__GAME_WORLD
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
        if LANDMARK_ROOTS[name] and component and component.visibleGlobal and COLLECTIONS[component.type] then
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
        if COLLECTIONS[component.type] then
            -- Zero-sized containers can still have visible map children.
            queue[#queue + 1] = component
        elseif (component.type == ui.ComponentType.SPRITE
            or (component.type == ui.ComponentType.LABEL and component.content ~= ""))
            and component.width > 0 and component.height > 0 then
            local xy = component.xyGlobal
            if xy.x < right and xy.y < bottom
                and xy.x + component.width > origin.x and xy.y + component.height > origin.y then
                emit("landmark-candidate parent=%s %s", parentKey, componentText(component))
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
    emit("landmark-summary roots=%d visited=%d candidates=%d skippedSubtrees=%d limit=%s",
        roots, visited, candidates, skipped, limitReason or "none")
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
    for _, name in ipairs(TARGETS) do
        local component = ui.Interfaces:GetComponent(id.Component[name])
        targets[name] = component
        if component then
            emit("target %s visible=%s %s", name, tostring(component.visibleGlobal), componentText(component))
        else
            emit("target %s unloaded", name)
        end
    end
    for _, name in ipairs(ANCHOR_ROOTS) do
        local component = targets[name]
        if component and component.visibleGlobal and COLLECTIONS[component.type] then
            reportDescendants(name, component)
        end
    end
    return targets
end

local function enabled(self, key)
    if self.getFilter then return self.getFilter(key) end
    return defaultFilters[key]
end

function Inspector:_Capture(trigger, menu)
    self.mapSeen = true
    self.captureIndex = self.captureIndex + 1
    emit("BEGIN capture=%d trigger=%s entries=%s mapOpen=%s; component positions use UI units, mouse uses pixels",
        self.captureIndex, trigger, menu and tostring(menu.entryCount) or "unavailable", tostring(mapOpen()))
    local projection = enabled(self, "mapDiagnosticProjection")
    local trace = enabled(self, "mapDiagnosticTrace")
    if projection then
        if Player.IsAvailable() then emit("player %s", coordinateText(Player.GetEntity().coordGrid)) end
        local mouse = Mouse.GetPosition()
        if mouse then emit("mouse pixels=(%s,%s)", tostring(mouse.x), tostring(mouse.y)) end
    end
    if enabled(self, "mapDiagnosticMenu") and menu then
        for index, entry in ipairs(menu.entries) do reportEntry(index, entry) end
    end
    if enabled(self, "mapDiagnosticVariables") then reportVariables() end
    local targets
    if enabled(self, "mapDiagnosticComponents") then targets = reportComponents() end
    if enabled(self, "mapDiagnosticLandmarks") then reportLandmarks(targets) end
    if self.getSelectorDiagnostic and (projection or trace) then
        for line in self.getSelectorDiagnostic(projection, trace):gmatch("[^\r\n]+") do
            emit("selector %s", line)
        end
    end
    emit("END; Ctrl+Shift+F8 captures again while the map is open")
    self.onCaptured(self.captureIndex)
end

function Inspector:_StopSpriteQuery(reason)
    if not self.spriteQuery then return end
    local onStatus = self.spriteQueryStatus
    self.spriteQuery, self.spriteQueryStatus, self.spriteQueryMapSeen = nil, nil, nil
    if onStatus then onStatus("POI sprite query stopped (" .. reason .. ").") end
end

function Inspector:_QueryPOISprites()
    local summary = POITracker.FindSprites()
    if not self.spriteQueryStatus then return end
    if summary.limit ~= "none" then
        self.spriteQueryStatus("POI sprite query incomplete (" .. summary.limit .. "). See poi-sprite-summary.")
    else
        self.spriteQueryStatus(string.format(
            "POI sprite query complete: %d map-area, %d outside-map matches. Ctrl+Shift+F8 queries again.",
            summary.mapMatches, summary.outsideMapMatches))
    end
end

function Inspector:FindPOISprites(onStatus)
    self.targetMeasurement = nil
    self:_FinishPOIs("sprite-query-mode")
    self:_StopSpriteQuery("restarted")
    self.active, self.mapSeen = false, false
    self.spriteQuery, self.spriteQueryStatus, self.spriteQueryMapSeen = true, onStatus, false
    if onStatus then
        onStatus("POI sprite query armed. Open the map, let it settle, then press Ctrl+Shift+F8. No flashing is required.")
    end
end

function Inspector:FindPOIDefinitions(onStatus)
    self.targetMeasurement = nil
    self:_FinishPOIs("definition-query-mode")
    self:_StopSpriteQuery("definition-query-mode")
    self.active, self.mapSeen = false, false
    local summary = POIDefinitions.Run()
    if not onStatus then return end
    if summary.limit == "unavailable" then
        onStatus("POI definition query unavailable. Marker coordinates are not exposed by map-element definitions. "
            .. "See poi-definition-summary.")
    elseif summary.limit ~= "none" then
        onStatus(string.format(
            "POI definition query partial (%s): %d matches in %d scanned definitions; total unknown. "
                .. "%d known map-link IDs found by lookup; %d complete base/_RS3 pairs observed (%d reported), "
                .. "%d companion definitions. Marker coordinates are not exposed. See poi-definition-summary.",
            summary.limit, summary.matchedScanned, summary.visited, summary.knownFound,
            summary.pairsFound, summary.pairsReported, summary.counterparts))
    else
        onStatus(string.format(
            "POI definition query complete: %d matching map-element definitions (%d known map-link IDs found; "
                .. "%d complete base/_RS3 pairs, %d reported; %d companion definitions). "
                .. "Marker coordinates are not exposed. See poi-definition-summary.",
            summary.matches, summary.knownFound, summary.pairsFound, summary.pairsReported, summary.counterparts))
    end
end

function Inspector:_FinishPOIs(reason)
    local tracker = self.poiTracker
    if not tracker then return end
    local onStatus = self.poiStatus
    self.poiTracker, self.poiStatus = nil, nil
    self.poiTick, self.poiStartTick, self.poiNextSample = nil, nil, nil
    self.poiMapSeen = nil
    tracker:Finish(reason)
    if onStatus then
        onStatus("POI tracking finished (" .. reason .. "). Copy the poi-* console lines.")
    end
end

function Inspector:_PollPOIs(event)
    local tick = event and event.logicTick or (self.poiTick or 0) + 1
    self.poiTick = tick
    if not mapOpen() then
        if self.poiMapSeen then self:_FinishPOIs("map-closed") end
        return
    end
    self.poiMapSeen = true
    if self.poiTracker.samples == 0 then return end
    if not self.poiStartTick then
        self.poiStartTick, self.poiNextSample = tick, tick + POI_SAMPLE_INTERVAL
    end
    local expired = tick - self.poiStartTick >= POI_DURATION
    if tick < self.poiNextSample and not expired then return end
    self.poiNextSample = tick + POI_SAMPLE_INTERVAL
    local tracker = self.poiTracker
    if not tracker:Sample() then
        self:_FinishPOIs(tracker.limit)
    elseif expired then
        self:_FinishPOIs("duration")
    end
end

function Inspector:_BeginPOIs()
    local tracker = self.poiTracker
    if not tracker:Sample() then
        self:_FinishPOIs(tracker.limit)
        return
    end
    -- If no logic tick has arrived since arming, the next one anchors the timer.
    self.poiStartTick = self.poiTick
    self.poiNextSample = self.poiTick and self.poiTick + POI_SAMPLE_INTERVAL or nil
    if self.poiStatus then
        self.poiStatus("POI baseline captured. Toggle one POI type, then pan; Ctrl+Shift+F8 finishes early.")
    end
end

function Inspector:TrackPOIs(onStatus)
    self.targetMeasurement = nil
    self:_StopSpriteQuery("tracking-mode")
    self:_FinishPOIs("restarted")
    self.active, self.mapSeen = false, false
    self.poiTracker = POITracker.new()
    self.poiStatus = onStatus
    self.poiMapSeen = false
    if onStatus then
        onStatus("POI tracking armed. Open the map, wait for it to settle, then press Ctrl+Shift+F8 for the baseline.")
    end
end

local function validTile(coordinate)
    if not coordinate or (type(coordinate) ~= "table" and type(coordinate) ~= "userdata") then return false end
    local x, z, level = coordinate.x, coordinate.z, coordinate.level
    return type(x) == "number" and type(z) == "number" and type(level) == "number"
        and math.tointeger(x) ~= nil and math.tointeger(z) ~= nil and math.tointeger(level) ~= nil
        and x >= Coordinates.MIN_WORLD_COORDINATE and x <= Coordinates.MAX_WORLD_COORDINATE
        and z >= Coordinates.MIN_WORLD_COORDINATE and z <= Coordinates.MAX_WORLD_COORDINATE
        and level >= 0 and level <= 3
end

function Inspector:MeasureTargeting(onStatus, getPlayerTile)
    self:_FinishPOIs("target-measurement-mode")
    self:_StopSpriteQuery("target-measurement-mode")
    self.active, self.mapSeen = false, false
    self.targetMeasurement = { onStatus = onStatus, getPlayerTile = getPlayerTile, selections = 0 }
    onStatus("Target measurement armed. Select a map destination, then close the map, stand on the tile you intended, "
        .. "and press Ctrl+Shift+F8.")
end

function Inspector:RecordDestination(coordinate)
    local measurement = self.targetMeasurement
    if not measurement then return end
    -- Retain the pick, not a planner-adjusted endpoint or a native coordinate wrapper.
    measurement.selected = { x = coordinate.x, z = coordinate.z, level = coordinate.level }
    measurement.selections = measurement.selections + 1
    measurement.diagnostic = self.getSelectorDiagnostic and self.getSelectorDiagnostic(true, true) or ""
    measurement.onStatus("Map destination saved. Close the map and walk to the tile you meant, not the route endpoint. "
        .. "Stand there and press Ctrl+Shift+F8.")
end

function Inspector:_CaptureIntendedTile()
    local measurement = self.targetMeasurement
    local selected = measurement.selected
    if not selected then
        measurement.onStatus("Select a map destination first, then stand on the intended tile and press Ctrl+Shift+F8.")
        return
    end
    local intended, physical = measurement.getPlayerTile()
    if not validTile(intended) then
        measurement.onStatus("Player/source tile unavailable. Wait until logged in and world mapping is ready, "
            .. "then press Ctrl+Shift+F8 again.")
        return
    end
    local selectedX, selectedZ = MapCoordinates.ToSurface(selected.x, selected.z)
    local intendedX, intendedZ = MapCoordinates.ToSurface(intended.x, intended.z)
    local dx, dz = intendedX - selectedX, intendedZ - selectedZ
    local sameLevel = intended.level == selected.level
    emit("target-compare BEGIN selection=%d coordinates=(x,z,level) delta=intended-minus-selected",
        measurement.selections)
    emit("target-compare selected source=(%d,%d,%d) display=(%d,%d,%d)",
        selected.x, selected.z, selected.level, selectedX, selectedZ, selected.level)
    emit("target-compare intended source=(%d,%d,%d) display=(%d,%d,%d)",
        intended.x, intended.z, intended.level, intendedX, intendedZ, intended.level)
    if validTile(physical) then
        emit("target-compare player physical=(%d,%d,%d)", physical.x, physical.z, physical.level)
    end
    emit("target-compare delta source=(%+d,%+d,%+d) display=(%+d,%+d) sameLevel=%s",
        intended.x - selected.x, intended.z - selected.z, intended.level - selected.level, dx, dz,
        tostring(sameLevel))
    for line in measurement.diagnostic:gmatch("[^\r\n]+") do emit("target-compare dispatch %s", line) end
    emit("target-compare END")
    self.targetMeasurement = nil
    measurement.onStatus(string.format(
        "Target comparison captured: east %+d, north %+d tiles%s. Copy the target-compare console lines.",
        dx, dz, sameLevel and "" or "; different levels, not a map-offset calibration"))
end

function Inspector.new(onCaptured, onStopped, getSelectorDiagnostic, getFilter)
    local self = setmetatable({
        active = false, mapSeen = false, captureIndex = 0,
        onCaptured = onCaptured, onStopped = onStopped,
        getSelectorDiagnostic = getSelectorDiagnostic, getFilter = getFilter,
    }, Inspector)
    Event.MiniMenuOpened.Subscribe(MENU_EVENT_ID, function(event)
        if self.active and mapOpen() then self:_Capture("MiniMenuOpened", event.miniMenu) end
    end)
    Event.KeyDown.Subscribe(KEY_EVENT_ID, function(event)
        if event.gameKey ~= GameKey.F8 or event.isRepeat or event.modifiers ~= CAPTURE_MODIFIERS then return end
        if self.targetMeasurement then
            self:_CaptureIntendedTile()
            return
        end
        if self.spriteQuery then
            if mapOpen() then
                self.spriteQueryMapSeen = true
                self:_QueryPOISprites()
            elseif self.spriteQueryMapSeen then
                self:_StopSpriteQuery("map-closed")
            end
            return
        end
        if self.poiTracker then
            if not mapOpen() then
                if self.poiMapSeen then self:_FinishPOIs("map-closed") end
                return
            end
            self.poiMapSeen = true
            if self.poiTracker.samples == 0 then
                self:_BeginPOIs()
            else
                local reason = "shortcut"
                if not self.poiTracker:Sample() then reason = self.poiTracker.limit end
                self:_FinishPOIs(reason)
            end
        elseif self.active and mapOpen() then
            self:_Capture("Ctrl+Shift+F8")
        end
    end)
    Event.Logic.Subscribe(LIFECYCLE_EVENT_ID, function(event)
        if self.targetMeasurement then return end
        if self.spriteQuery then
            if mapOpen() then
                self.spriteQueryMapSeen = true
            elseif self.spriteQueryMapSeen then
                self:_StopSpriteQuery("map-closed")
            end
            return
        end
        if self.poiTracker then self:_PollPOIs(event); return end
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
    self.targetMeasurement = nil
    self:_StopSpriteQuery("snapshot-mode")
    self:_FinishPOIs("snapshot-mode")
    self.active = true
    self.mapSeen = false
    self.captureIndex = 0
end

function Inspector:Destroy()
    self.targetMeasurement = nil
    self.active = false
    self.mapSeen = false
    self.poiTracker, self.poiStatus = nil, nil
    self.poiTick, self.poiStartTick, self.poiNextSample = nil, nil, nil
    self.poiMapSeen = nil
    self.spriteQuery, self.spriteQueryStatus, self.spriteQueryMapSeen = nil, nil, nil
    Event.MiniMenuOpened.Unsubscribe(MENU_EVENT_ID)
    Event.KeyDown.Unsubscribe(KEY_EVENT_ID)
    Event.Logic.Unsubscribe(LIFECYCLE_EVENT_ID)
end

return Inspector

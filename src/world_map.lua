local Coordinates = require("src/coordinates")
local WorldMapOverlay = require("src/world_map_overlay")
local MapCoordinates = require("src/world_map_coordinates")

local WorldMap = {}
WorldMap.__index = WorldMap

local VIEWPORT_ID = id.Component.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
local MAP_NAME_ID = id.Component.WORLDMAP_V2_UI__MAPNAME
local PLAYER_PIN_ID = id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE
local CANVAS_ID = id.Component.WORLDMAP_V2__GAME_WORLD
local INTERFACE_ID = VIEWPORT_ID >> 16
local VIEWPORT_STATIC_ID = VIEWPORT_ID & 0xFFFF
local MAP_NAME_STATIC_ID = MAP_NAME_ID & 0xFFFF
local PLAYER_PIN_STATIC_ID = PLAYER_PIN_ID & 0xFFFF
local PIN_SPRITE_ID = 22446
local LIFECYCLE_ID = "shortestpath_world_map_lifecycle"
local MENU_ID = "shortestpath_world_map_destination"
local RESIZE_ID = "shortestpath_world_map_resize"
local HOVER_ID = "shortestpath_world_map_hover"
local INPUT_ID = "shortestpath_world_map_input"
local FOCUS_ID = "shortestpath_world_map_focus"
local TRACE_LIMIT = 16
local TRACE_SETTLE_FRAMES = 8

local function subscribeHover(self, viewport)
    viewport:Subscribe(ui.Hook.ONMOUSEOVER, HOVER_ID, self.hover)
    viewport:Subscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID, self.hover)
    viewport:Subscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID, self.leave)
end

local function subscribeInput(self, component)
    component:Subscribe(ui.Hook.ONCLICK, INPUT_ID, self.panStart)
    component:Subscribe(ui.Hook.ONHOLD, INPUT_ID, self.panMove)
    component:Subscribe(ui.Hook.ONRELEASE, INPUT_ID, self.panEnd)
    component:Subscribe(ui.Hook.ONSCROLLWHEEL, INPUT_ID, self.zoom)
end

local function unsubscribeInput(self, component)
    -- Recreate only our named slots if a native rebuild cleared the hooks.
    subscribeInput(self, component)
    component:Unsubscribe(ui.Hook.ONCLICK, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONHOLD, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONRELEASE, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONSCROLLWHEEL, INPUT_ID)
end

local function inputPoint(component, x, y)
    local combinedID = (component.interfaceID << 16) | component.staticID
    if (combinedID ~= VIEWPORT_ID and combinedID ~= CANVAS_ID)
        or component.categoryID ~= -1 or component.dynamicID ~= -1 then
        return nil
    end
    local origin = component.xyGlobal
    return origin.x + x, origin.y + y
end

local function inside(viewport, x, y)
    local origin = viewport.xyGlobal
    return x >= origin.x and y >= origin.y
        and x < origin.x + viewport.width and y < origin.y + viewport.height
end

local function diagnosticNumber(value)
    if type(value) ~= "number" then return "unavailable" end
    return string.format("%.3f", value)
end

local function traceText(sample)
    return string.format(
        "trace phase=%s frame=%d source=%s:%s inputUI=(%s,%s) mouseUI=(%s,%s) pinUI=(%s,%s) arrow=%s "
            .. "player=(%s,%s,%s) zoom=%s estimateOrigin=(%s,%s) units=%s errorUI=(%s,%s)",
        sample.phase, sample.frame, tostring(sample.interfaceID), tostring(sample.staticID),
        diagnosticNumber(sample.inputX), diagnosticNumber(sample.inputY),
        diagnosticNumber(sample.mouseX), diagnosticNumber(sample.mouseY),
        diagnosticNumber(sample.pinX), diagnosticNumber(sample.pinY), tostring(sample.arrow),
        diagnosticNumber(sample.playerX), diagnosticNumber(sample.playerZ), diagnosticNumber(sample.playerLevel),
        diagnosticNumber(sample.zoom), diagnosticNumber(sample.mapX), diagnosticNumber(sample.mapZ),
        diagnosticNumber(sample.units), diagnosticNumber(sample.errorX), diagnosticNumber(sample.errorY))
end

local function surface()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    if not interface then return nil end
    local viewport = interface:GetComponent(VIEWPORT_STATIC_ID)
    if not viewport or not viewport.visibleGlobal or viewport.width <= 0 or viewport.height <= 0 then return nil end
    local name = interface:GetComponent(MAP_NAME_STATIC_ID)
    if not name or name.type ~= ui.ComponentType.LABEL or not name.visibleGlobal
        or name.content ~= "RuneScape Surface" then
        return nil
    end
    return interface, viewport
end

local function readConfigs(namespace)
    local focus = namespace.WORLDMAP_FOCUS
    return namespace.WORLDMAP_PLAYER_COORD.value, namespace.WORLDMAP_ZOOM.value, focus and focus.value
end

local function mapVariables()
    local namespace = var and var.VarClient
    if not namespace then return nil end
    local ok, player, zoom, focus = pcall(readConfigs, namespace)
    if ok then return player, zoom, focus end
    return nil
end

local function validPlayer(coordinate)
    if not coordinate or (type(coordinate) ~= "table" and type(coordinate) ~= "userdata")
        or type(coordinate.x) ~= "number" or type(coordinate.z) ~= "number"
        or type(coordinate.level) ~= "number" then
        return false
    end
    local x, z, level = coordinate.x, coordinate.z, coordinate.level
    return math.tointeger(x) ~= nil and math.tointeger(z) ~= nil and math.tointeger(level) ~= nil
        and x >= Coordinates.MIN_WORLD_COORDINATE and x <= Coordinates.MAX_WORLD_COORDINATE
        and z >= Coordinates.MIN_WORLD_COORDINATE and z <= Coordinates.MAX_WORLD_COORDINATE
        and level >= 0 and level <= 3 and (x ~= 0 or z ~= 0)
end

local function selectDestination(self, coordinate, generation)
    if self.destroyed or self.generation ~= generation or not Player.IsAvailable() then return end
    if not surface() then return end
    local player = mapVariables()
    if validPlayer(player) then self.onDestination(coordinate) end
end

function WorldMap:_RecordTrace(phase, component, x, y, restart)
    local sample
    if restart then
        self.traceCount, self.traceHead = 0, 0
        self.traceInitial = self.traceInitial or {}
        sample = self.traceInitial
    else
        self.traceHead = self.traceHead % TRACE_LIMIT + 1
        self.traceCount = math.min(self.traceCount + 1, TRACE_LIMIT)
        sample = self.trace[self.traceHead] or {}
        self.trace[self.traceHead] = sample
    end
    sample.phase, sample.frame = phase, self.logicFrames
    sample.interfaceID, sample.staticID = nil, nil
    sample.inputX, sample.inputY, sample.mouseX, sample.mouseY = nil, nil, nil, nil
    if component then
        sample.interfaceID, sample.staticID = component.interfaceID, component.staticID
        if x ~= nil and y ~= nil then sample.inputX, sample.inputY = inputPoint(component, x, y) end
    end
    if Mouse.IsAvailable() and self.scaleX and self.scaleY then
        local mouse = Mouse.GetPosition()
        if mouse then sample.mouseX, sample.mouseY = mouse.x / self.scaleX, mouse.y / self.scaleY end
    end
    local player, zoom = mapVariables()
    sample.playerX, sample.playerZ, sample.playerLevel = nil, nil, nil
    sample.errorX, sample.errorY = nil, nil
    if validPlayer(player) then
        sample.playerX, sample.playerZ, sample.playerLevel = player.x, player.z, player.level
        if self.mapX and self.mapUnits and self.pinX then
            local playerX, playerZ = MapCoordinates.ToSurface(player.x, player.z)
            sample.errorX = (playerX - self.mapX) * self.mapUnits - self.pinX
            sample.errorY = (self.mapZ - playerZ) * self.mapUnits - self.pinY
        end
    end
    sample.pinX, sample.pinY, sample.arrow = self.pinX, self.pinY, self.arrow == true
    sample.zoom, sample.mapX, sample.mapZ, sample.units = zoom, self.mapX, self.mapZ, self.mapUnits
    if phase ~= "frame" then self.traceTicks = TRACE_SETTLE_FRAMES end
end

function WorldMap:_ResetProjection(reason)
    self.mapX, self.mapZ, self.mapUnits = nil, nil, nil
    self.nativeMapX, self.nativeMapZ = nil, nil
    self.mapAnchorX, self.mapAnchorZ, self.mapMotionX, self.mapMotionY = nil, nil, nil, nil
    self.panX, self.panY, self.panStartX, self.panStartY = nil, nil, nil, nil
    self.panBaseMotionX, self.panBaseMotionY = nil, nil
    self.tracked = false
    self.projectionMode = "unavailable"
    self.projectionReason = reason
end

function WorldMap:_Detach()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    local viewport = interface and interface:GetComponent(VIEWPORT_STATIC_ID)
    self.overlay:Detach(viewport)
    if self.viewport and viewport then
        subscribeHover(self, viewport)
        viewport:Unsubscribe(ui.Hook.ONMOUSEOVER, HOVER_ID)
        viewport:Unsubscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID)
        viewport:Unsubscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID)
        unsubscribeInput(self, viewport)
    end
    local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
    if self.canvas and canvas then unsubscribeInput(self, canvas) end
    self.interface, self.viewport, self.canvas = nil, nil, nil
    self.scaleX, self.scaleY = nil, nil
    self.viewportX, self.viewportY, self.viewportWidth, self.viewportHeight = nil, nil, nil, nil
    self.focusKnown = false
    self.traceCount, self.traceHead, self.traceTicks = 0, 0, 0
    self.traceInitial = nil
    self:_ResetProjection("map closed")
    self.generation = self.generation + 1
end

function WorldMap:_Sync(bind)
    if self.destroyed then return end
    local interface, viewport = surface()
    if not viewport then
        if self.viewport then self:_Detach() end
        return
    end
    local entering = self.viewport == nil
    if entering then
        self.generation = self.generation + 1
        self.mapMenuEvents = 0
    end
    -- Getters may return fresh Lua wrappers for the same native component IDs.
    -- Refresh handles without discarding calibration. Named hooks are reasserted
    -- on logic ticks so native tree rebuilds do not depend on wrapper equality.
    self.interface, self.viewport = interface, viewport
    self.canvas = ui.Interfaces:GetComponent(CANVAS_ID)
    if bind or entering then
        subscribeHover(self, viewport)
        subscribeInput(self, viewport)
        if self.canvas then subscribeInput(self, self.canvas) end
    end
    self:_UpdateProjection()
    self:_RenderPath()
    if bind and self.traceInitial then
        if self.pinX ~= self.tracePinX or self.pinY ~= self.tracePinY or self.mapUnits ~= self.traceUnits then
            self.traceTicks = TRACE_SETTLE_FRAMES
        end
        self.tracePinX, self.tracePinY, self.traceUnits = self.pinX, self.pinY, self.mapUnits
        if self.traceTicks > 0 then
            self.traceTicks = self.traceTicks - 1
            self:_RecordTrace("frame")
        end
    end
end

function WorldMap:_Hover(component, x, y)
    if self.destroyed then return true end
    self.hoverEvents = self.hoverEvents + 1
    if not self.viewport or component.interfaceID ~= INTERFACE_ID
        or component.staticID ~= VIEWPORT_STATIC_ID or component.categoryID ~= -1 or component.dynamicID ~= -1 then
        return true
    end
    self.scaleX = nil
    self.scaleY = nil
    if not Mouse.IsAvailable() then return true end
    local mouse = Mouse.GetPosition()
    if not mouse then return true end
    local origin = component.xyGlobal
    local absoluteX, absoluteY = origin.x + x, origin.y + y
    if absoluteX <= 0 or absoluteY <= 0 then return true end
    local scaleX, scaleY = mouse.x / absoluteX, mouse.y / absoluteY
    if scaleX <= 0 or scaleY <= 0 or scaleX == math.huge or scaleY == math.huge then return true end
    self.scaleX, self.scaleY = scaleX, scaleY
    return true
end

function WorldMap:_FindPin(component)
    if component.type ~= ui.ComponentType.SPRITE then return false end
    if component.spriteID ~= PIN_SPRITE_ID then
        -- The native marker slot becomes a clamped direction arrow. Its
        -- position is not a map coordinate, regardless of the arrow's sprite.
        if component.categoryID == 0 and component.dynamicID == 0 then
            self.arrow = true
            return true
        end
        return false
    end
    if not component.visibleGlobal or component.width <= 0 or component.height <= 0 then return false end
    local xy = component.xyGlobal
    self.pinX = xy.x + component.width / 2
    self.pinY = xy.y + component.height / 2
    return true
end

function WorldMap:_UpdateProjection()
    local viewport = self.viewport
    local player, zoom, focus = mapVariables()
    if not validPlayer(player) or type(zoom) ~= "number" or zoom <= 0
        or zoom == math.huge or zoom ~= zoom then
        self:_ResetProjection("invalid player coordinate or zoom")
        return
    end
    local origin = viewport.xyGlobal
    if self.viewportX and (self.viewportX ~= origin.x or self.viewportY ~= origin.y
        or self.viewportWidth ~= viewport.width or self.viewportHeight ~= viewport.height) then
        self:_ResetProjection("map geometry changed; recenter player")
    end
    self.viewportX, self.viewportY = origin.x, origin.y
    self.viewportWidth, self.viewportHeight = viewport.width, viewport.height
    local focusX, focusZ, focusLevel
    if validPlayer(focus) then focusX, focusZ, focusLevel = focus.x, focus.z, focus.level end
    if self.focusKnown and (self.focusX ~= focusX or self.focusZ ~= focusZ or self.focusLevel ~= focusLevel) then
        self:_ResetProjection("map focus changed; recenter player")
    end
    self.focusKnown = true
    self.focusX, self.focusZ, self.focusLevel = focusX, focusZ, focusLevel

    self.pinX, self.pinY, self.arrow = nil, nil, false
    local pin = self.interface:GetComponent(PLAYER_PIN_STATIC_ID)
    if not pin or not pin.visibleGlobal or pin.type ~= ui.ComponentType.LAYER then
        self:_ResetProjection("player pin layer unavailable")
        return
    end
    pin:IterateDynamicComponents(self.findPin)
    local visiblePin = self.pinX and inside(viewport, self.pinX, self.pinY)
    -- Native scale: 100% is four UI units per tile.
    -- https://runescape.wiki/w/World_map#Zooming
    local units = zoom == 37 and 1.5 or zoom / 25
    if self.mapUnits and units ~= self.mapUnits then
        if self.traceInitial then self:_RecordTrace("zoom-change") end
        -- A zoom also animates the native map center after the percentage has
        -- changed. Neither the pointer nor the canvas center predicts that
        -- translation. Require a real anchor instead of inventing a pivot.
        self:_ResetProjection("zoom changed without a verified anchor; recenter player")
        if not visiblePin then return end
    end
    self.nativeMapX, self.nativeMapZ = nil, nil
    if visiblePin then
        local playerX, playerZ = MapCoordinates.ToSurface(player.x, player.z)
        self.nativeMapX = playerX - self.pinX / units
        self.nativeMapZ = playerZ + self.pinY / units
    end
    if visiblePin and not self.panX then
        -- Preserve the prediction error before the real pin corrects it.
        if self.tracked and self.traceInitial then self:_RecordTrace("anchor") end
        self.mapX, self.mapZ = self.nativeMapX, self.nativeMapZ
        self.mapAnchorX, self.mapAnchorZ = self.mapX, self.mapZ
        self.mapMotionX, self.mapMotionY = 0, 0
        self.mapUnits = units
        self.tracked = false
        self.projectionMode, self.projectionReason = "pin", nil
        return
    end
    if not self.mapX or (not visiblePin and not (self.arrow and self.tracked)) then
        self:_ResetProjection("no tracked map calibration; recenter player")
        return
    end
    self.projectionMode, self.projectionReason = visiblePin and "pin" or "tracked", nil
end

function WorldMap:_PanStart(component, x, y)
    if self.destroyed or not self.viewport or self.panX then return true end
    local absoluteX, absoluteY = inputPoint(component, x, y)
    if not absoluteX or not inside(self.viewport, absoluteX, absoluteY) then
        return true
    end
    self:_UpdateProjection()
    if self.mapX then
        self.panX, self.panY = absoluteX, absoluteY
        self.panStartX, self.panStartY = absoluteX, absoluteY
        self.panBaseMotionX, self.panBaseMotionY = self.mapMotionX, self.mapMotionY
        self.tracked = true
        self:_RecordTrace("click", component, x, y, true)
    end
    return true
end

function WorldMap:_PanMove(component, x, y)
    if self.destroyed or not self.viewport or not self.panX then return true end
    local absoluteX, absoluteY = inputPoint(component, x, y)
    if not absoluteX then return true end
    self:_UpdateProjection()
    if not self.panX then return true end
    local dx, dy = absoluteX - self.panX, absoluteY - self.panY
    self.mapMotionX = self.panBaseMotionX + absoluteX - self.panStartX
    self.mapMotionY = self.panBaseMotionY + absoluteY - self.panStartY
    -- Raster origins move in whole tiles. Keep the unrounded displacement
    -- across input events and gestures; rounding each small delta adds drift.
    self.mapX = self.mapAnchorX - math.ceil(self.mapMotionX / self.mapUnits)
    self.mapZ = self.mapAnchorZ + math.ceil(self.mapMotionY / self.mapUnits)
    self.panX, self.panY = absoluteX, absoluteY
    if dx ~= 0 or dy ~= 0 then self.panEvents = self.panEvents + 1 end
    self:_RecordTrace("hold", component, x, y)
    return true
end

function WorldMap:_PanEnd(component, x, y)
    if self.destroyed then return true end
    local active = self.panX ~= nil
    self:_PanMove(component, x, y)
    self.panX, self.panY, self.panStartX, self.panStartY = nil, nil, nil, nil
    self.panBaseMotionX, self.panBaseMotionY = nil, nil
    if active then self:_RecordTrace("release", component, x, y) end
    return true
end

function WorldMap:_Zoom(component)
    if self.destroyed or not self.viewport or not Mouse.IsAvailable()
        or not self.scaleX or not self.scaleY then
        return true
    end
    if not inputPoint(component, 0, 0) then return true end
    local mouse = Mouse.GetPosition()
    if not mouse then return true end
    local x, y = mouse.x / self.scaleX, mouse.y / self.scaleY
    if not inside(self.viewport, x, y) then return true end
    if self.mapX then
        self:_RecordTrace("wheel", component, nil, nil, true)
        self.tracked = true
        self.zoomEvents = self.zoomEvents + 1
    end
    return true
end

function WorldMap:_Unavailable(reason)
    self.reason = reason
    return nil
end

function WorldMap:_Target()
    local viewport = self.viewport
    if not viewport then return self:_Unavailable("surface viewport unavailable") end
    if not Mouse.IsAvailable() then return self:_Unavailable("mouse unavailable") end
    if not Player.IsAvailable() then return self:_Unavailable("player unavailable") end
    if not self.scaleX or not self.scaleY then return self:_Unavailable("no native hover calibration") end
    if not viewport.isMouseOver then return self:_Unavailable("native map not hovered") end
    local mouse = Mouse.GetPosition()
    if not mouse then return self:_Unavailable("mouse position unavailable") end
    local origin = viewport.xyGlobal
    local x, y = mouse.x / self.scaleX - origin.x, mouse.y / self.scaleY - origin.y
    if x < 0 or y < 0 or x >= viewport.width or y >= viewport.height then
        return self:_Unavailable("pointer outside map bounds")
    end
    if not self.mapX then return self:_Unavailable(self.projectionReason or "map calibration unavailable") end
    local mapX, mapZ = self.nativeMapX or self.mapX, self.nativeMapZ or self.mapZ
    local targetX = math.floor(mapX + mouse.x / self.scaleX / self.mapUnits + 0.5)
    local targetZ = math.floor(mapZ - mouse.y / self.scaleY / self.mapUnits + 0.5)
    if targetX < Coordinates.MIN_WORLD_COORDINATE or targetX > Coordinates.MAX_WORLD_COORDINATE
        or targetZ < Coordinates.MIN_WORLD_COORDINATE or targetZ > Coordinates.MAX_WORLD_COORDINATE then
        return self:_Unavailable("projected tile outside world bounds")
    end
    if targetX ~= self.cachedX or targetZ ~= self.cachedZ then
        self.cachedX, self.cachedZ = targetX, targetZ
        local sourceX, sourceZ = MapCoordinates.ToSource(targetX, targetZ)
        self.cachedCoordinate = Coordinates.FromAbsolute(sourceX, sourceZ, 0)
        self.cachedLabel = string.format("Set Shortest Path destination (%d, %d)", targetX, targetZ)
    end
    return self.cachedCoordinate
end

function WorldMap:_RenderPath()
    if not self.viewport or not self.mapX or not Player.IsAvailable() then
        self.overlay:Hide(self.viewport)
        return
    end
    self.overlay:Draw(self.viewport, self.nativeMapX or self.mapX,
        self.nativeMapZ or self.mapZ, self.mapUnits)
end

function WorldMap:SetPath(destination, route, transitions, cursor)
    if self.destroyed then return end
    if self.overlay:SetPath(destination, route, transitions, cursor) then self:_Sync() end
end

function WorldMap:_Menu(event)
    if self.destroyed then return end
    self.menuEvents = self.menuEvents + 1
    self:_Sync()
    if self.viewport then self.mapMenuEvents = self.mapMenuEvents + 1 end
    local menu = event.miniMenu
    local count = menu.entryCount
    self.lastEntryCount = count
    if count == 0 then
        self.reason = "native menu has no default entry"
        return
    end
    local coordinate = self:_Target()
    if not coordinate then return end
    self.reason = "ready"
    menu:Add(self.cachedLabel, selectDestination, self, coordinate, self.generation)
    menu:Swap(count, count + 1)
end

function WorldMap:GetDiagnostic()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    local viewport = interface and interface:GetComponent(VIEWPORT_STATIC_ID)
    local lines = { string.format(
        "menuEvents=%d mapMenuEvents=%d hoverEvents=%d entries=%s reason=%s enabled=%s mouseOver=%s clickthrough=%s scale=(%s,%s) projection=%s panEvents=%d zoomEvents=%d",
        self.menuEvents, self.mapMenuEvents, self.hoverEvents, tostring(self.lastEntryCount),
        self.reason or "no menu-ready event", tostring(viewport and viewport.enabled),
        tostring(viewport and viewport.isMouseOver), tostring(viewport and viewport.clickthrough),
        tostring(self.scaleX), tostring(self.scaleY), self.projectionMode or "unavailable",
        self.panEvents, self.zoomEvents) }
    if self.traceInitial then lines[#lines + 1] = traceText(self.traceInitial) end
    for offset = 1, self.traceCount do
        local index = (self.traceHead - self.traceCount + offset - 1) % TRACE_LIMIT + 1
        lines[#lines + 1] = traceText(self.trace[index])
    end
    return table.concat(lines, "\n")
end

function WorldMap.new(onDestination)
    local self = setmetatable({
        onDestination = onDestination, generation = 0,
        overlay = WorldMapOverlay.new(),
        menuEvents = 0, mapMenuEvents = 0, hoverEvents = 0, panEvents = 0, zoomEvents = 0,
        trace = {}, traceCount = 0, traceHead = 0, traceTicks = 0, logicFrames = 0,
    }, WorldMap)
    self.hover = function(component, x, y) return self:_Hover(component, x, y) end
    self.leave = function() self.scaleX, self.scaleY = nil, nil return true end
    self.findPin = function(component) return self:_FindPin(component) end
    self.panStart = function(component, x, y) return self:_PanStart(component, x, y) end
    self.panMove = function(component, x, y) return self:_PanMove(component, x, y) end
    self.panEnd = function(component, x, y) return self:_PanEnd(component, x, y) end
    self.zoom = function(component) return self:_Zoom(component) end
    Event.Logic.Subscribe(LIFECYCLE_ID, function()
        self.logicFrames = self.logicFrames + 1
        self:_Sync(true)
    end)
    Event.MiniMenuReady.Subscribe(MENU_ID, function(event) self:_Menu(event) end)
    Event.WindowSizeChanged.Subscribe(RESIZE_ID, function()
        self.scaleX, self.scaleY = nil, nil
        self:_ResetProjection("window resized; recenter player")
    end)
    Event.WindowFocusChanged.Subscribe(FOCUS_ID, function(event)
        if not event.hasFocus then
            self.scaleX, self.scaleY = nil, nil
            self:_ResetProjection("window focus lost; recenter player")
        end
    end)
    self:_Sync(true)
    return self
end

function WorldMap:Destroy()
    if self.destroyed then return end
    self.destroyed = true
    Event.Logic.Unsubscribe(LIFECYCLE_ID)
    Event.MiniMenuReady.Unsubscribe(MENU_ID)
    Event.WindowSizeChanged.Unsubscribe(RESIZE_ID)
    Event.WindowFocusChanged.Unsubscribe(FOCUS_ID)
    self:_Detach()
    self.overlay:Destroy()
end

return WorldMap

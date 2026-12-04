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

local surface

local function subscribeHover(self, viewport, epoch)
    viewport:Subscribe(ui.Hook.ONMOUSEOVER, HOVER_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_Hover(x, y)
    end)
    viewport:Subscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_Hover(x, y)
    end)
    viewport:Subscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID, function()
        if self.hookEpoch == epoch and not self.destroyed and surface() then
            self.scaleX, self.scaleY = nil, nil
        end
        return true
    end)
end

local function subscribeInput(self, component, sourceID, epoch)
    component:Subscribe(ui.Hook.ONCLICK, INPUT_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_PanStart(sourceID, x, y)
    end)
    component:Subscribe(ui.Hook.ONHOLD, INPUT_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_PanMove(sourceID, x, y)
    end)
    component:Subscribe(ui.Hook.ONRELEASE, INPUT_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_PanEnd(sourceID, x, y)
    end)
    component:Subscribe(ui.Hook.ONSCROLLWHEEL, INPUT_ID, function()
        if self.hookEpoch ~= epoch then return true end
        return self:_Zoom(sourceID)
    end)
end

local function unsubscribeInput(component)
    component:Unsubscribe(ui.Hook.ONCLICK, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONHOLD, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONRELEASE, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONSCROLLWHEEL, INPUT_ID)
end

local function inputPoint(source, x, y)
    local origin = source.xyGlobal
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
            .. "player=(%s,%s,%s) zoom=%s estimateOrigin=(%s,%s) units=%s errorUI=(%s,%s) mode=%s",
        sample.phase, sample.frame, tostring(sample.interfaceID), tostring(sample.staticID),
        diagnosticNumber(sample.inputX), diagnosticNumber(sample.inputY),
        diagnosticNumber(sample.mouseX), diagnosticNumber(sample.mouseY),
        diagnosticNumber(sample.pinX), diagnosticNumber(sample.pinY), tostring(sample.arrow),
        diagnosticNumber(sample.playerX), diagnosticNumber(sample.playerZ), diagnosticNumber(sample.playerLevel),
        diagnosticNumber(sample.zoom), diagnosticNumber(sample.mapX), diagnosticNumber(sample.mapZ),
        diagnosticNumber(sample.units), diagnosticNumber(sample.errorX), diagnosticNumber(sample.errorY),
        tostring(sample.mode))
end

surface = function()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    if not interface then return nil end
    local viewport = interface:GetComponent(VIEWPORT_STATIC_ID)
    if not viewport or viewport.type ~= ui.ComponentType.LAYER
        or viewport.categoryID ~= -1 or viewport.dynamicID ~= -1
        or not viewport.visibleGlobal or viewport.width <= 0 or viewport.height <= 0 then return nil end
    local name = interface:GetComponent(MAP_NAME_STATIC_ID)
    if not name or name.type ~= ui.ComponentType.LABEL or not name.visibleGlobal then return nil end
    local map = MapCoordinates.GetMap(name.content)
    if not map then return nil end
    return interface, viewport, map
end

local function inputSurface(self, sourceID)
    local interface, viewport, map = surface()
    if not viewport or map ~= self.map then
        if self.bound then self:_Detach(false) end
        return nil
    end
    if sourceID == VIEWPORT_ID then return interface, viewport, viewport end
    if sourceID ~= CANVAS_ID then return nil end
    local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
    if not canvas or canvas.type ~= ui.ComponentType.LAYER
        or canvas.categoryID ~= -1 or canvas.dynamicID ~= -1
        or not canvas.visibleGlobal then return nil end
    return interface, viewport, canvas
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

local function playerMapPosition(player, map)
    if map.name == "RuneScape Surface" then return MapCoordinates.ToSurface(player.x, player.z) end
    return MapCoordinates.ToMap(player.x, player.z, player.level, map)
end

local function selectDestination(self, coordinate, generation, map)
    if self.destroyed or self.generation ~= generation or not Player.IsAvailable() then return end
    local _, viewport, currentMap = surface()
    if not viewport or currentMap ~= map then return end
    local player = mapVariables()
    if validPlayer(player) then self.onDestination(coordinate) end
end

function WorldMap:_RecordTrace(phase, sourceID, x, y, restart, source)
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
    if sourceID then
        sample.interfaceID, sample.staticID = sourceID >> 16, sourceID & 0xFFFF
        if source and x ~= nil and y ~= nil then sample.inputX, sample.inputY = inputPoint(source, x, y) end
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
            local playerX, playerZ = playerMapPosition(player, self.map)
            if playerX then
                sample.errorX = (playerX - self.mapX) * self.mapUnits - self.pinX
                sample.errorY = (self.mapZ - playerZ) * self.mapUnits - self.pinY
            end
        end
    end
    sample.pinX, sample.pinY, sample.arrow = self.pinX, self.pinY, self.arrow == true
    sample.zoom, sample.mapX, sample.mapZ, sample.units = zoom, self.mapX, self.mapZ, self.mapUnits
    sample.mode = self.projectionMode
    if phase ~= "frame" then self.traceTicks = TRACE_SETTLE_FRAMES end
end

function WorldMap:_ResetProjection(reason)
    self.mapX, self.mapZ, self.mapUnits = nil, nil, nil
    self.nativeMapX, self.nativeMapZ = nil, nil
    self.mapAnchorX, self.mapAnchorZ, self.mapMotionX, self.mapMotionY = nil, nil, nil, nil
    self.panX, self.panY, self.panStartX, self.panStartY = nil, nil, nil, nil
    self.panBaseMotionX, self.panBaseMotionY = nil, nil
    self.tracked = false
    self.defaultProjection = false
    self.defaultCanvasX, self.defaultCanvasY = nil, nil
    self.defaultCanvasWidth, self.defaultCanvasHeight = nil, nil
    self.projectionMode = "unavailable"
    self.projectionReason = reason
end

local function rebaseProjection(self, mapX, mapZ, units)
    self.mapX, self.mapZ, self.mapUnits = mapX, mapZ, units
    self.mapAnchorX, self.mapAnchorZ = mapX, mapZ
    self.mapMotionX, self.mapMotionY = 0, 0
    if self.panX then
        self.panStartX, self.panStartY = self.panX, self.panY
        self.panBaseMotionX, self.panBaseMotionY = 0, 0
    end
end

function WorldMap:_Detach(cleanupLive)
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    local viewport = interface and interface:GetComponent(VIEWPORT_STATIC_ID)
    if viewport and (viewport.type ~= ui.ComponentType.LAYER
        or viewport.categoryID ~= -1 or viewport.dynamicID ~= -1) then viewport = nil end
    self.overlay:Detach(viewport)
    if cleanupLive and viewport and viewport.visibleGlobal and viewport.width > 0 and viewport.height > 0
        and self.bound then
        -- A live interface may have reset its slots before shutdown.
        self.hookEpoch = self.hookEpoch + 1
        subscribeHover(self, viewport, self.hookEpoch)
        viewport:Unsubscribe(ui.Hook.ONMOUSEOVER, HOVER_ID)
        viewport:Unsubscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID)
        viewport:Unsubscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID)
        subscribeInput(self, viewport, VIEWPORT_ID, self.hookEpoch)
        unsubscribeInput(viewport)
        local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
        if canvas and canvas.type == ui.ComponentType.LAYER
            and canvas.categoryID == -1 and canvas.dynamicID == -1 and canvas.visibleGlobal then
            subscribeInput(self, canvas, CANVAS_ID, self.hookEpoch)
            unsubscribeInput(canvas)
        end
    end
    self.bound = false
    self.map = nil
    self.hookEpoch = self.hookEpoch + 1
    self.hoverSinceProjection = false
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
    local interface, viewport, map = surface()
    if not viewport then
        if self.bound then self:_Detach(true) end
        return
    end
    if self.bound and self.map ~= map then self:_Detach(true) end
    local entering = not self.bound
    if entering then
        self.bound = true
        self.map = map
        self.generation = self.generation + 1
        self.mapMenuEvents = 0
    end
    if bind or entering then
        -- Reject queued callbacks from a previous native tree without reading their component handles.
        self.hookEpoch = self.hookEpoch + 1
        subscribeHover(self, viewport, self.hookEpoch)
        subscribeInput(self, viewport, VIEWPORT_ID, self.hookEpoch)
        local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
        if canvas and canvas.type == ui.ComponentType.LAYER
            and canvas.categoryID == -1 and canvas.dynamicID == -1 and canvas.visibleGlobal then
            subscribeInput(self, canvas, CANVAS_ID, self.hookEpoch)
        end
    end
    self:_UpdateProjection(interface, viewport, entering)
    self.hoverSinceProjection = false
    self:_RenderPath(viewport)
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

function WorldMap:_Hover(x, y)
    if self.destroyed or not self.bound then return true end
    local _, viewport, map = surface()
    if not viewport or map ~= self.map then
        self:_Detach(false)
        return true
    end
    self.hoverEvents = self.hoverEvents + 1
    self.scaleX, self.scaleY = nil, nil
    if not Mouse.IsAvailable() then return true end
    local mouse = Mouse.GetPosition()
    if not mouse then return true end
    local absoluteX, absoluteY = inputPoint(viewport, x, y)
    if absoluteX <= 0 or absoluteY <= 0 then return true end
    local scaleX, scaleY = mouse.x / absoluteX, mouse.y / absoluteY
    if scaleX <= 0 or scaleY <= 0 or scaleX == math.huge or scaleY == math.huge then return true end
    self.scaleX, self.scaleY = scaleX, scaleY
    self.hoverSinceProjection = true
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

function WorldMap:_UpdateProjection(interface, viewport, initial)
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

    local previousPinX, previousPinY = self.pinX, self.pinY
    self.pinX, self.pinY, self.arrow = nil, nil, false
    local oldMapX, oldMapZ = self.nativeMapX or self.mapX, self.nativeMapZ or self.mapZ
    local oldUnits = self.mapUnits
    local pin = interface:GetComponent(PLAYER_PIN_STATIC_ID)
    local pinLayerAvailable = pin and pin.visibleGlobal and pin.type == ui.ComponentType.LAYER
    if pinLayerAvailable then pin:IterateDynamicComponents(self.findPin) end
    if previousPinX and self.pinX and (previousPinX ~= self.pinX or previousPinY ~= self.pinY)
        and not self.hoverSinceProjection and not self.panX and not self.tracked
        and self.mapUnits == (zoom == 37 and 1.5 or zoom / 25) then
        self.scaleX, self.scaleY = nil, nil
    end
    local playerX, playerZ = playerMapPosition(player, self.map)
    local visiblePin = playerX and self.pinX and inside(viewport, self.pinX, self.pinY)
    -- Native scale: 100% is four UI units per tile.
    -- https://runescape.wiki/w/World_map#Zooming
    local units = zoom == 37 and 1.5 or zoom / 25
    local useDefault = not visiblePin and initial and zoom == self.map.defaultZoom and Player.IsAvailable()
    local canvas, canvasOrigin
    if not visiblePin and (self.defaultProjection or useDefault) then
        canvas = ui.Interfaces:GetComponent(CANVAS_ID)
        if not canvas or canvas.type ~= ui.ComponentType.LAYER
            or canvas.categoryID ~= -1 or canvas.dynamicID ~= -1
            or not canvas.visibleGlobal or canvas.width <= 0 or canvas.height <= 0 then
            self:_ResetProjection("native map canvas unavailable; recenter player")
            return
        end
        canvasOrigin = canvas.xyGlobal
        if self.defaultProjection and (self.defaultCanvasX ~= canvasOrigin.x
            or self.defaultCanvasY ~= canvasOrigin.y or self.defaultCanvasWidth ~= canvas.width
            or self.defaultCanvasHeight ~= canvas.height) then
            self:_ResetProjection("native map canvas geometry changed; recenter player")
            return
        end
    end
    self.nativeMapX, self.nativeMapZ = nil, nil
    if visiblePin then
        -- Only a player on a section represented by this map can anchor it.
        self.nativeMapX = playerX - self.pinX / units
        self.nativeMapZ = playerZ + self.pinY / units
    elseif useDefault then
        -- Assume the default focus is centred on the drawing canvas, not the
        -- hover rectangle clipped by the legend. This is not a measured anchor.
        local cx, cy = canvasOrigin.x + canvas.width / 2, canvasOrigin.y + canvas.height / 2
        self.defaultCanvasX, self.defaultCanvasY = canvasOrigin.x, canvasOrigin.y
        self.defaultCanvasWidth, self.defaultCanvasHeight = canvas.width, canvas.height
        rebaseProjection(self, self.map.defaultX - cx / units, self.map.defaultZ + cy / units, units)
        self.defaultProjection, self.tracked = true, true
        self.projectionMode, self.projectionReason = "approximate", nil
        self:_RecordTrace("default-center", nil, nil, nil, true)
        return
    end
    if not pinLayerAvailable and not self.defaultProjection then
        self:_ResetProjection("player pin layer unavailable")
        return
    end
    if visiblePin and not self.panX and self.tracked and self.traceInitial then
        -- Measure the prediction before any scale or pin correction rebases it.
        self:_RecordTrace("anchor")
    end
    if oldUnits and units ~= oldUnits then
        if visiblePin then
            if self.traceInitial then self:_RecordTrace("zoom-change") end
            rebaseProjection(self, self.nativeMapX, self.nativeMapZ, units)
            self.defaultProjection = false
        elseif oldMapX and (self.arrow or self.pinX or self.defaultProjection) then
            if not self.traceInitial then self:_RecordTrace("zoom-start", nil, nil, nil, true) end
            -- Heuristic only: native translation after zoom is unobservable.
            local cx, cy = origin.x + viewport.width / 2, origin.y + viewport.height / 2
            rebaseProjection(self, oldMapX + cx / oldUnits - cx / units,
                oldMapZ - cy / oldUnits + cy / units, units)
            self.tracked = true
            self.projectionMode, self.projectionReason = "approximate", nil
            self:_RecordTrace("zoom-estimate")
        end
    end
    if visiblePin and not self.panX then
        rebaseProjection(self, self.nativeMapX, self.nativeMapZ, units)
        self.defaultProjection, self.tracked = false, false
        self.projectionMode, self.projectionReason = "pin", nil
        return
    end
    if not self.mapX or (not visiblePin and not (self.arrow or self.pinX or self.defaultProjection)) then
        self:_ResetProjection("no tracked map calibration; recenter player")
        return
    end
    if not visiblePin then self.tracked = true end
    self.projectionMode, self.projectionReason = visiblePin and "pin" or "approximate", nil
end

function WorldMap:_PanStart(sourceID, x, y)
    if self.destroyed or not self.bound or self.panX then return true end
    local interface, viewport, source = inputSurface(self, sourceID)
    if not source then return true end
    local absoluteX, absoluteY = inputPoint(source, x, y)
    if not inside(viewport, absoluteX, absoluteY) then return true end
    self:_UpdateProjection(interface, viewport)
    if self.mapX then
        self.panX, self.panY = absoluteX, absoluteY
        self.panStartX, self.panStartY = absoluteX, absoluteY
        self.panBaseMotionX, self.panBaseMotionY = self.mapMotionX, self.mapMotionY
        self.tracked = true
        self:_RecordTrace("click", sourceID, x, y, true, source)
    end
    return true
end

function WorldMap:_PanMove(sourceID, x, y, interface, viewport, source)
    if self.destroyed or not self.bound or not self.panX then return true end
    if not source then interface, viewport, source = inputSurface(self, sourceID) end
    if not source then return true end
    local absoluteX, absoluteY = inputPoint(source, x, y)
    self:_UpdateProjection(interface, viewport)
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
    self:_RecordTrace("hold", sourceID, x, y, false, source)
    return true
end

function WorldMap:_PanEnd(sourceID, x, y)
    if self.destroyed or not self.bound then return true end
    local interface, viewport, source = inputSurface(self, sourceID)
    if not source then return true end
    local active = self.panX ~= nil
    self:_PanMove(sourceID, x, y, interface, viewport, source)
    self.panX, self.panY, self.panStartX, self.panStartY = nil, nil, nil, nil
    self.panBaseMotionX, self.panBaseMotionY = nil, nil
    if active then self:_RecordTrace("release", sourceID, x, y, false, source) end
    return true
end

function WorldMap:_Zoom(sourceID)
    if self.destroyed or not self.bound or not Mouse.IsAvailable()
        or not self.scaleX or not self.scaleY then return true end
    local _, viewport, source = inputSurface(self, sourceID)
    if not source then return true end
    local mouse = Mouse.GetPosition()
    if not mouse then return true end
    local x, y = mouse.x / self.scaleX, mouse.y / self.scaleY
    if not inside(viewport, x, y) then return true end
    if self.mapX then
        self:_RecordTrace("wheel", sourceID, nil, nil, true, source)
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
    local _, viewport = surface()
    if not viewport or not self.bound then return self:_Unavailable("map viewport unavailable") end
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
    local sourceX, sourceZ, sourceLevel = MapCoordinates.FromMap(targetX, targetZ, self.map)
    if not sourceX then return self:_Unavailable("projected tile outside selected map") end
    local tileChanged = targetX ~= self.cachedX or targetZ ~= self.cachedZ or self.map ~= self.cachedMap
    if tileChanged then
        self.cachedX, self.cachedZ, self.cachedMap = targetX, targetZ, self.map
        self.cachedCoordinate = Coordinates.FromAbsolute(sourceX, sourceZ, sourceLevel)
    end
    if tileChanged or self.cachedProjectionMode ~= self.projectionMode then
        self.cachedProjectionMode = self.projectionMode
        self.cachedLabel = string.format("Set Shortest Path destination (%d, %d)%s", targetX, targetZ,
            self.projectionMode == "approximate" and " [approximate]" or "")
    end
    return self.cachedCoordinate
end

function WorldMap:_RenderPath(viewport)
    if not self.mapX or not Player.IsAvailable() then
        self.overlay:Hide(viewport)
        return
    end
    self.overlay:Draw(viewport, self.nativeMapX or self.mapX,
        self.nativeMapZ or self.mapZ, self.mapUnits, self.map)
end

function WorldMap:SetPath(destination, route, transitions, cursor)
    if self.destroyed then return end
    if self.overlay:SetPath(destination, route, transitions, cursor) then self:_Sync() end
end

function WorldMap:_Menu(event)
    if self.destroyed then return end
    self.menuEvents = self.menuEvents + 1
    self:_Sync()
    if self.bound then self.mapMenuEvents = self.mapMenuEvents + 1 end
    local menu = event.miniMenu
    local count = menu.entryCount
    self.lastEntryCount = count
    if count == 0 then
        self.reason = "native menu has no default entry"
        return
    end
    local coordinate = self:_Target()
    if not coordinate then return end
    self.reason = self.projectionMode == "approximate" and "ready (approximate)" or "ready"
    menu:Add(self.cachedLabel, selectDestination, self, coordinate, self.generation, self.map)
    menu:Swap(count, count + 1)
end

function WorldMap:GetDiagnostic(includeStatus, includeTrace)
    if includeStatus == nil then includeStatus = true end
    if includeTrace == nil then includeTrace = true end
    local lines = {}
    if includeStatus then
        local _, viewport = surface()
        lines[1] = string.format(
            "menuEvents=%d mapMenuEvents=%d hoverEvents=%d entries=%s reason=%s enabled=%s mouseOver=%s clickthrough=%s scale=(%s,%s) projection=%s panEvents=%d zoomEvents=%d origin=(%s,%s) units=%s zoomPivot=viewport-center calibration=%s",
            self.menuEvents, self.mapMenuEvents, self.hoverEvents, tostring(self.lastEntryCount),
            self.reason or "no menu-ready event", tostring(viewport and viewport.enabled),
            tostring(viewport and viewport.isMouseOver), tostring(viewport and viewport.clickthrough),
            tostring(self.scaleX), tostring(self.scaleY), self.projectionMode or "unavailable",
            self.panEvents, self.zoomEvents,
            diagnosticNumber(self.nativeMapX or self.mapX), diagnosticNumber(self.nativeMapZ or self.mapZ),
            diagnosticNumber(self.mapUnits),
            not self.mapX and "unavailable" or self.defaultProjection and "default-canvas-center" or "player-pin")
    end
    if includeTrace then
        if self.traceInitial then lines[#lines + 1] = traceText(self.traceInitial) end
        for offset = 1, self.traceCount do
            local index = (self.traceHead - self.traceCount + offset - 1) % TRACE_LIMIT + 1
            lines[#lines + 1] = traceText(self.trace[index])
        end
    end
    return table.concat(lines, "\n")
end

function WorldMap.new(onDestination)
    local self = setmetatable({
        onDestination = onDestination, generation = 0, hookEpoch = 0, bound = false,
        overlay = WorldMapOverlay.new(),
        menuEvents = 0, mapMenuEvents = 0, hoverEvents = 0, panEvents = 0, zoomEvents = 0,
        trace = {}, traceCount = 0, traceHead = 0, traceTicks = 0, logicFrames = 0,
    }, WorldMap)
    self.findPin = function(component) return self:_FindPin(component) end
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
    self:_Detach(true)
    self.overlay:Destroy()
end

return WorldMap

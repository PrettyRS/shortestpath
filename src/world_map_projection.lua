local PIN_SPRITE_ID = 22446
local Variables = require("src/world_map_variables")
local Surface = require("src/world_map_surface")
local PLAYER_PIN_STATIC_ID = id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE & 0xFFFF
local CANVAS_ID = id.Component.WORLDMAP_V2__GAME_WORLD

local Projection = {}
Projection.__index = Projection

function Projection.new(trace)
    local self = setmetatable({ trace = trace }, Projection)
    self.findPin = function(component) return self:_FindPin(component) end
    return self
end

function Projection:SetMap(map)
    self.map = map
end

function Projection:Reset(reason)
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

function Projection:_FindPin(component)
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

function Projection:Update(interface, viewport, initial)
    local player, zoom, focus = Variables.Read()
    if not Variables.IsPlayer(player) or type(zoom) ~= "number" or zoom <= 0 or zoom == math.huge or zoom ~= zoom then
        self:Reset("invalid player coordinate or zoom")
        return
    end
    local origin = viewport.xyGlobal
    if
        self.viewportX
        and (
            self.viewportX ~= origin.x
            or self.viewportY ~= origin.y
            or self.viewportWidth ~= viewport.width
            or self.viewportHeight ~= viewport.height
        )
    then
        self:Reset("map geometry changed; recenter player")
    end
    self.viewportX, self.viewportY = origin.x, origin.y
    self.viewportWidth, self.viewportHeight = viewport.width, viewport.height
    local focusX, focusZ, focusLevel
    if Variables.IsPlayer(focus) then
        focusX, focusZ, focusLevel = focus.x, focus.z, focus.level
    end
    if self.focusKnown and (self.focusX ~= focusX or self.focusZ ~= focusZ or self.focusLevel ~= focusLevel) then
        self:Reset("map focus changed; recenter player")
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
    if
        previousPinX
        and self.pinX
        and (previousPinX ~= self.pinX or previousPinY ~= self.pinY)
        and not self.hoverSinceProjection
        and not self.panX
        and not self.tracked
        and self.mapUnits == (zoom == 37 and 1.5 or zoom / 25)
    then
        self.scaleX, self.scaleY = nil, nil
    end
    local playerX, playerZ = Variables.MapPosition(player, self.map)
    local visiblePin = playerX and self.pinX and Surface.Contains(viewport, self.pinX, self.pinY)
    -- Native scale: 100% is four UI units per tile.
    -- https://runescape.wiki/w/World_map#Zooming
    local units = zoom == 37 and 1.5 or zoom / 25
    local useDefault = not visiblePin and initial and zoom == self.map.defaultZoom and Player.IsAvailable()
    local canvas, canvasOrigin
    if not visiblePin and (self.defaultProjection or useDefault) then
        canvas = ui.Interfaces:GetComponent(CANVAS_ID)
        if
            not canvas
            or canvas.type ~= ui.ComponentType.LAYER
            or canvas.categoryID ~= -1
            or canvas.dynamicID ~= -1
            or not canvas.visibleGlobal
            or canvas.width <= 0
            or canvas.height <= 0
        then
            self:Reset("native map canvas unavailable; recenter player")
            return
        end
        canvasOrigin = canvas.xyGlobal
        if
            self.defaultProjection
            and (
                self.defaultCanvasX ~= canvasOrigin.x
                or self.defaultCanvasY ~= canvasOrigin.y
                or self.defaultCanvasWidth ~= canvas.width
                or self.defaultCanvasHeight ~= canvas.height
            )
        then
            self:Reset("native map canvas geometry changed; recenter player")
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
        self.trace:Record(self, "default-center", nil, nil, nil, true)
        return
    end
    if not pinLayerAvailable and not self.defaultProjection then
        self:Reset("player pin layer unavailable")
        return
    end
    if visiblePin and not self.panX and self.tracked and self.trace.initial then
        -- Measure the prediction before any scale or pin correction rebases it.
        self.trace:Record(self, "anchor")
    end
    if oldUnits and units ~= oldUnits then
        if visiblePin then
            if self.trace.initial then self.trace:Record(self, "zoom-change") end
            rebaseProjection(self, self.nativeMapX, self.nativeMapZ, units)
            self.defaultProjection = false
        elseif oldMapX and (self.arrow or self.pinX or self.defaultProjection) then
            if not self.trace.initial then self.trace:Record(self, "zoom-start", nil, nil, nil, true) end
            -- Heuristic only: native translation after zoom is unobservable.
            local cx, cy = origin.x + viewport.width / 2, origin.y + viewport.height / 2
            rebaseProjection(self, oldMapX + cx / oldUnits - cx / units, oldMapZ - cy / oldUnits + cy / units, units)
            self.tracked = true
            self.projectionMode, self.projectionReason = "approximate", nil
            self.trace:Record(self, "zoom-estimate")
        end
    end
    if visiblePin and not self.panX then
        rebaseProjection(self, self.nativeMapX, self.nativeMapZ, units)
        self.defaultProjection, self.tracked = false, false
        self.projectionMode, self.projectionReason = "pin", nil
        return
    end
    if not self.mapX or (not visiblePin and not (self.arrow or self.pinX or self.defaultProjection)) then
        self:Reset("no tracked map calibration; recenter player")
        return
    end
    if not visiblePin then self.tracked = true end
    self.projectionMode, self.projectionReason = visiblePin and "pin" or "approximate", nil
end

function Projection:Origin()
    return self.nativeMapX or self.mapX, self.nativeMapZ or self.mapZ
end

function Projection:ClearScale()
    self.scaleX, self.scaleY = nil, nil
end

function Projection:ClearHoverFlag()
    self.hoverSinceProjection = false
end

function Projection:Calibrate(mouse, viewport, x, y)
    self:ClearScale()
    if not mouse then return end
    local absoluteX, absoluteY = Surface.Point(viewport, x, y)
    if absoluteX <= 0 or absoluteY <= 0 then return end
    local scaleX, scaleY = mouse.x / absoluteX, mouse.y / absoluteY
    if scaleX <= 0 or scaleY <= 0 or scaleX == math.huge or scaleY == math.huge then return end
    self.scaleX, self.scaleY = scaleX, scaleY
    self.hoverSinceProjection = true
end

function Projection:BeginPan(absX, absY)
    self.panX, self.panY = absX, absY
    self.panStartX, self.panStartY = absX, absY
    self.panBaseMotionX, self.panBaseMotionY = self.mapMotionX, self.mapMotionY
    self.tracked = true
end

function Projection:MovePan(absX, absY)
    local dx, dy = absX - self.panX, absY - self.panY
    self.mapMotionX = self.panBaseMotionX + absX - self.panStartX
    self.mapMotionY = self.panBaseMotionY + absY - self.panStartY
    -- Raster origins move in whole tiles. Keep the unrounded displacement
    -- across input events and gestures; rounding each small delta adds drift.
    self.mapX = self.mapAnchorX - math.ceil(self.mapMotionX / self.mapUnits)
    self.mapZ = self.mapAnchorZ + math.ceil(self.mapMotionY / self.mapUnits)
    self.panX, self.panY = absX, absY
    return dx ~= 0 or dy ~= 0
end

function Projection:EndPan()
    self.panX, self.panY, self.panStartX, self.panStartY = nil, nil, nil, nil
    self.panBaseMotionX, self.panBaseMotionY = nil, nil
end

function Projection:Detach()
    self.map = nil
    self.hoverSinceProjection = false
    self:ClearScale()
    self.viewportX, self.viewportY, self.viewportWidth, self.viewportHeight = nil, nil, nil, nil
    self.focusKnown = false
    self:Reset("map closed")
end

return Projection

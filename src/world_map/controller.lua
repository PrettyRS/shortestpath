local WorldMapOverlay = require("src/world_map/overlay")
local Surface = require("src/world_map/surface")
local Projection = require("src/world_map/projection")
local Target = require("src/world_map/target")
local Variables = require("src/world_map/variables")

local WorldMap = {}
WorldMap.__index = WorldMap
local LIFECYCLE_ID = "shortestpath_world_map_lifecycle"
local MENU_ID = "shortestpath_world_map_destination"
local RESIZE_ID = "shortestpath_world_map_resize"
local FOCUS_ID = "shortestpath_world_map_focus"

local function selectDestination(self, coordinate, generation, map)
    if self.destroyed or self.generation ~= generation or not Player.IsAvailable() then return end
    local _, viewport, currentMap = Surface.Find()
    if not viewport or currentMap ~= map then return end
    local player = Variables.Read()
    if Variables.IsPlayer(player) then self.onDestination(coordinate) end
end

function WorldMap:_Detach(cleanupLive)
    local viewport = Surface.FindViewport()
    self.overlay:Detach(viewport)
    if cleanupLive then
        self.hookEpoch = self.hookEpoch + 1
        Surface.Release(self, viewport, self.hookEpoch)
    end
    self.bound = false
    self.hookEpoch = self.hookEpoch + 1
    self.projection:Detach()
    self.generation = self.generation + 1
end

local function liveGameCanvas()
    local canvas = ui.Interfaces:GetComponent(Surface.CANVAS_ID)
    if
        canvas
        and canvas.type == ui.ComponentType.LAYER
        and canvas.categoryID == -1
        and canvas.dynamicID == -1
        and canvas.visibleGlobal
    then
        return canvas
    end
    return nil
end

function WorldMap:_Sync(bind)
    if self.destroyed then return end
    local interface, viewport, map = Surface.Find()
    if not viewport then
        if self.bound then self:_Detach(true) end
        return
    end
    if self.bound and self.projection.map ~= map then self:_Detach(true) end
    local entering = not self.bound
    if entering then
        self.bound = true
        self.projection:SetMap(map)
        self.generation = self.generation + 1
    end
    if bind or entering then
        -- Reject queued callbacks from a previous native tree without reading their component handles.
        self.hookEpoch = self.hookEpoch + 1
        Surface.BindHover(self, viewport, self.hookEpoch)
        Surface.BindInput(self, viewport, Surface.VIEWPORT_ID, self.hookEpoch)
        local canvas = liveGameCanvas()
        if canvas then
            Surface.BindInput(self, canvas, Surface.CANVAS_ID, self.hookEpoch)
        end
    end
    self.projection:Update(interface, viewport, entering)
    self.projection:ClearHoverFlag()
    self:_RenderPath(viewport)
end

function WorldMap:_Hover(x, y)
    if self.destroyed or not self.bound then return true end
    local _, viewport, map = Surface.Find()
    if not viewport or map ~= self.projection.map then
        self:_Detach(false)
        return true
    end
    self.projection:Calibrate(Mouse.IsAvailable() and Mouse.GetPosition(), viewport, x, y)
    return true
end

function WorldMap:_PanStart(sourceID, x, y)
    local projection = self.projection
    if self.destroyed or not self.bound or projection.panX then return true end
    local interface, viewport, source = Surface.FindCanvas(self, sourceID)
    if not source then return true end
    local absoluteX, absoluteY = Surface.Point(source, x, y)
    if not Surface.Contains(viewport, absoluteX, absoluteY) then return true end
    projection:Update(interface, viewport)
    if projection.mapX then
        projection:BeginPan(absoluteX, absoluteY)
    end
    return true
end

function WorldMap:_PanMove(sourceID, x, y, interface, viewport, source)
    local projection = self.projection
    if self.destroyed or not self.bound or not projection.panX then return true end
    if not source then
        interface, viewport, source = Surface.FindCanvas(self, sourceID)
    end
    if not source then return true end
    local absoluteX, absoluteY = Surface.Point(source, x, y)
    projection:Update(interface, viewport)
    if not projection.panX then return true end
    projection:MovePan(absoluteX, absoluteY)
    return true
end

function WorldMap:_PanEnd(sourceID, x, y)
    if self.destroyed or not self.bound then return true end
    local interface, viewport, source = Surface.FindCanvas(self, sourceID)
    if not source then return true end
    self:_PanMove(sourceID, x, y, interface, viewport, source)
    self.projection:EndPan()
    return true
end

function WorldMap:_Zoom(sourceID)
    local projection = self.projection
    if
        self.destroyed
        or not self.bound
        or not Mouse.IsAvailable()
        or not projection.scaleX
        or not projection.scaleY
    then
        return true
    end
    local _, viewport, source = Surface.FindCanvas(self, sourceID)
    if not source then return true end
    local mouse = Mouse.GetPosition()
    if not mouse then return true end
    local x, y = mouse.x / projection.scaleX, mouse.y / projection.scaleY
    if not Surface.Contains(viewport, x, y) then return true end
    if projection.mapX then projection.tracked = true end
    return true
end

function WorldMap:_RenderPath(viewport)
    local projection = self.projection
    if not projection.mapX or not Player.IsAvailable() then
        self.overlay:Hide(viewport)
        return
    end
    local x, z = projection:Origin()
    self.overlay:Draw(viewport, x, z, projection.mapUnits, projection.map)
end

function WorldMap:SetPath(destination, route, transitions, cursor)
    if self.destroyed then return end
    if self.overlay:SetPath(destination, route, transitions, cursor) then self:_Sync() end
end

function WorldMap:_Menu(event)
    if self.destroyed then return end
    self:_Sync()
    local menu = event.miniMenu
    local count = menu.entryCount
    if count == 0 then return end
    local _, viewport = Surface.Find()
    local coordinate, label = self.target:Resolve(self.projection, self.bound and viewport)
    if not coordinate then return end
    menu:Add(label, selectDestination, self, coordinate, self.generation, self.projection.map)
    menu:Swap(count, count + 1)
end

function WorldMap.new(onDestination)
    local self = setmetatable({
        onDestination = onDestination,
        generation = 0,
        hookEpoch = 0,
        bound = false,
        overlay = WorldMapOverlay.new(),
        projection = Projection.new(),
        target = Target.new(),
    }, WorldMap)
    Event.Logic.Subscribe(LIFECYCLE_ID, function()
        self:_Sync(true)
    end)
    Event.MiniMenuReady.Subscribe(MENU_ID, function(event) self:_Menu(event) end)
    Event.WindowSizeChanged.Subscribe(RESIZE_ID, function()
        self.projection:ClearScale()
        self.projection:Reset()
    end)
    Event.WindowFocusChanged.Subscribe(FOCUS_ID, function(event)
        if not event.hasFocus then
            self.projection:ClearScale()
            self.projection:Reset()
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

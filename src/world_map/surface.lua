local MapCoordinates = require("src/world_map/coordinates")

local Surface = {}

local VIEWPORT_ID = id.Component.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
local MAP_NAME_ID = id.Component.WORLDMAP_V2_UI__MAPNAME
local CANVAS_ID = id.Component.WORLDMAP_V2__GAME_WORLD
local INTERFACE_ID = VIEWPORT_ID >> 16
local VIEWPORT_STATIC_ID = VIEWPORT_ID & 0xFFFF
local MAP_NAME_STATIC_ID = MAP_NAME_ID & 0xFFFF
local HOVER_ID = "shortestpath_world_map_hover"
local INPUT_ID = "shortestpath_world_map_input"

function Surface.BindHover(self, viewport, epoch)
    viewport:Subscribe(ui.Hook.ONMOUSEOVER, HOVER_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_Hover(x, y)
    end)
    viewport:Subscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID, function(_, x, y)
        if self.hookEpoch ~= epoch then return true end
        return self:_Hover(x, y)
    end)
    viewport:Subscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID, function()
        if self.hookEpoch == epoch and not self.destroyed and Surface.Find() then
            self.projection:ClearScale()
        end
        return true
    end)
end

function Surface.BindInput(self, component, sourceID, epoch)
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

function Surface.UnbindInput(component)
    component:Unsubscribe(ui.Hook.ONCLICK, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONHOLD, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONRELEASE, INPUT_ID)
    component:Unsubscribe(ui.Hook.ONSCROLLWHEEL, INPUT_ID)
end

function Surface.Point(source, x, y)
    local origin = source.xyGlobal
    return origin.x + x, origin.y + y
end

function Surface.Contains(viewport, x, y)
    local origin = viewport.xyGlobal
    return x >= origin.x and y >= origin.y and x < origin.x + viewport.width and y < origin.y + viewport.height
end

function Surface.Find()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    if not interface then return nil end
    local viewport = interface:GetComponent(VIEWPORT_STATIC_ID)
    if
        not viewport
        or viewport.type ~= ui.ComponentType.LAYER
        or viewport.categoryID ~= -1
        or viewport.dynamicID ~= -1
        or not viewport.visibleGlobal
        or viewport.width <= 0
        or viewport.height <= 0
    then
        return nil
    end
    local name = interface:GetComponent(MAP_NAME_STATIC_ID)
    if not name or name.type ~= ui.ComponentType.LABEL or not name.visibleGlobal then return nil end
    local map = MapCoordinates.GetMap(name.content)
    if not map then return nil end
    return interface, viewport, map
end

function Surface.FindCanvas(self, sourceID)
    local interface, viewport, map = Surface.Find()
    if not viewport or map ~= self.projection.map then
        if self.bound then self:_Detach(false) end
        return nil
    end
    if sourceID == VIEWPORT_ID then return interface, viewport, viewport end
    if sourceID ~= CANVAS_ID then return nil end
    local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
    if
        not canvas
        or canvas.type ~= ui.ComponentType.LAYER
        or canvas.categoryID ~= -1
        or canvas.dynamicID ~= -1
        or not canvas.visibleGlobal
    then
        return nil
    end
    return interface, viewport, canvas
end

function Surface.FindViewport()
    local interface = ui.Interfaces:GetInterface(INTERFACE_ID)
    local viewport = interface and interface:GetComponent(VIEWPORT_STATIC_ID)
    if
        viewport
        and (viewport.type ~= ui.ComponentType.LAYER or viewport.categoryID ~= -1 or viewport.dynamicID ~= -1)
    then
        viewport = nil
    end
    return viewport
end

function Surface.Release(self, viewport, epoch)
    if not viewport or not viewport.visibleGlobal or viewport.width <= 0 or viewport.height <= 0 or not self.bound then
        return
    end
    -- A live interface may have reset its slots before shutdown.
    Surface.BindHover(self, viewport, epoch)
    viewport:Unsubscribe(ui.Hook.ONMOUSEOVER, HOVER_ID)
    viewport:Unsubscribe(ui.Hook.ONMOUSEREPEAT, HOVER_ID)
    viewport:Unsubscribe(ui.Hook.ONMOUSELEAVE, HOVER_ID)
    Surface.BindInput(self, viewport, VIEWPORT_ID, epoch)
    Surface.UnbindInput(viewport)
    local canvas = ui.Interfaces:GetComponent(CANVAS_ID)
    if
        canvas
        and canvas.type == ui.ComponentType.LAYER
        and canvas.categoryID == -1
        and canvas.dynamicID == -1
        and canvas.visibleGlobal
    then
        Surface.BindInput(self, canvas, CANVAS_ID, epoch)
        Surface.UnbindInput(canvas)
    end
end

Surface.VIEWPORT_ID = VIEWPORT_ID
Surface.CANVAS_ID = CANVAS_ID

return Surface

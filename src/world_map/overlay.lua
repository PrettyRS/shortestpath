local MapRoute = require("src/world_map/route")
local MapCoordinates = require("src/world_map/coordinates")

local Overlay = {}
Overlay.__index = Overlay
local DESTINATION_SPRITE = 21039 -- CHAT_V2_SETTINGS_OVER_0
local MARKER_SIZE = 16

function Overlay.new()
    return setmetatable({ dirty = true }, Overlay)
end

function Overlay:SetPath(destination, route, transitions, cursor)
    cursor = cursor or 1
    if
        self.destination == destination
        and self.route == route
        and self.transitions == transitions
        and self.cursor == cursor
    then
        return false
    end
    if self.route ~= route or self.transitions ~= transitions then
        self.runs = route and MapRoute.Build(route, transitions, self.map) or nil
    end
    self.destination, self.route, self.transitions, self.cursor = destination, route, transitions, cursor
    self.dirty = true
    return true
end

function Overlay:Hide(viewport)
    local canvas = self.categoryID and viewport and viewport:GetChild(self.categoryID, self.dynamicID)
    if canvas and canvas.type == ui.ComponentType.CANVAS then canvas.hidden = true end
    self.drawn = false
end

function Overlay:Detach(viewport)
    local canvas = self.categoryID and viewport and viewport:GetChild(self.categoryID, self.dynamicID)
    if canvas and canvas.type == ui.ComponentType.CANVAS then canvas:Destroy() end
    self.categoryID, self.dynamicID = nil, nil
    self.drawn = false
end

function Overlay:Destroy(viewport)
    self:Detach(viewport)
    self.destination, self.route, self.transitions, self.runs, self.map = nil, nil, nil, nil, nil
end

function Overlay:Draw(viewport, mapX, mapZ, units, map)
    if self.map ~= map then
        self.map = map
        self.runs = self.route and MapRoute.Build(self.route, self.transitions, map) or nil
        self.dirty = true
    end
    if not self.destination and (not self.route or #self.route == 0) then
        self:Detach(viewport)
        return
    end
    local canvas = self.categoryID and viewport:GetChild(self.categoryID, self.dynamicID)
    if not canvas or canvas.type ~= ui.ComponentType.CANVAS then
        canvas = ui.Canvas.new(viewport)
        canvas:SetPos(0, 0)
        canvas.enabled, canvas.clickthrough = false, true
        self.categoryID, self.dynamicID = canvas.categoryID, canvas.dynamicID
        self.drawn = false
    end
    local position = viewport.xyGlobal
    local width, height = viewport.width, viewport.height
    local originX, originZ = mapX + position.x / units, mapZ - position.y / units
    if
        self.drawn
        and not self.dirty
        and self.originX == originX
        and self.originZ == originZ
        and self.units == units
        and self.width == width
        and self.height == height
    then
        return
    end
    if not self.drawn or self.width ~= width or self.height ~= height then canvas:SetSize(width, height) end
    canvas:Clear()
    if self.route then
        MapRoute.Draw(canvas, self.route, self.runs, self.cursor, originX, originZ, units, width, height, map)
    end
    local destination = self.destination
    if destination then
        local destinationX, destinationZ = MapCoordinates.ToMap(destination.x, destination.z, destination.level, map)
        if destinationX then
            local x = math.floor((destinationX - originX) * units + 0.5) - MARKER_SIZE / 2
            local y = math.floor((originZ - destinationZ) * units + 0.5) - MARKER_SIZE / 2
            local left, top = math.max(0, x), math.max(0, y)
            local right, bottom = math.min(width, x + MARKER_SIZE), math.min(height, y + MARKER_SIZE)
            if right > left and bottom > top then
                if left == x and top == y and right == x + MARKER_SIZE and bottom == y + MARKER_SIZE then
                    canvas:AddSprite(x, y, MARKER_SIZE, MARKER_SIZE, DESTINATION_SPRITE, 0xFFFFFFFF)
                else
                    local uvs = Rect.new(
                        (left - x) / MARKER_SIZE,
                        (top - y) / MARKER_SIZE,
                        (right - left) / MARKER_SIZE,
                        (bottom - top) / MARKER_SIZE
                    )
                    canvas:AddSprite(left, top, right - left, bottom - top, DESTINATION_SPRITE, uvs, 0xFFFFFFFF)
                end
            end
        end
    end
    canvas.hidden = false
    self.originX, self.originZ, self.units = originX, originZ, units
    self.width, self.height, self.drawn, self.dirty = width, height, true, false
end

return Overlay

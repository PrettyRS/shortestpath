local Coordinates = require("src/coordinates")
local MapCoordinates = require("src/world_map_coordinates")

local Target = {}
Target.__index = Target

function Target.new()
    return setmetatable({}, Target)
end

function Target:_Unavailable(reason)
    self.reason = reason
    return nil
end

function Target:Resolve(projection, viewport)
    if not viewport then return self:_Unavailable("map viewport unavailable") end
    if not Mouse.IsAvailable() then return self:_Unavailable("mouse unavailable") end
    if not Player.IsAvailable() then return self:_Unavailable("player unavailable") end
    if not projection.scaleX or not projection.scaleY then return self:_Unavailable("no native hover calibration") end
    if not viewport.isMouseOver then return self:_Unavailable("native map not hovered") end
    local mouse = Mouse.GetPosition()
    if not mouse then return self:_Unavailable("mouse position unavailable") end
    local origin = viewport.xyGlobal
    local x, y = mouse.x / projection.scaleX - origin.x, mouse.y / projection.scaleY - origin.y
    if x < 0 or y < 0 or x >= viewport.width or y >= viewport.height then
        return self:_Unavailable("pointer outside map bounds")
    end
    if not projection.mapX then
        return self:_Unavailable(projection.projectionReason or "map calibration unavailable")
    end
    local mapX, mapZ = projection.nativeMapX or projection.mapX, projection.nativeMapZ or projection.mapZ
    local targetX = math.floor(mapX + mouse.x / projection.scaleX / projection.mapUnits + 0.5)
    local targetZ = math.floor(mapZ - mouse.y / projection.scaleY / projection.mapUnits + 0.5)
    if
        targetX < Coordinates.MIN_WORLD_COORDINATE
        or targetX > Coordinates.MAX_WORLD_COORDINATE
        or targetZ < Coordinates.MIN_WORLD_COORDINATE
        or targetZ > Coordinates.MAX_WORLD_COORDINATE
    then
        return self:_Unavailable("projected tile outside world bounds")
    end
    local sourceX, sourceZ, sourceLevel = MapCoordinates.FromMap(targetX, targetZ, projection.map)
    if not sourceX then return self:_Unavailable("projected tile outside selected map") end
    local tileChanged = targetX ~= self.cachedX or targetZ ~= self.cachedZ or projection.map ~= self.cachedMap
    if tileChanged then
        self.cachedX, self.cachedZ, self.cachedMap = targetX, targetZ, projection.map
        self.cachedCoordinate = Coordinates.FromAbsolute(sourceX, sourceZ, sourceLevel)
    end
    if tileChanged or self.cachedProjectionMode ~= projection.projectionMode then
        self.cachedProjectionMode = projection.projectionMode
        self.cachedLabel = string.format(
            "Set Shortest Path destination (%d, %d)%s",
            targetX,
            targetZ,
            projection.projectionMode == "approximate" and " [approximate]" or ""
        )
    end
    return self.cachedCoordinate, self.cachedLabel
end

return Target

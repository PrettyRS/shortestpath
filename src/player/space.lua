local Coordinates = require("src/coordinates")
local PlayerSpace = {}
PlayerSpace.__index = PlayerSpace

function PlayerSpace.PlayerEntity()
    if not Player.IsAvailable() then
        return nil
    end
    local player = Player.GetEntity()
    if not player or not player.isValid then
        return nil
    end
    return player
end
-- Region-source lookups can briefly return nil while an instance transition is
-- settling. Retain mappings for physical 8x8 zones once the client confirms
-- them, so all route state stays in stable source space through that gap.

local function regionZoneKey(coordinate)
    return table.concat({
        coordinate.level,
        coordinate.x // 8,
        coordinate.z // 8,
    }, ":")
end

function PlayerSpace:ToSource(coordinate)
    if
        not coordinate
        or type(World) ~= "table"
        or type(World.IsAvailable) ~= "function"
        or type(World.IsRegion) ~= "function"
        or type(World.GetRegionSourceForCoordGrid) ~= "function"
    then
        return coordinate, true
    end
    local key = regionZoneKey(coordinate)
    local source
    local worldAvailable = World.IsAvailable()
    local isRegion = worldAvailable and World.IsRegion()
    if isRegion then
        source = World.GetRegionSourceForCoordGrid(coordinate)
        if source then
            self.regionSourcesByPhysicalZone[key] = {
                x = source.x,
                z = source.z,
                level = source.level,
            }
        else
            source = self.regionSourcesByPhysicalZone[key]
        end
    elseif not worldAvailable then
        source = self.regionSourcesByPhysicalZone[key]
    end
    if not source then
        -- Static-world coordinates are already in source space. An unavailable
        -- world or an active region without a mapping is transitional instead.
        return coordinate, worldAvailable and not isRegion
    end
    return Coordinates.FromAbsolute(source.x + coordinate.x % 8, source.z + coordinate.z % 8, source.level), true
end

function PlayerSpace:RegionCoordinateForSource(coordinate, regionCoordinate, sourceCoordinate)
    if
        not coordinate
        or not regionCoordinate
        or not sourceCoordinate
        or (regionCoordinate.x == sourceCoordinate.x and regionCoordinate.z == sourceCoordinate.z)
    then
        return coordinate
    end
    local candidate = Coordinates.FromAbsolute(
        coordinate.x + regionCoordinate.x - sourceCoordinate.x,
        coordinate.z + regionCoordinate.z - sourceCoordinate.z,
        regionCoordinate.level
    )
    local resolved, mappingReady = self:ToSource(candidate)
    if
        mappingReady
        and resolved.x == coordinate.x
        and resolved.z == coordinate.z
        and resolved.level == coordinate.level
    then
        return candidate
    end
    return nil
end

function PlayerSpace:PlayerCoordinate()
    local player = PlayerSpace.PlayerEntity()
    if not player then return nil end
    -- routeEnd is the server-backed destination of the player's current
    -- movement route. Using it prevents breadcrumbs that the server has
    -- already accepted as traversed from lingering ahead of the player model.
    local coordinate, mappingReady = self:ToSource(player.routeEnd or player.coordGrid)
    return mappingReady and coordinate or nil
end

function PlayerSpace:PhysicalCoordinate()
    local player = PlayerSpace.PlayerEntity()
    if not player then return nil end
    local coordinate, mappingReady = self:ToSource(player.coordGrid)
    return mappingReady and coordinate or nil
end

function PlayerSpace.new()
    return setmetatable({ regionSourcesByPhysicalZone = {} }, PlayerSpace)
end

function PlayerSpace:Reset()
    self.regionSourcesByPhysicalZone = {}
end

return PlayerSpace

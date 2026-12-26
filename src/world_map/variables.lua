local Coordinates = require("src/coordinates")
local MapCoordinates = require("src/world_map/coordinates")

local Variables = {}

local function readConfigs(namespace)
    local focus = namespace.WORLDMAP_FOCUS
    return namespace.WORLDMAP_PLAYER_COORD.value, namespace.WORLDMAP_ZOOM.value, focus and focus.value
end

function Variables.Read()
    local namespace = var and var.VarClient
    if not namespace then return nil end
    local ok, player, zoom, focus = pcall(readConfigs, namespace)
    if ok then return player, zoom, focus end
    return nil
end

function Variables.IsPlayer(coordinate)
    if
        not coordinate
        or (type(coordinate) ~= "table" and type(coordinate) ~= "userdata")
        or type(coordinate.x) ~= "number"
        or type(coordinate.z) ~= "number"
        or type(coordinate.level) ~= "number"
    then
        return false
    end
    local x, z, level = coordinate.x, coordinate.z, coordinate.level
    return math.tointeger(x) ~= nil
        and math.tointeger(z) ~= nil
        and math.tointeger(level) ~= nil
        and x >= Coordinates.MIN_WORLD_COORDINATE
        and x <= Coordinates.MAX_WORLD_COORDINATE
        and z >= Coordinates.MIN_WORLD_COORDINATE
        and z <= Coordinates.MAX_WORLD_COORDINATE
        and level >= 0
        and level <= 3
        and (x ~= 0 or z ~= 0)
end

function Variables.MapPosition(player, map)
    if map.name == "RuneScape Surface" then return MapCoordinates.ToSurface(player.x, player.z) end
    return MapCoordinates.ToMap(player.x, player.z, player.level, map)
end

return Variables

local MapCoordinates = require("src/world_map_coordinates")

local WorldMapRoute = {}

local YELLOW = 0xFFE7B5FF
local INSET = 2 -- Half of the three-unit stroke, rounded outward.

-- Keep indices into the source route; a corner belongs to both adjacent runs.
function WorldMapRoute.Build(route, transitions)
    local runs = {}
    local first, dx, dz
    for i = 2, #route do
        local from, to = route[i - 1], route[i]
        local stepX, stepZ = to.x - from.x, to.z - from.z
        local walking = from.level == 0 and to.level == 0
            and (not transitions or transitions[i] == nil)
            and stepX >= -1 and stepX <= 1 and stepZ >= -1 and stepZ <= 1
            and (stepX ~= 0 or stepZ ~= 0)
        if walking then
            local fromX, fromZ = MapCoordinates.ToSurface(from.x, from.z)
            local toX, toZ = MapCoordinates.ToSurface(to.x, to.z)
            walking = toX - fromX == stepX and toZ - fromZ == stepZ
        end
        if walking then
            if not first then
                first, dx, dz = i - 1, stepX, stepZ
            elseif stepX ~= dx or stepZ ~= dz then
                runs[#runs + 1], runs[#runs + 2] = first, i - 1
                first, dx, dz = i - 1, stepX, stepZ
            end
        elseif first then
            runs[#runs + 1], runs[#runs + 2] = first, i - 1
            first = nil
        end
    end
    if first then
        runs[#runs + 1], runs[#runs + 2] = first, #route
    end
    return runs
end

-- Clip one axis of a line expressed as start + t * delta, for t in [enter, leave].
local function clipAxis(start, delta, low, high, enter, leave)
    if delta == 0 then
        if start < low or start > high then return nil end
        return enter, leave
    end
    local near, far
    if delta > 0 then
        near, far = (low - start) / delta, (high - start) / delta
    else
        near, far = (high - start) / delta, (low - start) / delta
    end
    if near > enter then enter = near end
    if far < leave then leave = far end
    if enter >= leave then return nil end
    return enter, leave
end

function WorldMapRoute.Draw(canvas, route, runs, cursor, originX, originZ, units, width, height)
    if width <= 2 * INSET or height <= 2 * INSET then return 0 end
    local right, bottom = width - INSET, height - INSET
    local count = 0
    for i = 1, #runs, 2 do
        local first, last = runs[i], runs[i + 1]
        if last > cursor then
            if first < cursor then first = cursor end
            local from, to = route[first], route[last]
            local fromX, fromZ = MapCoordinates.ToSurface(from.x, from.z)
            local toX, toZ = MapCoordinates.ToSurface(to.x, to.z)
            local x0, y0 = (fromX - originX) * units, (originZ - fromZ) * units
            local dx, dy = (toX - fromX) * units, (fromZ - toZ) * units
            local enter, leave = clipAxis(x0, dx, INSET, right, 0, 1)
            if enter then
                enter, leave = clipAxis(y0, dy, INSET, bottom, enter, leave)
                if enter then
                    local x1, y1 = math.floor(x0 + enter * dx + 0.5), math.floor(y0 + enter * dy + 0.5)
                    local x2, y2 = math.floor(x0 + leave * dx + 0.5), math.floor(y0 + leave * dy + 0.5)
                    canvas:AddLine(x1, y1, x2, y2, 3, YELLOW)
                    count = count + 1
                end
            end
        end
    end
    return count
end

return WorldMapRoute

local MapCoordinates = require("src/world_map_coordinates")

local WorldMapRoute = {}

local YELLOW = 0xFFE7B5FF
local HALF_WIDTH = 1.5
local INSET = 2 -- Keep the rounded integer mesh inside the viewport.
local CORNER_TRIM = 8 -- UI units, capped at half of each neighboring leg.

-- Keep indices into the source route; a corner belongs to both adjacent runs.
function WorldMapRoute.Build(route, transitions, map)
    local runs = {}
    local first, dx, dz
    for i = 2, #route do
        local from, to = route[i - 1], route[i]
        local stepX, stepZ = to.x - from.x, to.z - from.z
        local walking = from.level == to.level
            and (not transitions or transitions[i] == nil)
            and stepX >= -1
            and stepX <= 1
            and stepZ >= -1
            and stepZ <= 1
            and (stepX ~= 0 or stepZ ~= 0)
        if walking then
            local fromX, fromZ = MapCoordinates.ToMap(from.x, from.z, from.level, map)
            local toX, toZ = MapCoordinates.ToMap(to.x, to.z, to.level, map)
            walking = fromX ~= nil and toX ~= nil and toX - fromX == stepX and toZ - fromZ == stepZ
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

local function triangle(canvas, ax, ay, bx, by, cx, cy)
    local area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    if area == 0 then return 0 end
    if area < 0 then
        bx, by, cx, cy = cx, cy, bx, by
    end
    canvas:AddTriangle(ax, ay, bx, by, cx, cy, YELLOW)
    return 1
end

-- A ribbon section shares its edge vertices with the next section, avoiding
-- the gaps left by independently capped native lines at direction changes.
local function stroke(canvas, x0, y0, nx0, ny0, x1, y1, nx1, ny1, right, bottom)
    local dx, dy = x1 - x0, y1 - y0
    if dx == 0 and dy == 0 then return 0 end
    local enter, leave = clipAxis(x0, dx, INSET, right, 0, 1)
    if not enter then return 0 end
    enter, leave = clipAxis(y0, dy, INSET, bottom, enter, leave)
    if not enter then return 0 end
    local dnx, dny = nx1 - nx0, ny1 - ny0
    local sx, sy = x0 + enter * dx, y0 + enter * dy
    local ex, ey = x0 + leave * dx, y0 + leave * dy
    local snx, sny = nx0 + enter * dnx, ny0 + enter * dny
    local enx, eny = nx0 + leave * dnx, ny0 + leave * dny
    local ax, ay = math.floor(sx + snx + 0.5), math.floor(sy + sny + 0.5)
    local bx, by = math.floor(sx - snx + 0.5), math.floor(sy - sny + 0.5)
    local cx, cy = math.floor(ex + enx + 0.5), math.floor(ey + eny + 0.5)
    local dx1, dy1 = math.floor(ex - enx + 0.5), math.floor(ey - eny + 0.5)
    return triangle(canvas, ax, ay, bx, by, cx, cy) + triangle(canvas, bx, by, dx1, dy1, cx, cy)
end

local function direction(route, first, last)
    -- Build splits map seams; each run has a translation-invariant delta.
    local dx, dy = route[last].x - route[first].x, route[first].z - route[last].z
    local length = math.sqrt(dx * dx + dy * dy)
    return dx / length, dy / length, length
end

local function cornerTrim(route, first, corner, last, cursor, units)
    if corner <= cursor then return 0 end
    local ix, iy, incoming = direction(route, math.max(first, cursor), corner)
    local ox, oy, outgoing = direction(route, corner, last)
    -- Collinear reversals do not have a nonzero fillet tangent.
    if ix * oy == iy * ox then return 0 end
    return math.min(CORNER_TRIM, incoming * units / 2, outgoing * units / 2)
end

local function bend(canvas, sx, sy, cx, cy, ex, ey, ix, iy, ox, oy, trim, right, bottom)
    local previousX, previousY = sx, sy
    local previousNX, previousNY = -iy * HALF_WIDTH, ix * HALF_WIDTH
    local count, steps = 0, math.max(2, math.ceil(trim / 2))
    for step = 1, steps do
        local t = step / steps
        local remaining = 1 - t
        local x = remaining * remaining * sx + 2 * remaining * t * cx + t * t * ex
        local y = remaining * remaining * sy + 2 * remaining * t * cy + t * t * ey
        local tx, ty = remaining * ix + t * ox, remaining * iy + t * oy
        local length = math.sqrt(tx * tx + ty * ty)
        local nx, ny = -ty / length * HALF_WIDTH, tx / length * HALF_WIDTH
        count = count + stroke(canvas, previousX, previousY, previousNX, previousNY, x, y, nx, ny, right, bottom)
        previousX, previousY, previousNX, previousNY = x, y, nx, ny
    end
    return count
end

function WorldMapRoute.Draw(canvas, route, runs, cursor, originX, originZ, units, width, height, map)
    if width <= 2 * INSET or height <= 2 * INSET then return 0 end
    local right, bottom = width - INSET, height - INSET
    local count = 0
    for i = 1, #runs, 2 do
        local first, last = runs[i], runs[i + 1]
        if last > cursor then
            local startTrim, endTrim = 0, 0
            if i > 1 and runs[i - 1] == first then
                startTrim = cornerTrim(route, runs[i - 2], first, last, cursor, units)
            end
            if runs[i + 2] == last then
                endTrim = cornerTrim(route, first, last, runs[i + 3], cursor, units)
            end
            first = math.max(first, cursor)
            local fromX, fromZ = MapCoordinates.ToMap(route[first].x, route[first].z, route[first].level, map)
            local toX, toZ = MapCoordinates.ToMap(route[last].x, route[last].z, route[last].level, map)
            local x0, y0 = (fromX - originX) * units, (originZ - fromZ) * units
            local x1, y1 = (toX - originX) * units, (originZ - toZ) * units
            local dx, dy = direction(route, first, last)
            local nx, ny = -dy * HALF_WIDTH, dx * HALF_WIDTH
            local endX, endY = x1 - dx * endTrim, y1 - dy * endTrim
            count = count
                + stroke(canvas, x0 + dx * startTrim, y0 + dy * startTrim, nx, ny, endX, endY, nx, ny, right, bottom)
            if endTrim > 0 then
                local ox, oy = direction(route, last, runs[i + 3])
                count = count
                    + bend(
                        canvas,
                        endX,
                        endY,
                        x1,
                        y1,
                        x1 + ox * endTrim,
                        y1 + oy * endTrim,
                        dx,
                        dy,
                        ox,
                        oy,
                        endTrim,
                        right,
                        bottom
                    )
            end
        end
    end
    return count
end

return WorldMapRoute

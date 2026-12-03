package.path = "./?.lua;./?/init.lua;" .. package.path

local WorldMapRoute = require("src/world_map_route")

local function point(x, z, level)
    return { x = x, z = z, level = level or 0 }
end

local function same(actual, expected, message)
    assert(#actual == #expected, message .. ": wrong length " .. #actual)
    for i = 1, #expected do
        assert(actual[i] == expected[i], message .. ": entry " .. i)
    end
end

same(WorldMapRoute.Build({}), {}, "empty route")
same(WorldMapRoute.Build({ point(0, 0) }), {}, "single node")
same(WorldMapRoute.Build({ point(0, 0), point(1, 0), point(2, 0), point(3, 0) }),
    { 1, 4 }, "straight walking compresses to one index pair")
same(WorldMapRoute.Build({ point(0, 0), point(1, 1), point(2, 2), point(1, 3), point(0, 4) }),
    { 1, 3, 3, 5 }, "diagonal direction changes share a corner")
local turn = { point(0, 0), point(1, 0), point(2, 0), point(2, 1), point(2, 2) }
same(WorldMapRoute.Build(turn), { 1, 3, 3, 5 }, "cardinal turns share a corner")

local transported = { point(0, 0), point(1, 0), point(2, 0), point(3, 0), point(4, 0) }
same(WorldMapRoute.Build(transported, { [3] = { transport = true } }), { 1, 2, 3, 5 },
    "an explicitly marked adjacent landing cannot be joined to departure")
same(WorldMapRoute.Build(transported, { [3] = false, [5] = true }), { 1, 2, 3, 4 },
    "any non-nil landing transition breaks its edge, including false")
same(WorldMapRoute.Build({ point(0, 0), point(1, 0), point(2, 0, 1), point(3, 0, 1),
    point(4, 0), point(5, 0) }), { 1, 2, 5, 6 }, "only level-zero walking segments render")
same(WorldMapRoute.Build({ point(0, 0), point(1, 0), point(3, 0), point(4, 0),
    point(4, 0), point(4, 1), point(4, 2) }), { 1, 2, 3, 4, 5, 7 },
    "gaps and duplicate positions break walking without discarding later valid steps")

local function lineCanvas()
    local canvas = { lines = {} }
    function canvas:AddLine(x, y, endX, endY, thickness, colour)
        self.lines[#self.lines + 1] = { x, y, endX, endY, thickness, colour }
    end
    return canvas
end

local function draw(route, runs, cursor, originX, originZ, units, width, height, expected)
    local canvas = lineCanvas()
    local count = WorldMapRoute.Draw(canvas, route, runs, cursor, originX, originZ, units, width, height)
    assert(count == #expected, "visible logical segment count")
    assert(#canvas.lines == count, "one unoutlined stroke for each visible run")
    for i, coords in ipairs(expected) do
        local line = canvas.lines[i]
        for axis = 1, 4 do
            assert(line[axis] == coords[axis],
                "clipped line endpoint " .. i .. ", coordinate " .. axis)
            assert(line[axis] == math.floor(line[axis]), "native canvas requires integer positions")
            local bound = (axis == 1 or axis == 3) and width or height
            assert(line[axis] >= line[5] / 2 and line[axis] <= bound - line[5] / 2,
                "the stroke stays inside the viewport")
        end
        local red, green, blue = (line[6] >> 24) & 0xFF, (line[6] >> 16) & 0xFF, (line[6] >> 8) & 0xFF
        assert((line[6] & 0xFF) == 0xFF and red >= 250 and green >= 215 and blue >= 145
            and red > blue and green > blue, "the route uses an opaque, bright icon-like yellow")
    end
end

local function walking(x0, z0, dx, dz, steps)
    local route = {}
    for i = 0, steps do route[#route + 1] = point(x0 + i * dx, z0 + i * dz) end
    return route, WorldMapRoute.Build(route)
end

local route, runs = walking(0, 15, 1, 0, 10)
draw(route, runs, 1, 0, 20, 10, 100, 100, { { 2, 50, 98, 50 } })
draw(route, runs, 5, 0, 20, 10, 100, 100, { { 40, 50, 98, 50 } })
draw(route, runs, #route, 0, 20, 10, 100, 100, {})
draw(route, runs, #route + 1, 0, 20, 10, 100, 100, {})
draw(turn, WorldMapRoute.Build(turn), 3, 0, 5, 10, 100, 100, { { 20, 50, 20, 30 } })
draw(transported, WorldMapRoute.Build(transported, { [3] = true }), 2,
    0, 5, 10, 100, 100, { { 20, 50, 40, 50 } })

for _, case in ipairs({
    { -2, 15, 1, 0, 4, { 2, 50, 20, 50 } }, -- left
    { 8, 15, 1, 0, 4, { 80, 50, 98, 50 } }, -- right
    { 5, 23, 0, -1, 6, { 50, 2, 50, 30 } }, -- top
    { 5, 13, 0, -1, 6, { 50, 70, 50, 98 } }, -- bottom
    { -5, 25, 1, -1, 20, { 2, 2, 98, 98 } }, -- both endpoints offscreen
}) do
    local clippedRoute, clippedRuns = walking(case[1], case[2], case[3], case[4], case[5])
    draw(clippedRoute, clippedRuns, 1, 0, 20, 10, 100, 100, { case[6] })
end

local offscreen, offscreenRuns = walking(-9, 15, 1, 0, 3)
draw(offscreen, offscreenRuns, 1, 0, 20, 10, 100, 100, {})
draw(route, runs, 1, 100, 20, 10, 100, 100, {})
draw(route, runs, 1, 0, 20, 10, 4, 100, {})
local shifted, shiftedRuns = walking(200, 310, 1, -1, 1)
draw(shifted, shiftedRuns, 1, 199, 311, 10, 100, 100, { { 10, 10, 20, 20 } })

local immutable = { point(0, 0), point(1, 0), point(2, 0), point(2, 1) }
local original, values = {}, {}
for i, node in ipairs(immutable) do
    original[i] = node
    values[i] = { node.x, node.z, node.level }
end
local landing = { [3] = false }
local indices = WorldMapRoute.Build(immutable, landing)
draw(immutable, indices, 1, -1, 3, 10, 100, 100, { { 10, 30, 20, 30 }, { 30, 30, 30, 20 } })
for i, node in ipairs(immutable) do
    assert(node == original[i] and node.x == values[i][1] and node.z == values[i][2]
        and node.level == values[i][3], "build/draw never mutate or copy route nodes")
end
assert(landing[3] == false and next(landing) == 3, "transition markers stay unchanged")
same(indices, { 1, 2, 3, 4 }, "build result is independent index pairs")

local haven = { point(3460, 1519), point(3461, 1519) }
draw(haven, WorldMapRoute.Build(haven), 1, 4160, 3315, 4, 100, 100,
    { { 16, 16, 20, 16 } })
local crossing = { point(3028, 3221), point(3029, 3221), point(3387, 1530), point(3388, 1530) }
draw(crossing, WorldMapRoute.Build(crossing, { [3] = true }), 1, 3000, 3330, 1, 1200, 200,
    { { 28, 109, 29, 109 }, { 1091, 8, 1092, 8 } })
same(WorldMapRoute.Build({ point(3390, 1408), point(3391, 1408),
    point(3392, 1408), point(3393, 1408) }), { 1, 2, 3, 4 },
    "walking across a pasted-area boundary must not draw a line across the surface map")

print("world-map route geometry tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path

local WorldMapRoute = require("src/world_map/route")
local MapCoordinates = require("src/world_map/coordinates")
local Fixture = require("tests/world_map/ui_canvas_fixture")
local canvasAPI = {}
Fixture.Install(canvasAPI)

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
same(
    WorldMapRoute.Build({ point(0, 0), point(1, 0), point(2, 0), point(3, 0) }),
    { 1, 4 },
    "straight walking compresses to one index pair"
)
same(
    WorldMapRoute.Build({ point(0, 0), point(1, 1), point(2, 2), point(1, 3), point(0, 4) }),
    { 1, 3, 3, 5 },
    "diagonal direction changes share a corner"
)
local turn = { point(0, 0), point(1, 0), point(2, 0), point(2, 1), point(2, 2) }
same(WorldMapRoute.Build(turn), { 1, 3, 3, 5 }, "cardinal turns share a corner")

local transported = { point(0, 0), point(1, 0), point(2, 0), point(3, 0), point(4, 0) }
same(
    WorldMapRoute.Build(transported, { [3] = { transport = true } }),
    { 1, 2, 3, 5 },
    "an explicitly marked adjacent landing cannot be joined to departure"
)
same(
    WorldMapRoute.Build(transported, { [3] = false, [5] = true }),
    { 1, 2, 3, 4 },
    "any non-nil landing transition breaks its edge, including false"
)
same(
    WorldMapRoute.Build({ point(0, 0), point(1, 0), point(2, 0, 1), point(3, 0, 1), point(4, 0), point(5, 0) }),
    { 1, 2, 5, 6 },
    "only level-zero walking segments render"
)
same(
    WorldMapRoute.Build({ point(0, 0), point(1, 0), point(3, 0), point(4, 0), point(4, 0), point(4, 1), point(4, 2) }),
    { 1, 2, 3, 4, 5, 7 },
    "gaps and duplicate positions break walking without discarding later valid steps"
)

local function meshCanvas()
    return canvasAPI.Canvas.new(Fixture.Parent({}))
end

local function validateMesh(canvas, width, height)
    for _, item in ipairs(canvas.items) do
        assert(item.kind == "triangle", "the route is one unoutlined ribbon mesh")
        for _, name in ipairs({ "x", "x1", "x2", "y", "y1", "y2" }) do
            local coordinate = item[name]
            assert(coordinate == math.floor(coordinate), "native canvas requires integer positions")
            local bound = name:sub(1, 1) == "x" and width or height
            assert(coordinate >= 0 and coordinate <= bound, "the full stroke stays inside the viewport")
        end
        assert(
            (item.x1 - item.x) * (item.y2 - item.y) > (item.y1 - item.y) * (item.x2 - item.x),
            "integer ribbon triangles must remain nondegenerate and consistently wound"
        )
        local red, green, blue = (item.colour >> 24) & 0xFF, (item.colour >> 16) & 0xFF, (item.colour >> 8) & 0xFF
        assert(
            (item.colour & 0xFF) == 0xFF and red >= 250 and green >= 215 and blue >= 145 and red > blue and green > blue,
            "the route keeps its opaque, bright icon-like yellow"
        )
    end
end

local function draw(route, runs, cursor, originX, originZ, units, width, height, expected, map)
    local canvas = meshCanvas()
    WorldMapRoute.Draw(canvas, route, runs, cursor, originX, originZ, units, width, height, map)
    validateMesh(canvas, width, height)
    if #expected == 0 then assert(#canvas.items == 0, "an invisible route must not leave drawables") end
    for _, coords in ipairs(expected) do
        for step = 0, 100 do
            local t = step / 100
            assert(
                Fixture.Covers(canvas, coords[1] + t * (coords[3] - coords[1]), coords[2] + t * (coords[4] - coords[2])),
                "the visible centerline must have seamless coverage"
            )
        end
    end
end

local function walking(x0, z0, dx, dz, steps)
    local route = {}
    for i = 0, steps do
        route[#route + 1] = point(x0 + i * dx, z0 + i * dz)
    end
    return route, WorldMapRoute.Build(route)
end

local route, runs = walking(0, 15, 1, 0, 10)
draw(route, runs, 1, 0, 20, 10, 100, 100, { { 2, 50, 98, 50 } })
draw(route, runs, 5, 0, 20, 10, 100, 100, { { 40, 50, 98, 50 } })
draw(route, runs, #route, 0, 20, 10, 100, 100, {})
draw(route, runs, #route + 1, 0, 20, 10, 100, 100, {})
draw(turn, WorldMapRoute.Build(turn), 3, 0, 5, 10, 100, 100, { { 20, 50, 20, 30 } })
draw(transported, WorldMapRoute.Build(transported, { [3] = true }), 2, 0, 5, 10, 100, 100, { { 20, 50, 40, 50 } })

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
    assert(
        node == original[i] and node.x == values[i][1] and node.z == values[i][2] and node.level == values[i][3],
        "build/draw never mutate or copy route nodes"
    )
end
assert(landing[3] == false and next(landing) == 3, "transition markers stay unchanged")
same(indices, { 1, 2, 3, 4 }, "build result is independent index pairs")

local haven = { point(3460, 1519), point(3461, 1519) }
draw(haven, WorldMapRoute.Build(haven), 1, 4160, 3315, 4, 100, 100, { { 16, 16, 20, 16 } })
local crossing = { point(3028, 3221), point(3029, 3221), point(3387, 1530), point(3388, 1530) }
draw(
    crossing,
    WorldMapRoute.Build(crossing, { [3] = true }),
    1,
    3000,
    3330,
    1,
    1200,
    200,
    { { 28, 109, 29, 109 }, { 1091, 8, 1092, 8 } }
)
same(
    WorldMapRoute.Build({ point(3390, 1408), point(3391, 1408), point(3392, 1408), point(3393, 1408) }),
    { 1, 2, 3, 4 },
    "walking across a pasted-area boundary must not draw a line across the surface map"
)

local prif = MapCoordinates.GetMap("Prifddinas")
local prifWalk = { point(2150, 3330, 1), point(2151, 3330, 1), point(2152, 3330, 1) }
same(WorldMapRoute.Build(prifWalk), {}, "the Surface does not render upper-floor walking")
same(WorldMapRoute.Build(prifWalk, nil, prif), { 1, 3 }, "Prifddinas renders base-plane walking in its central region")
draw(prifWalk, WorldMapRoute.Build(prifWalk, nil, prif), 1, 2149, 3334, 4, 100, 100, { { 4, 16, 12, 16 } }, prif)

for _, z in ipairs({ 3300, 3420 }) do
    local corner = { point(2109, z, 0), point(2110, z, 0), point(2111, z, 0), point(2112, z, 1), point(2113, z, 1) }
    local cornerRuns = WorldMapRoute.Build(corner, nil, prif)
    same(
        cornerRuns,
        { 1, 3, 4, 5 },
        "Prifddinas corner sections select ground floor without bridging the floor boundary"
    )
    local canvas = meshCanvas()
    WorldMapRoute.Draw(canvas, corner, cornerRuns, 1, 2108, z + 4, 4, 100, 100, prif)
    validateMesh(canvas, 100, 100)
    assert(
        Fixture.Covers(canvas, 12, 16)
            and Fixture.Covers(canvas, 16, 16)
            and not Fixture.Covers(canvas, 14.5, 16)
            and Fixture.Covers(canvas, 20, 16),
        "a floor change must leave a gap between the two map-visible runs"
    )
    same(
        WorldMapRoute.Build({ point(2110, z, 1), point(2111, z, 1) }, nil, prif),
        {},
        "the corner base plane is zero, not one"
    )
    same(
        WorldMapRoute.Build({ point(2112, z, 0), point(2113, z, 0) }, nil, prif),
        {},
        "the neighboring region base plane is one, not zero"
    )
end
same(
    WorldMapRoute.Build(
        { point(2302, 3330, 1), point(2303, 3330, 1), point(2304, 3330, 1), point(2305, 3330, 1) },
        nil,
        prif
    ),
    { 1, 2 },
    "walking must stop at the east edge of Prifddinas coverage"
)
same(
    WorldMapRoute.Build({ point(2150, 3454, 1), point(2150, 3455, 1), point(2150, 3456, 1) }, nil, prif),
    { 1, 2 },
    "walking must stop at the north edge of Prifddinas coverage"
)
same(
    WorldMapRoute.Build({ point(2150, 3263, 1), point(2150, 3264, 1), point(2150, 3265, 1) }, nil, prif),
    { 2, 3 },
    "walking must start within the south edge of Prifddinas coverage"
)
same(
    WorldMapRoute.Build({ point(2047, 3330, 1), point(2048, 3330, 1), point(2049, 3330, 1) }, nil, prif),
    { 2, 3 },
    "walking must start within the west edge of Prifddinas coverage"
)
same(
    WorldMapRoute.Build(
        { point(2150, 3330, 1), point(2151, 3330, 1), point(2152, 3330, 2), point(2153, 3330, 1), point(2154, 3330, 1) },
        nil,
        prif
    ),
    { 1, 2, 4, 5 },
    "an upper-floor excursion cannot connect two base-plane stretches"
)
same(
    WorldMapRoute.Build(prifWalk, { [2] = false }, prif),
    { 2, 3 },
    "Prifddinas transitions split adjacent tiles just as on the Surface"
)

do
    local rounded = {}
    for x = 2149, 2156 do
        rounded[#rounded + 1] = point(x, 3330, 1)
    end
    for z = 3329, 3322, -1 do
        rounded[#rounded + 1] = point(2156, z, 1)
    end
    local roundedRuns = WorldMapRoute.Build(rounded, nil, prif)
    local canvas = meshCanvas()
    WorldMapRoute.Draw(canvas, rounded, roundedRuns, 1, 2148, 3335, 4, 100, 100, prif)
    validateMesh(canvas, 100, 100)
    assert(
        Fixture.Covers(canvas, 4, 20) and Fixture.Covers(canvas, 32, 52) and not Fixture.Covers(canvas, 32, 20),
        "Prifddinas bends retain endpoints and round their corner"
    )
    canvas = meshCanvas()
    WorldMapRoute.Draw(canvas, rounded, roundedRuns, 7, 2148, 3335, 4, 100, 100, prif)
    validateMesh(canvas, 100, 100)
    assert(
        Fixture.Covers(canvas, 28, 20) and not Fixture.Covers(canvas, 20, 20),
        "Prifddinas route progress trims the same rounded run"
    )
    local clipped = {}
    for x = 2148, 2158 do
        clipped[#clipped + 1] = point(x, 3330, 1)
    end
    draw(clipped, WorldMapRoute.Build(clipped, nil, prif), 1, 2150, 3334, 4, 25, 50, { { 2, 16, 23, 16 } }, prif)
end

do
    local rounded = {}
    for x = 1, 8 do
        rounded[#rounded + 1] = point(x, 15)
    end
    for z = 14, 8, -1 do
        rounded[#rounded + 1] = point(8, z)
    end
    local roundedCanvas = meshCanvas()
    WorldMapRoute.Draw(roundedCanvas, rounded, WorldMapRoute.Build(rounded), 1, 0, 20, 4, 100, 100)
    validateMesh(roundedCanvas, 100, 100)
    assert(
        Fixture.Covers(roundedCanvas, 4, 20) and Fixture.Covers(roundedCanvas, 32, 48),
        "rounding must preserve both route endpoints"
    )
    assert(not Fixture.Covers(roundedCanvas, 32, 20), "the sharp corner must be replaced, not just overpainted")
    for step = 0, 100 do
        local t, r = step / 100, 1 - step / 100
        assert(
            Fixture.Covers(
                roundedCanvas,
                r * r * 24 + 2 * r * t * 32 + t * t * 32,
                r * r * 20 + 2 * r * t * 20 + t * t * 28
            ),
            "the rounded bend and its straight joins must have no gaps"
        )
    end
    local directions = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
    for _, incoming in ipairs(directions) do
        for _, outgoing in ipairs(directions) do
            if incoming[1] * outgoing[2] ~= incoming[2] * outgoing[1] then
                local path = {}
                for step = 8, 0, -1 do
                    path[#path + 1] = point(1000 - incoming[1] * step, 1000 + incoming[2] * step)
                end
                for step = 1, 8 do
                    path[#path + 1] = point(1000 + outgoing[1] * step, 1000 - outgoing[2] * step)
                end
                local canvas = meshCanvas()
                WorldMapRoute.Draw(canvas, path, WorldMapRoute.Build(path), 1, 990, 1010, 4, 100, 100)
                validateMesh(canvas, 100, 100)
                local il = math.sqrt(incoming[1] ^ 2 + incoming[2] ^ 2)
                local ol = math.sqrt(outgoing[1] ^ 2 + outgoing[2] ^ 2)
                local sx, sy = 40 - incoming[1] / il * 8, 40 - incoming[2] / il * 8
                local ex, ey = 40 + outgoing[1] / ol * 8, 40 + outgoing[2] / ol * 8
                for step = 0, 64 do
                    local t, r = step / 64, 1 - step / 64
                    assert(
                        Fixture.Covers(
                            canvas,
                            r * r * sx + 2 * r * t * 40 + t * t * ex,
                            r * r * sy + 2 * r * t * 40 + t * t * ey
                        ),
                        "every cardinal/diagonal turn must remain seamless through its rounded bend"
                    )
                end
            end
        end
    end
    for _, zoom in ipairs({ 1.5, 2, 3, 4, 8 }) do
        local short = { point(20, 15), point(21, 15), point(21, 16), point(22, 16) }
        local canvas = meshCanvas()
        WorldMapRoute.Draw(canvas, short, WorldMapRoute.Build(short), 1, 0, 20, zoom, 250, 100)
        validateMesh(canvas, 250, 100)
        assert(
            Fixture.Covers(canvas, 20 * zoom, 5 * zoom) and Fixture.Covers(canvas, 22 * zoom, 4 * zoom),
            "short adjacent bends must not overlap trims past either endpoint at any zoom"
        )
    end
    for _, origin in ipairs({ { 7, 16 }, { -15, 16 }, { 7, 38 }, { -15, 38 } }) do
        local canvas = meshCanvas()
        WorldMapRoute.Draw(canvas, rounded, WorldMapRoute.Build(rounded), 1, origin[1], origin[2], 4, 100, 100)
        validateMesh(canvas, 100, 100)
    end
    local reversal = { point(1, 15), point(2, 15), point(3, 15), point(2, 15), point(1, 15) }
    draw(reversal, WorldMapRoute.Build(reversal), 1, 0, 20, 4, 100, 100, { { 4, 20, 12, 20 }, { 12, 20, 4, 20 } })
    local progressed = meshCanvas()
    WorldMapRoute.Draw(progressed, rounded, WorldMapRoute.Build(rounded), 7, 0, 20, 4, 100, 100)
    assert(
        Fixture.Covers(progressed, 28, 20) and not Fixture.Covers(progressed, 20, 20),
        "a cursor immediately before a bend must trim the curve to the remaining route"
    )
end

print("world-map route geometry tests passed")

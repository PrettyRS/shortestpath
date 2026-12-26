package.path = "./?.lua;./?/init.lua;" .. package.path

local function expect(actual, expected, message)
    if actual ~= expected then
        error(message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local function vector(x, y, z)
    return { x = x, y = y, z = z }
end

Vector3 = { new = vector }
ShapeData = {
    new = function() return { positions = {}, rgba = {}, tris = {} } end,
}

local draws = {}
ShapeList = {
    Draw = function(settings) draws[#draws + 1] = settings end,
}
World = {
    GetGroundHeight = function(level, x, z)
        return level * 100 + x / 512 + z / 512, true
    end,
}

local coordinate = {
    level = 2,
    ToCoordFine = function()
        return { position = vector(5120, 0, 7168) }
    end,
}

local Breadcrumb = require("src/ui/breadcrumb")
expect(Breadcrumb.Draw({ coordGrid = coordinate }), true, "breadcrumb draws")
expect(#draws, 1, "breadcrumb uses one direct draw submission")
expect(#draws[1].shapeData.positions, 72, "breadcrumb geometry has 24 triangles")
expect(draws[1].translation.x, 5120, "breadcrumb is centred on tile x")
expect(draws[1].translation.z, 7168, "breadcrumb is centred on tile z")
expect(draws[1].translation.y, 224, "breadcrumb starts at ground height")
expect(draws[1].colour, 0xFFFF50FF, "breadcrumb uses its bright yellow colour")

Breadcrumb.BeginFrame(1.0)
Breadcrumb.Draw({ coordGrid = coordinate })
expect(#draws, 2, "breadcrumb is submitted independently each frame")
expect(draws[2].shapeData, draws[1].shapeData, "geometry is cached without a native instance")
expect(draws[2].translation.y, 244, "breadcrumb animation advances locally")

local ok, message = Breadcrumb.Draw({})
expect(ok, false, "missing coordinate is rejected")
expect(message, "coordGrid is required", "missing coordinate error is useful")

Breadcrumb.Reset()
local onDraw
Event = {
    Draw = {
        Subscribe = function(_, callback) onDraw = callback end,
        Unsubscribe = function() onDraw = nil end,
    },
}
local removeFirst = Breadcrumb.Place(coordinate)
local removeSecond = Breadcrumb.Place(coordinate)
onDraw({ timeDeltaSecs = 1.0 })
expect(#draws, 4, "both placed markers draw without BeginFrame")
expect(draws[3].translation.y, 244, "placed markers bounce automatically")
removeFirst()
onDraw({ timeDeltaSecs = 1.0 })
expect(#draws, 5, "removing one marker leaves the other at the same tile")
expect(draws[5].translation.y, 224, "remaining marker finishes its bounce")
removeSecond()
expect(onDraw, nil, "last removal stops drawing")
Breadcrumb.Place(coordinate)
Breadcrumb.Reset()
expect(onDraw, nil, "reset stops placed markers")
print("breadcrumb tests passed")

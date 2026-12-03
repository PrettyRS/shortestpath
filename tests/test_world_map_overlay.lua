package.path = "./?.lua;" .. package.path

local Fixture = require("tests/ui_canvas_fixture")
ui = {}
local state = Fixture.Install(ui)
local Overlay = require("src/world_map_overlay")
local viewport = Fixture.Parent({ xyGlobal = { x = 100, y = 50 }, width = 100, height = 100, enabled = true })
local overlay = Overlay.new()
local destination = { x = 1012, z = 1988, level = 0 }
local route = {}
for x = 1002, 1012 do route[#route + 1] = { x = x, z = 1998, level = 0 } end
for z = 1997, 1988, -1 do route[#route + 1] = { x = 1012, z = z, level = 0 } end
local function draw(units, centreX, centreY)
    units, centreX, centreY = units or 4, centreX or 48, centreY or 48
    overlay:Draw(viewport, destination.x - (viewport.xyGlobal.x + centreX) / units,
        destination.z + (viewport.xyGlobal.y + centreY) / units, units)
    return overlay.canvas
end
local function marker(canvas)
    for _, item in ipairs(canvas.items) do if item.kind == "sprite" then return item end end
end

assert(overlay:SetPath(destination, route, nil, 1))
local canvas = draw()
local icon = assert(marker(canvas))
assert(icon.spriteID == 21039 and icon.colour == 0xFFFFFFFF
    and icon.x + icon.width / 2 == 48 and icon.y + icon.height / 2 == 48,
    "the requested settings icon must be centred on the selected source tile without tint")
assert(#canvas.items == 3 and canvas.items[1].kind == "line" and canvas.items[3] == icon,
    "the walking route must render beneath the destination sprite")
assert(canvas.enabled == false and canvas.clickthrough == true and viewport.enabled,
    "the decorative overlay must not intercept native map input")
local initialClears, initialRuns = canvas.clears, overlay.runs
assert(not overlay:SetPath(destination, route, nil, 1))
assert(draw() == canvas and canvas.clears == initialClears and #state.created == 1,
    "an unchanged view must reuse its native canvas and draw commands")
for _, units in ipairs({ 1.5, 2, 3, 4, 8 }) do
    canvas = draw(units)
    icon = assert(marker(canvas))
    assert(icon.width == 16 and icon.height == 16 and icon.x == 40 and icon.y == 40,
        "the sprite must retain its original 16-by-16 size across zoom levels")
end
canvas = draw(4, 40, 48)
assert(marker(canvas).x == 32, "panning must move the destination sprite with the projected tile")
overlay:SetPath(destination, route, nil, 8)
canvas = draw()
assert(overlay.runs == initialRuns and canvas.items[1].x == 36,
    "route progress must trim the walking preview without rebuilding the collinear runs")
for _, point in ipairs({ { 0, 48 }, { 100, 48 }, { 48, 0 }, { 48, 100 } }) do
    canvas = draw(4, point[1], point[2])
    icon = assert(marker(canvas))
    assert(icon.x >= 0 and icon.y >= 0 and icon.x + icon.width <= 100 and icon.y + icon.height <= 100,
        "an edge marker must not draw outside the world-map viewport")
    assert(icon.uvs and icon.uvs.width == icon.width / 16 and icon.uvs.height == icon.height / 16,
        "partially visible sprites must crop their UVs instead of squashing the full sprite")
end
canvas = draw(4, -40, 48)
assert(not marker(canvas), "a fully offscreen destination must not leave a clamped sprite on the map")
overlay:Hide(viewport)
assert(canvas.hidden, "unverified projection must hide the overlay")
canvas = draw()
assert(not canvas.hidden and marker(canvas), "verified projection must restore the selected destination")
local old = canvas
viewport.widgets = {} -- Native tree rebuild invalidates the former dynamic child.
canvas = draw()
assert(canvas ~= old and not old.destroyed and marker(canvas),
    "a native rebuild must recreate our canvas without destroying a stale native handle")
overlay:SetPath({ x = 1012, z = 1988, level = 1 }, nil)
canvas = draw()
assert(not marker(canvas), "the Surface overlay must not plot an upper-floor destination on level zero")
overlay:SetPath(nil)
draw()
assert(canvas.destroyed, "clearing a visible path must destroy its map drawables")
overlay:SetPath(destination, route, nil, 1)
canvas = draw()
overlay:Destroy(viewport)
assert(canvas.destroyed and overlay.destination == nil and overlay.route == nil,
    "shutdown must release both native map drawables and retained route coordinates")

do
    local haven = Overlay.new()
    local havenRoute = { { x = 3460, z = 1519, level = 0 }, { x = 3461, z = 1519, level = 0 } }
    haven:SetPath(havenRoute[2], havenRoute)
    haven:Draw(viewport, 4160 - viewport.xyGlobal.x / 4, 3315 + viewport.xyGlobal.y / 4, 4)
    local canvas = haven.canvas
    local icon = assert(marker(canvas))
    assert(icon.x + icon.width / 2 == 20 and icon.y + icon.height / 2 == 16,
        "Havenhythe source destinations must be marked at their surface-map coordinates")
    assert(canvas.items[1].kind == "line" and canvas.items[1].x == 16
        and canvas.items[1].endX == 20 and canvas.items[1].y == 16,
        "Havenhythe route strokes must use the same transform as the destination marker")
    haven:Destroy(viewport)
end

print("world-map overlay tests passed")

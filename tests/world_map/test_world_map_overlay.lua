package.path = "./?.lua;" .. package.path

local Fixture = require("tests/world_map/ui_canvas_fixture")
ui = {}
local state = Fixture.Install(ui)
local Overlay = require("src/world_map/overlay")
local MapCoordinates = require("src/world_map/coordinates")
local viewport = Fixture.Parent({ xyGlobal = { x = 100, y = 50 }, width = 100, height = 100, enabled = true })
local overlay = Overlay.new()
local destination = { x = 1012, z = 1988, level = 0 }
local route = {}
for x = 1002, 1012 do
    route[#route + 1] = { x = x, z = 1998, level = 0 }
end
for z = 1997, 1988, -1 do
    route[#route + 1] = { x = 1012, z = z, level = 0 }
end
local function draw(units, centreX, centreY)
    units, centreX, centreY = units or 4, centreX or 48, centreY or 48
    overlay:Draw(
        viewport,
        destination.x - (viewport.xyGlobal.x + centreX) / units,
        destination.z + (viewport.xyGlobal.y + centreY) / units,
        units
    )
    return overlay.categoryID and viewport:GetChild(overlay.categoryID, overlay.dynamicID)
end
local function marker(canvas)
    for _, item in ipairs(canvas.items) do
        if item.kind == "sprite" then return item end
    end
end

assert(overlay:SetPath(destination, route, nil, 1))
local canvas = draw()
local icon = assert(marker(canvas))
assert(
    icon.spriteID == 21039
        and icon.colour == 0xFFFFFFFF
        and icon.x + icon.width / 2 == 48
        and icon.y + icon.height / 2 == 48,
    "the requested settings icon must be centred on the selected source tile without tint"
)
assert(
    canvas.items[1].kind == "triangle" and canvas.items[#canvas.items] == icon,
    "the walking route must render beneath the destination sprite"
)
assert(
    canvas.enabled == false and canvas.clickthrough == true and viewport.enabled,
    "the decorative overlay must not intercept native map input"
)
assert(rawget(overlay, "canvas") == nil, "the overlay must not retain a native canvas wrapper")
local initialClears, initialRuns = canvas.clears, overlay.runs
assert(not overlay:SetPath(destination, route, nil, 1))
assert(
    draw() == canvas and canvas.clears == initialClears and #state.created == 1,
    "an unchanged view must reuse its native canvas and draw commands"
)
for _, units in ipairs({ 1.5, 2, 3, 4, 8 }) do
    canvas = draw(units)
    icon = assert(marker(canvas))
    assert(
        icon.width == 16 and icon.height == 16 and icon.x == 40 and icon.y == 40,
        "the sprite must retain its original 16-by-16 size across zoom levels"
    )
end
canvas = draw(4, 40, 48)
assert(marker(canvas).x == 32, "panning must move the destination sprite with the projected tile")
overlay:SetPath(destination, route, nil, 8)
canvas = draw()
assert(
    overlay.runs == initialRuns and Fixture.Covers(canvas, 36, 8) and not Fixture.Covers(canvas, 20, 8),
    "route progress must trim the walking preview without rebuilding the collinear runs"
)
for _, point in ipairs({ { 0, 48 }, { 100, 48 }, { 48, 0 }, { 48, 100 } }) do
    canvas = draw(4, point[1], point[2])
    icon = assert(marker(canvas))
    assert(
        icon.x >= 0 and icon.y >= 0 and icon.x + icon.width <= 100 and icon.y + icon.height <= 100,
        "an edge marker must not draw outside the world-map viewport"
    )
    assert(
        icon.uvs and icon.uvs.width == icon.width / 16 and icon.uvs.height == icon.height / 16,
        "partially visible sprites must crop their UVs instead of squashing the full sprite"
    )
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
assert(
    canvas ~= old and not old.destroyed and marker(canvas),
    "a native rebuild must recreate our canvas without destroying a stale native handle"
)
local reusedKey = overlay.categoryID .. ":" .. overlay.dynamicID
local foreign = { type = "sprite", hidden = false, Destroy = function() error("foreign component destroyed") end }
viewport.widgets[reusedKey] = foreign
overlay:Hide(viewport)
assert(not foreign.hidden, "hiding must not mutate a reused non-canvas child")
overlay:Detach(viewport)
assert(
    viewport.widgets[reusedKey] == foreign and not foreign.hidden and overlay.route == route,
    "detaching must not destroy a reused non-canvas child or lose the route"
)
canvas = draw()
assert(
    canvas ~= foreign and viewport.widgets[reusedKey] == foreign and marker(canvas),
    "drawing must create a new owned canvas when the previous ID is reused by another type"
)
local replacedKey = overlay.categoryID .. ":" .. overlay.dynamicID
viewport.widgets[replacedKey] = { type = "label", Destroy = function() error("foreign component destroyed") end }
local replaced = viewport.widgets[replacedKey]
canvas = draw()
assert(
    canvas ~= replaced and viewport.widgets[replacedKey] == replaced and marker(canvas),
    "drawing must not call Canvas methods on a reused child of another type"
)
overlay:Detach(viewport)
assert(
    canvas.destroyed and viewport.widgets[reusedKey] == foreign and overlay.destination == destination,
    "detaching must release only the owned canvas and retain the selected route"
)
canvas = draw()
assert(marker(canvas), "drawing after detaching must preserve the selected route")
local orphan = canvas
overlay:Detach(nil)
assert(
    not orphan.destroyed and not overlay.categoryID and overlay.route == route,
    "detaching an unloaded parent must forget the child without dereferencing or losing the route"
)
viewport.widgets = {}
canvas = draw()
assert(canvas ~= orphan and marker(canvas), "reopening the map must recreate its selected route")
local previousParentCanvas = canvas
local replacementViewport = Fixture.Parent({
    xyGlobal = viewport.xyGlobal,
    width = viewport.width,
    height = viewport.height,
    enabled = true,
})
overlay:Draw(
    replacementViewport,
    destination.x - (replacementViewport.xyGlobal.x + 48) / 4,
    destination.z + (replacementViewport.xyGlobal.y + 48) / 4,
    4
)
local replacementCanvas = replacementViewport:GetChild(overlay.categoryID, overlay.dynamicID)
assert(
    replacementCanvas ~= previousParentCanvas and marker(replacementCanvas) and overlay.route == route,
    "drawing on a replacement parent must not drop the selected route"
)
overlay:Detach(replacementViewport)
assert(
    replacementCanvas.destroyed and not previousParentCanvas.destroyed,
    "detaching from the replacement parent must not touch the previous parent"
)
canvas = draw()
assert(marker(canvas), "the original viewport must still be able to draw its selected route")
overlay:SetPath({ x = 1012, z = 1988, level = 1 }, nil)
canvas = draw()
assert(not marker(canvas), "the Surface overlay must not plot an upper-floor destination on level zero")
overlay:SetPath(nil)
draw()
assert(canvas.destroyed, "clearing a visible path must destroy its map drawables")
overlay:SetPath(destination, route, nil, 1)
canvas = draw()
overlay:Destroy(viewport)
assert(
    canvas.destroyed and overlay.destination == nil and overlay.route == nil,
    "shutdown must release both native map drawables and retained route coordinates"
)

do
    local haven = Overlay.new()
    local havenRoute = { { x = 3460, z = 1519, level = 0 }, { x = 3461, z = 1519, level = 0 } }
    haven:SetPath(havenRoute[2], havenRoute)
    haven:Draw(viewport, 4160 - viewport.xyGlobal.x / 4, 3315 + viewport.xyGlobal.y / 4, 4)
    local havenCanvas = viewport:GetChild(haven.categoryID, haven.dynamicID)
    local havenIcon = assert(marker(havenCanvas))
    assert(
        havenIcon.x + havenIcon.width / 2 == 20 and havenIcon.y + havenIcon.height / 2 == 16,
        "Havenhythe source destinations must be marked at their surface-map coordinates"
    )
    assert(
        Fixture.Covers(havenCanvas, 16, 16) and Fixture.Covers(havenCanvas, 20, 16),
        "Havenhythe route strokes must use the same transform as the destination marker"
    )
    haven:Destroy(viewport)
end

do
    local owner = Overlay.new()
    owner:SetPath(destination, route, nil, 1)
    owner:Draw(
        viewport,
        destination.x - (viewport.xyGlobal.x + 48) / 4,
        destination.z + (viewport.xyGlobal.y + 48) / 4,
        4
    )
    local key = owner.categoryID .. ":" .. owner.dynamicID
    local foreignChild = { type = "sprite", Destroy = function() error("foreign component destroyed") end }
    viewport.widgets[key] = foreignChild
    owner:Destroy(viewport)
    assert(
        viewport.widgets[key] == foreignChild
            and owner.categoryID == nil
            and owner.destination == nil
            and owner.route == nil,
        "destroying must leave a reused foreign child intact while releasing route state"
    )
end

do
    local wrappedViewport = Fixture.Parent({
        xyGlobal = { x = 100, y = 50 },
        width = 100,
        height = 100,
        enabled = true,
    })
    local getChild = wrappedViewport.GetChild
    local lastWrapper
    function wrappedViewport:GetChild(categoryID, dynamicID)
        local child = getChild(self, categoryID, dynamicID)
        if not child then return nil end
        if lastWrapper then lastWrapper.valid = false end
        local wrapper = { valid = true }
        setmetatable(wrapper, {
            __index = function(handle, key)
                assert(handle.valid, "a stale native canvas wrapper was dereferenced")
                return child[key]
            end,
            __newindex = function(handle, key, value)
                assert(handle.valid, "a stale native canvas wrapper was modified")
                child[key] = value
            end,
        })
        lastWrapper = wrapper
        return wrapper
    end
    local wrapped = Overlay.new()
    wrapped:SetPath(destination, route, nil, 1)
    local before = #state.created
    local mapX = destination.x - (wrappedViewport.xyGlobal.x + 48) / 4
    local mapZ = destination.z + (wrappedViewport.xyGlobal.y + 48) / 4
    wrapped:Draw(wrappedViewport, mapX, mapZ, 4)
    local rawCanvas = state.created[#state.created]
    local clears = rawCanvas.clears
    local firstWrapper = wrappedViewport:GetChild(wrapped.categoryID, wrapped.dynamicID)
    wrapped:Draw(wrappedViewport, mapX, mapZ, 4)
    assert(
        not firstWrapper.valid and rawCanvas.clears == clears and #state.created == before + 1,
        "fresh wrappers for the same live canvas must preserve unchanged drawing"
    )
    wrapped:Hide(wrappedViewport)
    assert(rawCanvas.hidden, "hiding must use the current live canvas wrapper")
    wrapped:Draw(wrappedViewport, mapX, mapZ, 4)
    assert(
        not rawCanvas.hidden and marker(rawCanvas) and #state.created == before + 1,
        "the live canvas must redraw after hiding without a replacement allocation"
    )
    wrapped:Destroy(wrappedViewport)
    assert(
        rawCanvas.destroyed and wrapped.destination == nil and wrapped.route == nil,
        "destroying must resolve a fresh live wrapper and discard route data"
    )
end

do
    local prif = MapCoordinates.GetMap("Prifddinas")
    local surface = MapCoordinates.GetMap("RuneScape Surface")
    local mapOverlay = Overlay.new()
    local mapViewport = Fixture.Parent({
        xyGlobal = { x = 100, y = 50 },
        width = 100,
        height = 100,
        enabled = true,
    })
    local corner = {
        { x = 2109, z = 3300, level = 0 },
        { x = 2110, z = 3300, level = 0 },
        { x = 2111, z = 3300, level = 0 },
        { x = 2112, z = 3300, level = 1 },
        { x = 2113, z = 3300, level = 1 },
    }
    local function onMap(map, x, z)
        mapOverlay:Draw(
            mapViewport,
            x - (mapViewport.xyGlobal.x + 48) / 4,
            z + (mapViewport.xyGlobal.y + 48) / 4,
            4,
            map
        )
        return mapViewport:GetChild(mapOverlay.categoryID, mapOverlay.dynamicID)
    end
    mapOverlay:SetPath(corner[5], corner)
    local mapCanvas = onMap(surface, 2113, 3300)
    local surfaceRuns = mapOverlay.runs
    assert(
        #surfaceRuns == 2
            and surfaceRuns[1] == 1
            and surfaceRuns[2] == 3
            and not marker(mapCanvas)
            and Fixture.Covers(mapCanvas, 40, 48)
            and not Fixture.Covers(mapCanvas, 44, 48),
        "the Surface draws only the level-zero section and hides a Prifddinas destination"
    )
    local clears = mapCanvas.clears
    mapCanvas = onMap(prif, 2113, 3300)
    local prifRuns = mapOverlay.runs
    assert(
        mapCanvas.clears == clears + 1
            and prifRuns ~= surfaceRuns
            and #prifRuns == 4
            and prifRuns[1] == 1
            and prifRuns[2] == 3
            and prifRuns[3] == 4
            and prifRuns[4] == 5
            and marker(mapCanvas).x + marker(mapCanvas).width / 2 == 48
            and Fixture.Covers(mapCanvas, 40, 48)
            and Fixture.Covers(mapCanvas, 44, 48)
            and not Fixture.Covers(mapCanvas, 42, 48),
        "switching maps with the same route must rebuild the runs, marker, and cached drawing"
    )
    clears = mapCanvas.clears
    assert(
        onMap(prif, 2113, 3300).clears == clears and mapOverlay.runs == prifRuns,
        "drawing the same map again must reuse the prepared runs and canvas commands"
    )
    mapCanvas = onMap(surface, 2113, 3300)
    assert(
        mapCanvas.clears == clears + 1
            and mapOverlay.runs ~= prifRuns
            and not marker(mapCanvas)
            and not Fixture.Covers(mapCanvas, 44, 48),
        "switching back must not retain Prifddinas triangles or its marker"
    )
    onMap(prif, 2113, 3300)
    local upper = {
        { x = 2150, z = 3330, level = 1 },
        { x = 2151, z = 3330, level = 1 },
        { x = 2152, z = 3330, level = 1 },
    }
    mapOverlay:SetPath(upper[3], upper)
    local retainedRuns = mapOverlay.runs
    assert(
        #retainedRuns == 2 and retainedRuns[1] == 1 and retainedRuns[2] == 3,
        "SetPath must build replacement route runs against the currently selected map"
    )
    mapCanvas = onMap(prif, 2152, 3330)
    assert(
        mapOverlay.runs == retainedRuns
            and marker(mapCanvas)
            and Fixture.Covers(mapCanvas, 40, 48)
            and Fixture.Covers(mapCanvas, 48, 48),
        "a replacement level-one route must render without an extra map-triggered rebuild"
    )
    for _, z in ipairs({ 3300, 3420 }) do
        mapOverlay:SetPath({ x = 2111, z = z, level = 0 }, nil)
        assert(
            marker(onMap(prif, 2111, z)),
            "Prifddinas must show a level-zero destination in each western corner section"
        )
        mapOverlay:SetPath({ x = 2111, z = z, level = 1 }, nil)
        assert(
            not marker(onMap(prif, 2111, z)),
            "Prifddinas must hide a non-base-plane destination in each corner section"
        )
    end
    mapOverlay:SetPath({ x = 2304, z = 3330, level = 1 }, nil)
    assert(not marker(onMap(prif, 2304, 3330)), "Prifddinas must hide a destination just outside map coverage")
    mapOverlay:Destroy(mapViewport)
end

print("world-map overlay tests passed")

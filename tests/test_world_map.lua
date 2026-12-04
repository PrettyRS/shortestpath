package.path = "./?.lua;./?/init.lua;" .. package.path
local CanvasFixture = require("tests/ui_canvas_fixture")

local allocations = 0
CoordGrid = {
    new = function(level, mapX, mapZ, localX, localZ)
        allocations = allocations + 1
        return {
            level = level,
            x = mapX * 64 + localX,
            z = mapZ * 64 + localZ,
        }
    end,
}

local function event()
    local listeners = {}
    return {
        listeners = listeners,
        Subscribe = function(name, callback) listeners[name] = callback end,
        Unsubscribe = function(name) listeners[name] = nil end,
        Fire = function(payload)
            for _, callback in pairs(listeners) do callback(payload) end
        end,
    }
end

Event = {
    Logic = event(),
    MiniMenuReady = event(),
    WindowSizeChanged = event(),
    WindowFocusChanged = event(),
}
local viewportID = (1422 << 16) | 4
local pinID = (1422 << 16) | 5
local nameID = (1422 << 16) | 6
local canvasID = (1421 << 16)
id = { Component = {
    WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER = viewportID,
    WORLDMAP_V2_UI__YOU_ARE_HERE = pinID,
    WORLDMAP_V2_UI__MAPNAME = nameID,
    WORLDMAP_V2__GAME_WORLD = canvasID,
} }
local hoverHook, repeatHook, leaveHook = 1, 2, 3
local clickHook, holdHook, releaseHook, wheelHook = 4, 5, 6, 7
local activeInterface
local iteratorReportsVisibility = true
local function proxy(object, owner)
    if not object then return nil end
    owner = owner or activeInterface
    local function live()
        if activeInterface ~= owner then
            error("unloaded or replaced native wrapper accessed")
        end
    end
    return setmetatable({}, {
        __index = function(_, key)
            live()
            if key == "GetComponent" and object == owner then
                return function(_, staticID) return proxy(object:GetComponent(staticID), owner) end
            end
            if key == "GetChild" and object.GetChild then
                return function(_, categoryID, dynamicID)
                    return proxy(object:GetChild(categoryID, dynamicID), owner)
                end
            end
            return object[key]
        end,
        __newindex = function(_, key, value)
            live()
            object[key] = value
        end,
    })
end
local deadComponent = setmetatable({}, {
    __index = function() error("queued native component was already destroyed") end,
    __newindex = function() error("queued native component was already destroyed") end,
})
ui = {
    Hook = {
        ONMOUSEOVER = hoverHook, ONMOUSEREPEAT = repeatHook, ONMOUSELEAVE = leaveHook,
        ONCLICK = clickHook, ONHOLD = holdHook, ONRELEASE = releaseHook, ONSCROLLWHEEL = wheelHook,
    },
    ComponentType = { SPRITE = 1, LABEL = 2, LAYER = 3 },
    Interfaces = {
        GetComponent = function(_, combinedID)
            assert(combinedID == canvasID)
            local canvas = activeInterface and activeInterface.canvas
            return proxy(canvas)
        end,
        GetInterface = function(_, interfaceID)
            if interfaceID == 1422 then
                return proxy(activeInterface)
            end
        end,
    },
}
local canvasState = CanvasFixture.Install(ui)
local mouse, available = nil, true
Mouse = {
    IsAvailable = function() return available end,
    GetPosition = function() return mouse end,
}
local playerAvailable = true
Player = { IsAvailable = function() return playerAvailable end }
var = { VarClient = {
    WORLDMAP_PLAYER_COORD = { value = CoordGrid.new(0, 50, 53, 0, 8) },
    WORLDMAP_ZOOM = { value = 75 },
    WORLDMAP_FOCUS = { value = { level = 0, x = 3200, z = 3400 } },
} }

local function component(fields)
    local result = fields
    CanvasFixture.Parent(result)
    result.hooks = {}
    result.removals = 0
    function result:Subscribe(hook, name, callback)
        self.hooks[hook] = { name = name, callback = callback }
    end
    function result:Unsubscribe(hook, name)
        if not next(self.hooks) then error("Component doesn't have any active hooks") end
        assert(self.hooks[hook] and self.hooks[hook].name == name)
        self.hooks[hook] = nil
        self.removals = self.removals + 1
    end
    return result
end

local function makeMap(pinX, pinY)
    local viewport = component({
        interfaceID = 1422, staticID = 4, categoryID = -1, dynamicID = -1,
        type = ui.ComponentType.LAYER,
        xyGlobal = { x = 225, y = 32 },
        width = 3215,
        height = 1408,
        visibleGlobal = true,
        isMouseOver = false,
        enabled = true,
        clickthrough = true,
    })
    local sprite = component({
        type = ui.ComponentType.SPRITE,
        spriteID = 22446,
        categoryID = 0, dynamicID = 0,
        xyGlobal = { x = pinX, y = pinY },
        width = 51,
        height = 51,
        visibleGlobal = true,
    })
    local tooltip = component({
        type = ui.ComponentType.LAYER,
        xyGlobal = { x = 400, y = 190 },
        visibleGlobal = true,
        children = {
            component({ type = ui.ComponentType.SPRITE, spriteID = 17, visibleGlobal = true }),
            sprite,
        },
    })
    function tooltip:IterateDynamicComponents(callback)
        for _, child in ipairs(self.children) do
            local stop
            if iteratorReportsVisibility then stop = callback(child, child.visibleGlobal)
            else stop = callback(child) end
            if stop then break end
        end
    end
    local label = component({ type = ui.ComponentType.LABEL, content = "RuneScape Surface", visibleGlobal = true })
    local children = { [4] = viewport, [5] = tooltip, [6] = label }
    local interface = {
        GetComponent = function(_, staticID) return children[staticID] end,
        canvas = component({
            interfaceID = 1421, staticID = 0, categoryID = -1, dynamicID = -1,
            type = ui.ComponentType.LAYER, xyGlobal = { x = 0, y = 32 },
            width = 3440, height = 1408, visibleGlobal = true,
            enabled = false, clickthrough = true,
        }),
        children = children,
    }
    return interface, viewport, sprite, tooltip, label
end

local function nativeMenu(count)
    local menu = { entries = {}, swaps = 0 }
    for index = 1, count do menu.entries[index] = { label = "native " .. index } end
    menu.entryCount = count
    function menu:Add(label, callback, ...)
        self.entries[#self.entries + 1] = { label = label, callback = callback, args = { ... } }
        self.entryCount = self.entryCount + 1
    end
    function menu:Swap(first, second)
        self.entries[first], self.entries[second] = self.entries[second], self.entries[first]
        self.swaps = self.swaps + 1
    end
    return menu
end

local function request(count)
    local menu = nativeMenu(count or 1)
    Event.MiniMenuReady.Fire({ miniMenu = menu })
    return menu
end

local function selectEntry(entry)
    entry.callback(table.unpack(entry.args))
end

local WorldMap = require("src/world_map")
local selected = {}
local plugin = WorldMap.new(function(coordinate) selected[#selected + 1] = coordinate end)
local cold = request(1)
assert(cold.entryCount == 1 and cold.swaps == 0, "an unopened native map has no destination action")

local interface, viewport, sprite, tooltip, label = makeMap(1697, 711)
activeInterface = interface
Event.Logic.Fire()
assert(request(1).entryCount == 1, "an open map requires a calibrated native hover before offering an action")

local function hoverAt(x, y, scaleX, scaleY, hook)
    mouse = { x = x * (scaleX or 1), y = y * (scaleY or 1) }
    viewport.isMouseOver = true
    local callback = assert(viewport.hooks[hook or repeatHook]).callback
    assert(callback(deadComponent, x - viewport.xyGlobal.x, y - viewport.xyGlobal.y) == true,
        "native mouse hooks must preserve other listeners")
end

local function expectTarget(x, y, expectedX, expectedZ, scaleX, scaleY, hook)
    local priorSelections = #selected
    hoverAt(x, y, scaleX, scaleY, hook)
    local menu = request(1)
    assert(menu.entryCount == 2 and menu.swaps == 1)
    local entry = menu.entries[1]
    assert(entry.label == ("Set Shortest Path destination (%d, %d)"):format(expectedX, expectedZ))
    assert(menu.entries[2].label == "native 1", "native action must remain the default left-click")
    assert(#selected == priorSelections, "building a menu must not set the route")
    return entry
end
local function queuedInput(sourceViewport, sourceCanvas)
    local beforePan, beforeZoom, beforeHover = plugin.panEvents, plugin.zoomEvents, plugin.hoverEvents
    for _, hook in ipairs({ hoverHook, repeatHook, leaveHook, clickHook, holdHook, releaseHook }) do
        local event = assert(sourceViewport.hooks[hook]).callback
        assert(event(deadComponent, 1267, 500) == true)
    end
    for _, hook in ipairs({ clickHook, holdHook, releaseHook, wheelHook }) do
        local event = assert(sourceCanvas.hooks[hook]).callback
        assert(event(deadComponent, 1492, 500) == true)
    end
    assert(plugin.panEvents == beforePan and plugin.zoomEvents == beforeZoom
        and plugin.hoverEvents == beforeHover,
        "queued input from an unavailable native map must not affect route selection")
end


local first = expectTarget(1722, 736, 3200, 3400, 1, 1, hoverHook)
assert(first.args[2].level == 0)
assert(viewport.enabled and viewport.clickthrough, "observer hooks may not alter native interaction")
local ordered = request(3)
assert(ordered.entries[1].label == "native 1" and ordered.entries[2].label == "native 2"
    and ordered.entries[3].label:find("Set Shortest Path destination", 1, true) == 1
    and ordered.entries[4].label == "native 3" and ordered.swaps == 1,
    "append and a single swap preserve the original default and relative native order")
local empty = request(0)
assert(empty.entryCount == 0 and empty.swaps == 0, "an empty native menu may not acquire an action")

expectTarget(1753, 736, 3210, 3400)
expectTarget(1692, 736, 3190, 3400)
expectTarget(1722, 706, 3200, 3410)
expectTarget(1722, 767, 3200, 3390)
expectTarget(1753, 706, 3210, 3410)
expectTarget(1692, 767, 3190, 3390)
assert(tooltip.xyGlobal.x == 400, "tooltip parent has a distinct origin from the pin sprite")

sprite.xyGlobal.x, sprite.xyGlobal.y = 1442, 507
expectTarget(1498, 532, 3210, 3400)
expectTarget(1467, 502, 3200, 3410)
sprite.xyGlobal.x = 1436
var.VarClient.WORLDMAP_ZOOM.value = 100
expectTarget(1502, 532, 3210, 3400)
expectTarget(1422, 532, 3190, 3400)
expectTarget(1461, 492, 3200, 3410)
expectTarget(1461, 573, 3200, 3390)
var.VarClient.WORLDMAP_ZOOM.value = 50
expectTarget(1482, 532, 3210, 3400)
var.VarClient.WORLDMAP_ZOOM.value = 37
expectTarget(1537, 532, 3250, 3400)
var.VarClient.WORLDMAP_ZOOM.value = 75
sprite.xyGlobal.x = 1442
expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
Event.Logic.Fire()
local wrapped = expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
Event.Logic.Fire()
assert(request(1).entryCount == 2, "fresh native wrappers must not erase a valid mouse calibration")
selectEntry(wrapped)
assert(selected[#selected].x == 3210 and selected[#selected].z == 3400,
    "native menu callbacks must accept fresh wrappers for the same Surface map")
table.remove(selected)
iteratorReportsVisibility = false
expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
iteratorReportsVisibility = true
assert(plugin:GetDiagnostic():find("reason=ready", 1, true))
expectTarget(1498, 532, 3210, 3400, 2, 1.25)

local allocationsBefore = allocations
local reusable = expectTarget(1498, 532, 3210, 3400).args[2]
for _ = 1, 8 do
    local repeated = expectTarget(1498, 532, 3210, 3400)
    assert(repeated.args[2] == reusable, "the frozen tile must reuse its immutable coordinate")
end
assert(allocations == allocationsBefore, "the unchanged tile must not allocate another CoordGrid")

local frozen = expectTarget(1498, 532, 3210, 3400)
mouse = { x = 1800, y = 800 }
sprite.xyGlobal.x = 1350
selectEntry(frozen)
assert(#selected == 1 and selected[1] == frozen.args[2] and selected[1].x == 3210,
    "selecting later uses the menu's frozen tile, not current mouse or pin")
label.content = "RuneScape Underground"
selectEntry(frozen)
assert(#selected == 1, "selection must recheck the current Surface layout")
Event.Logic.Fire()
assert(not viewport.hooks[hoverHook], "unsupported layouts must detach native hooks")
assert(request(1).entryCount == 1)
label.content = "RuneScape Surface"
Event.Logic.Fire()
sprite.xyGlobal.x = 1436
assert(request(1).entryCount == 1, "reopen needs a fresh calibrated hover")
local currentEntry = expectTarget(1492, 532, 3210, 3400)

playerAvailable = false
assert(request(1).entryCount == 1)
selectEntry(currentEntry)
assert(#selected == 1, "a missing player must not receive a late menu selection")
playerAvailable = true
local playerVariable = var.VarClient.WORLDMAP_PLAYER_COORD
local liveEntry = expectTarget(1492, 532, 3210, 3400)
playerVariable.value = nil
selectEntry(liveEntry)
assert(#selected == 1, "selection must recheck the player's current world coordinate")
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)
available = false
assert(viewport.hooks[repeatHook].callback(viewport, 100, 100))
assert(request(1).entryCount == 1, "a platform without mouse coordinates cannot offer the action")
available = true
mouse = nil
assert(viewport.hooks[repeatHook].callback(viewport, 100, 100))
assert(request(1).entryCount == 1, "a missing mouse sample cannot calibrate")
hoverAt(1492, 532)
viewport.isMouseOver = false
assert(request(1).entryCount == 1, "a different UI covering the map cannot borrow the last hover position")
viewport.isMouseOver = true
assert(request(1).entryCount == 2)
assert(viewport.hooks[leaveHook].callback(viewport) == true)
viewport.isMouseOver = true
mouse = { x = 1492, y = 532 }
assert(request(1).entryCount == 1, "overlaid UI inside the map rectangle is ineligible after native mouse leave")
viewport.isMouseOver = false
assert(request(1).entryCount == 1, "leaving the map invalidates the pointer")

local function withheld()
    hoverAt(1492, 532)
    assert(request(1).entryCount == 1)
end

sprite.visibleGlobal = false
withheld()
sprite.visibleGlobal = true
tooltip.visibleGlobal = false
withheld()
tooltip.visibleGlobal = true
tooltip.children = {}
withheld()
tooltip.children = { component({ type = ui.ComponentType.LABEL, spriteID = 22446, visibleGlobal = true }) }
withheld()
tooltip.children = { sprite }
sprite.spriteID = 22445
withheld()
sprite.spriteID = 22446
sprite.width = 0
withheld()
sprite.width = 51
interface.children[5] = nil
withheld()
interface.children[5] = tooltip
tooltip.type = ui.ComponentType.SPRITE
withheld()
tooltip.type = ui.ComponentType.LAYER
local oldPinX, oldPinY = sprite.xyGlobal.x, sprite.xyGlobal.y
local function gesture(hook, x, y, target)
    target = target or interface.canvas
    mouse = { x = x * (plugin.scaleX or 1), y = y * (plugin.scaleY or 1) }
    assert(target.hooks[hook].callback(deadComponent, x - target.xyGlobal.x, y - target.xyGlobal.y) == true,
        "map gesture observers must preserve native input handling")
end

-- Replay the supplied visible-pin capture independently: the arrow capture
-- used another player position/zoom and is not a continuous calibration pair.
local capturedPlayer, capturedFocus = playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value
playerVariable.value = { level = 0, x = 2974, z = 3205 }
var.VarClient.WORLDMAP_FOCUS.value = playerVariable.value
var.VarClient.WORLDMAP_ZOOM.value = 200
sprite.xyGlobal.x, sprite.xyGlobal.y = 1528, 671
expectTarget(2175, 662, 3052, 3209)
playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value = capturedPlayer, capturedFocus
var.VarClient.WORLDMAP_ZOOM.value = 75
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY

expectTarget(1492, 532, 3210, 3400)
gesture(clickHook, 1492, 532)
-- Deliberately move the native pin differently from the input estimate.
-- The trace must retain that disagreement rather than logging the corrected
-- origin and making every prediction appear accurate.
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX + 12, oldPinY - 6
gesture(holdHook, 1507, 529)
expectTarget(1507, 529, 3211, 3399)
local holdMeasurement
for line in plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=hold", 1, true) then holdMeasurement = line end
end
assert(holdMeasurement and holdMeasurement:find("inputUI=(1507.000,529.000)", 1, true)
    and holdMeasurement:find("mouseUI=(1507.000,529.000)", 1, true)
    and holdMeasurement:find("pinUI=(1473.500,526.500)", 1, true)
    and holdMeasurement:find("errorUI=(3.000,3.000)", 1, true),
    "gesture measurements must expose native-versus-predicted movement in the same UI units")
gesture(releaseHook, 1510, 530)
Event.Logic.Fire()
local anchorMeasurement
for line in plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=anchor", 1, true) then anchorMeasurement = line end
end
assert(anchorMeasurement and anchorMeasurement:find("errorUI=(6.000,6.000)", 1, true),
    "recalibration must preserve the residual from before the native anchor overwrote the estimate")
local fullDiagnostic = plugin:GetDiagnostic()
local statusOnly = plugin:GetDiagnostic(true, false)
local traceOnly = plugin:GetDiagnostic(false, true)
local countersOnly = plugin:GetDiagnostic(false, false)
assert(fullDiagnostic:find("reason=", 1, true)
    and fullDiagnostic:find("phase=hold", 1, true)
    and fullDiagnostic:find("phase=anchor", 1, true),
    "default diagnostics must preserve status and the recorded gesture trace")
assert(statusOnly:find("projection=", 1, true) and statusOnly:find("reason=", 1, true)
    and not statusOnly:find("trace phase=", 1, true)
    and not statusOnly:find("\n", 1, true),
    "status-only diagnostics must not format recorded trace samples")
assert(traceOnly:find("phase=hold", 1, true)
    and traceOnly:find("phase=anchor", 1, true)
    and not traceOnly:find("menuEvents=", 1, true)
    and not traceOnly:find("projection=", 1, true)
    and not traceOnly:find("reason=", 1, true),
    "trace-only diagnostics must contain recorded measurements without status")
assert(countersOnly == "",
    "disabling status and trace must yield no selector diagnostic output")
local originalGetInterface, originalTrace, originalTraceCount = ui.Interfaces.GetInterface,
    plugin.trace, plugin.traceCount
ui.Interfaces.GetInterface = function() error("disabled status must not query the native map") end
plugin.trace = setmetatable({}, {
    __index = function() error("disabled trace must not read recorded samples") end,
})
plugin.traceCount = 1
assert(plugin:GetDiagnostic(false, false) == "",
    "all disabled diagnostics must skip both native status and trace access")
ui.Interfaces.GetInterface = originalGetInterface
assert(plugin:GetDiagnostic(true, false) == statusOnly,
    "status-only diagnostics must skip even malformed recorded samples")
plugin.trace, plugin.traceCount = originalTrace, originalTraceCount
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY
expectTarget(1492, 532, 3210, 3400)
assert(interface.canvas.hooks[wheelHook].callback(interface.canvas, -1) == true)
var.VarClient.WORLDMAP_ZOOM.value = 100
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX - 6, oldPinY - 7
Event.Logic.Fire()
-- Zoom geometry can keep changing after the zoom variable has reached its
-- target. Preserve the starting state and the latest native frames, even
-- after the history wraps and the initial settling interval has elapsed.
for _ = 1, 20 do
    sprite.xyGlobal.x, sprite.xyGlobal.y = sprite.xyGlobal.x - 1, sprite.xyGlobal.y + 0.5
    Event.Logic.Fire()
end
local zoomMeasurement, latestFrame
for line in plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=wheel", 1, true) then zoomMeasurement = line end
    if line:find("phase=frame", 1, true) then latestFrame = line end
end
assert(zoomMeasurement and zoomMeasurement:find("zoom=75.000", 1, true)
    and zoomMeasurement:find("pinUI=(1461.500,532.500)", 1, true)
    and latestFrame and latestFrame:find("zoom=100.000", 1, true)
    and latestFrame:find("pinUI=(1435.500,535.500)", 1, true),
    "zoom measurements must retain both the initial scale and the latest native geometry in chronological order")
var.VarClient.WORLDMAP_ZOOM.value = 75
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY

do
    local originalPlayer, originalFocus = playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value
    playerVariable.value = { level = 0, x = 3297, z = 3344 }
    var.VarClient.WORLDMAP_FOCUS.value = playerVariable.value
    var.VarClient.WORLDMAP_ZOOM.value = 200
    sprite.xyGlobal.x, sprite.xyGlobal.y = 1696, 711
    expectTarget(1945, 1012, 3325, 3310)
    -- Capture 1: a (+66,-155) UI drag moves the native pin (+72,-152).
    -- Many small input events must give the same raster origin as one event.
    gesture(clickHook, 1945, 1012)
    for step = 1, 65 do
        gesture(holdHook, 1945 + step, 1012 + math.floor(-155 * step / 66))
    end
    sprite.xyGlobal.x, sprite.xyGlobal.y = 1768, 559
    gesture(holdHook, 2011, 857)
    gesture(holdHook, 2011, 857, viewport)
    local measurement
    for line in plugin:GetDiagnostic():gmatch("[^\n]+") do
        if line:find("phase=hold", 1, true) then measurement = line end
    end
    assert(measurement and measurement:find("errorUI=(0.000,0.000)", 1, true),
        "the captured tile-snapped native pan must not retain the old (-6,-3) UI residual")
    gesture(releaseHook, 2011, 857)
    expectTarget(2011, 857, 3324, 3310)

    -- Capture 2: panning the view south moves the player image north.
    -- Native canvas clicks remain valid even if an icon covers the hover layer.
    viewport.isMouseOver = false
    gesture(clickHook, 1926, 1063)
    sprite.spriteID = 22447
    sprite.xyGlobal.x, sprite.xyGlobal.y = 1728, 32
    gesture(holdHook, 1886, 465)
    gesture(releaseHook, 1886, 465)
    expectTarget(1886, 467, 3314, 3285)

    -- Capture 3: a returning native pin overrides the estimate even when no
    -- corresponding drag callbacks were observed.
    sprite.spriteID = 22446
    sprite.xyGlobal.x, sprite.xyGlobal.y = 1752, 63
    Event.Logic.Fire()
    expectTarget(2070, 480, 3334, 3295)

    -- Capture 4: zoom is already 100% while the center keeps moving one tile
    -- per frame. Follow real geometry rather than preserving a guessed pivot.
    hoverAt(1780, 173)
    assert(interface.canvas.hooks[wheelHook].callback(interface.canvas, -1) == true)
    var.VarClient.WORLDMAP_ZOOM.value = 100
    for step = 0, 8 do
        sprite.xyGlobal.x, sprite.xyGlobal.y = 1744, 223 - step * 4
        Event.Logic.Fire()
        expectTarget(1780, 173, 3300, 3363 - step)
    end
    playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value = originalPlayer, originalFocus
    var.VarClient.WORLDMAP_ZOOM.value = 75
    sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY
end

expectTarget(1492, 532, 3210, 3400, 1.5, 2.25)
gesture(clickHook, 1492, 532)
-- The native marker is replaced, not moved to an offscreen coordinate.
sprite.spriteID = 22448
sprite.xyGlobal.x, sprite.xyGlobal.y = 3391, 1390
gesture(holdHook, 1792, 682)
-- A duplicate event from the overlay must not apply the same pan twice.
gesture(holdHook, 1792, 682, viewport)
expectTarget(1492, 532, 3110, 3450, 1.5, 2.25)
gesture(releaseHook, 1852, 742)
local offscreen = expectTarget(1492, 532, 3090, 3470)
Event.Logic.Fire()
assert(request(1).entryCount == 2, "releasing a drag must preserve the tracked map origin")
for _, position in ipairs({ { -25, 500 }, { 3440, 500 }, { 1500, -25 }, { 1500, 1440 } }) do
    sprite.xyGlobal.x, sprite.xyGlobal.y = position[1], position[2]
    expectTarget(1492, 532, 3090, 3470)
end

hoverAt(1492, 532, 1.5, 2.25)
assert(interface.canvas.hooks[wheelHook].callback(interface.canvas, -1) == true)
var.VarClient.WORLDMAP_ZOOM.value = 100
withheld()
-- A real anchor is required after offscreen zoom; the old pointer-pivot
-- estimate was contradicted by the native zoom capture.
sprite.spriteID = 22446
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY
expectTarget(1492, 532, 3208, 3400)
gesture(clickHook, 1532, 492, viewport)
sprite.spriteID = 22448
gesture(holdHook, 1412, 552, viewport)
gesture(releaseHook, 1412, 552, viewport)
expectTarget(1532, 492, 3248, 3425)
assert(plugin:GetDiagnostic():find("projection=tracked", 1, true))
var.VarClient.WORLDMAP_ZOOM.value = 50
withheld()
selectEntry(offscreen)
assert(selected[#selected] == offscreen.args[2]
    and selected[#selected].x == 3090 and selected[#selected].z == 3470,
    "an offscreen-pin menu selection must keep its frozen tile after further panning and zooming")
table.remove(selected)
assert(not interface.canvas.enabled and interface.canvas.clickthrough,
    "observing the map canvas must not change its enabled or clickthrough state")

-- A real pin reappearance corrects accumulated input tracking.
sprite.spriteID = 22446
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY
var.VarClient.WORLDMAP_ZOOM.value = 75
expectTarget(1492, 532, 3210, 3400)
assert(plugin:GetDiagnostic():find("projection=pin", 1, true))
gesture(clickHook, 1492, 532)
sprite.spriteID = 22448
gesture(holdHook, 1792, 682)
gesture(releaseHook, 1792, 682)
local originalFocus = var.VarClient.WORLDMAP_FOCUS.value
var.VarClient.WORLDMAP_FOCUS.value = { level = 0, x = 3205, z = 3400 }
withheld()
assert(plugin:GetDiagnostic():find("recenter player", 1, true))
var.VarClient.WORLDMAP_FOCUS.value = originalFocus
sprite.spriteID = 22446
expectTarget(1492, 532, 3210, 3400)

gesture(clickHook, 1492, 532)
sprite.spriteID = 22448
gesture(holdHook, 1792, 682)
Event.WindowFocusChanged.Fire({ hasFocus = false })
Event.WindowFocusChanged.Fire({ hasFocus = true })
withheld()
sprite.spriteID = 22446
expectTarget(1492, 532, 3210, 3400)

gesture(clickHook, 1492, 532)
sprite.spriteID = 22448
gesture(holdHook, 1792, 682)
gesture(releaseHook, 1792, 682)
Event.WindowSizeChanged.Fire({ newWidth = 3440, newHeight = 1440 })
withheld()
sprite.spriteID = 22446
expectTarget(1492, 532, 3210, 3400)

-- Closing/reopening while the marker is an arrow cannot reuse stale origin.
gesture(clickHook, 1492, 532)
sprite.spriteID = 22448
gesture(holdHook, 1792, 682)
viewport.visibleGlobal = false
Event.Logic.Fire()
viewport.visibleGlobal = true
Event.Logic.Fire()
withheld()
sprite.spriteID = 22446
expectTarget(1492, 532, 3210, 3400)

for _, bad in ipairs({
    { x = 12800, z = 3400, level = 0 },
    { x = 3200, z = -1, level = 0 },
    { x = 0, z = 0, level = 0 },
    { x = 3200, z = 3400, level = 4 },
    { x = 3200.5, z = 3400, level = 0 },
}) do
    playerVariable.value = bad
    withheld()
end
playerVariable.value = 123
withheld()
playerVariable.value = nil
withheld()
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)
local zoomVariable = var.VarClient.WORLDMAP_ZOOM
for _, bad in ipairs({ 0, -25, math.huge, 0 / 0, "75" }) do
    zoomVariable.value = bad
    withheld()
end
zoomVariable.value = 75
playerVariable.value = CoordGrid.new(0, 199, 199, 62, 62)
hoverAt(1492, 532)
assert(request(1).entryCount == 1, "out-of-bounds east targets must be withheld")
playerVariable.value = CoordGrid.new(0, 0, 0, 1, 1)
hoverAt(1400, 532)
assert(request(1).entryCount == 1, "out-of-bounds west targets must be withheld")
hoverAt(1458, 535)
local originMenu = request(1)
assert(originMenu.entries[1].label == "Set Shortest Path destination (0, 0)",
    "world origin is a valid target when projected from a valid nearby player anchor")
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)

hoverAt(200, 532)
assert(request(1).entryCount == 1, "outside the horizontal viewport/legend is not map imagery")
hoverAt(300, 20)
assert(request(1).entryCount == 1, "top bars are outside the map viewport")
hoverAt(3441, 532)
assert(request(1).entryCount == 1, "the far side of the viewport is excluded")
hoverAt(1492, 1441)
assert(request(1).entryCount == 1, "the viewport's bottom edge is excluded")
hoverAt(1492, 532)
assert(request(1).entryCount == 2)

label.visibleGlobal = false
assert(request(1).entryCount == 1, "a hidden name label cannot certify Surface")
label.visibleGlobal = true
label.content = ""
assert(request(1).entryCount == 1, "a blank map name cannot certify Surface")
label.content = "RuneScape Surface"
label.type = ui.ComponentType.SPRITE
assert(request(1).entryCount == 1, "only the observed label layout is supported")
label.type = ui.ComponentType.LABEL
Event.Logic.Fire()
local beforeHiddenRemovals, beforeHiddenCanvasRemovals = viewport.removals, interface.canvas.removals
viewport.width = 0
queuedInput(viewport, interface.canvas)
Event.Logic.Fire()
assert(request(1).entryCount == 1, "a zero-size viewport cannot offer an action")
viewport.width = 3215
viewport.visibleGlobal = false
queuedInput(viewport, interface.canvas)
Event.Logic.Fire()
assert(request(1).entryCount == 1, "a hidden viewport cannot offer a route action")
assert(viewport.removals == beforeHiddenRemovals
    and interface.canvas.removals == beforeHiddenCanvasRemovals,
    "closing a hidden native tree must not mutate its hooks")
viewport.visibleGlobal = true
Event.Logic.Fire()
assert(request(1).entryCount == 1, "reopened viewport needs a new hover calibration")
expectTarget(1492, 532, 3210, 3400)

Event.WindowSizeChanged.Fire({ newWidth = 2400, newHeight = 1200 })
assert(request(1).entryCount == 1, "resize invalidates the old pixel-to-UI scale")
assert(plugin:GetDiagnostic():find("no native hover calibration", 1, true))
expectTarget(1492, 532, 3210, 3400, 1.25, 1.5)

local previousViewport = viewport
local previousCanvas = activeInterface.canvas
local previousRemovals = previousViewport.removals
local pendingAtClose = expectTarget(1492, 532, 3210, 3400)
activeInterface = nil
queuedInput(previousViewport, previousCanvas)
Event.Logic.Fire()
assert(request(1).entryCount == 1, "an unloaded map cannot keep its destination menu")
selectEntry(pendingAtClose)
assert(#selected == 1, "a menu from an unloaded map may not select a destination")
activeInterface, viewport, sprite, tooltip, label = makeMap(1697, 711)
Event.Logic.Fire()
assert(previousViewport.removals == previousRemovals, "unloaded native components must not be accessed on detach")
assert(request(1).entryCount == 1, "replacement map has no calibrated pointer yet")
expectTarget(1722, 736, 3200, 3400)
assert(viewport.hooks[hoverHook] and previousViewport.hooks[hoverHook])
local beforeReplacement = expectTarget(1722, 736, 3200, 3400)
local replacedViewport = viewport
local replacedCanvas = activeInterface.canvas
local replacedRemovals = viewport.removals
local replacedCanvasRemovals = replacedCanvas.removals
activeInterface, viewport, sprite, tooltip, label = makeMap(1436, 507)
Event.Logic.Fire()
queuedInput(replacedViewport, replacedCanvas)
assert(replacedViewport.removals == replacedRemovals, "replacement must not unsubscribe an unloaded native tree")
assert(replacedCanvas.removals == replacedCanvasRemovals,
    "rebuilding the native map must not mutate the old canvas hooks")
assert(request(1).entryCount == 1, "a rebuilt map must be hovered before adding an action")
selectEntry(beforeReplacement)
assert(#selected == 2 and selected[2].x == 3200 and selected[2].z == 3400,
    "a frozen Surface tile remains meaningful across native wrapper and tree rebuilds")
expectTarget(1492, 532, 3210, 3400)
viewport.type = ui.ComponentType.SPRITE
queuedInput(viewport, activeInterface.canvas)
Event.Logic.Fire()
assert(request(1).entryCount == 1, "a rebuilt map's non-layer viewport cannot accept input")
viewport.type = ui.ComponentType.LAYER
Event.Logic.Fire()
expectTarget(1492, 532, 3210, 3400)
local liveCanvas = activeInterface.canvas
local staleCanvasClick = assert(liveCanvas.hooks[clickHook]).callback
liveCanvas.type = ui.ComponentType.SPRITE
assert(staleCanvasClick(deadComponent, 1492, 500) == true)
assert(plugin.panX == nil, "a replaced game-canvas type cannot start a map gesture")
liveCanvas.type = ui.ComponentType.LAYER
Event.Logic.Fire()
expectTarget(1492, 532, 3210, 3400)


for cycle = 1, 2 do
    local before = #selected
    local pending = expectTarget(1492, 532, 3210, 3400)
    -- Closing the native map can clear hooks without unloading its interface.
    viewport.hooks = {}
    viewport.visibleGlobal = false
    Event.Logic.Fire()
    assert(request(1).entryCount == 1, "a closed map must not retain its destination action")
    selectEntry(pending)
    assert(#selected == before, "closing a reset map must invalidate pending actions")
    viewport.visibleGlobal = true
    Event.Logic.Fire()
    assert(request(1).entryCount == 1, "reopening after a hook reset requires fresh calibration")
    selectEntry(expectTarget(1492, 532, 3210, 3400))
    assert(#selected == before + 1 and selected[#selected].x == 3210 and selected[#selected].z == 3400,
        "destination selection must work after every close/reopen cycle")
end

do
    local destination = { x = 3210, z = 3400, level = 0 }
    local route = {}
    for x = 3200, 3210 do route[#route + 1] = { x = x, z = 3400, level = 0 } end
    plugin:SetPath(destination, route, nil, 1)
    local overlayCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
    local marker = overlayCanvas.items[#overlayCanvas.items]
    assert(marker.kind == "sprite" and marker.spriteID == 21039
        and math.abs(viewport.xyGlobal.x + marker.x + marker.width / 2 - plugin.pinX - 30) <= 0.5,
        "the requested destination sprite must share the native map's targeting projection")
    assert(overlayCanvas.items[1].kind == "triangle",
        "the active walking route must appear beneath the destination sprite")
    local clears = overlayCanvas.clears
    Event.Logic.Fire()
    assert(overlayCanvas.clears == clears,
        "stable map frames must retain their canvas draw commands")
    playerAvailable = false
    Event.Logic.Fire()
    assert(overlayCanvas.hidden, "logout must not leave the map overlay visible")
    playerAvailable = true
    Event.Logic.Fire()
    assert(not overlayCanvas.hidden, "a verified logged-in map must regain the active overlay")
    viewport.visibleGlobal = false
    Event.Logic.Fire()
    assert(overlayCanvas.destroyed, "closing the map must remove its owned canvas")
    viewport.visibleGlobal = true
    Event.Logic.Fire()
    local reopenedCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
    assert(reopenedCanvas ~= overlayCanvas and not reopenedCanvas.hidden,
        "reopening the map must reconstruct the active route and destination sprite")
    local reusedCategory, reusedDynamic = plugin.overlay.categoryID, plugin.overlay.dynamicID
    local reusedKey = reusedCategory .. ":" .. reusedDynamic
    local foreign = component({ type = ui.ComponentType.SPRITE })
    viewport.widgets[reusedKey] = foreign
    Event.Logic.Fire()
    local reconstructedCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
    assert(viewport.widgets[reusedKey] == foreign and reconstructedCanvas ~= reopenedCanvas
        and reconstructedCanvas.items[#reconstructedCanvas.items].spriteID == 21039,
        "a reused native child ID must not replace the live route or destroy a foreign sprite")
    expectTarget(1492, 532, 3210, 3400)
    local categoryID, dynamicID = plugin.overlay.categoryID, plugin.overlay.dynamicID
    plugin:SetPath(nil)
    assert(reconstructedCanvas.destroyed and not viewport:GetChild(categoryID, dynamicID),
        "clearing the route must remove the map drawables immediately")
    plugin:SetPath(destination, route, nil, 1)
end

do
    local previousPlayer = var.VarClient.WORLDMAP_PLAYER_COORD.value
    local previousZoom = var.VarClient.WORLDMAP_ZOOM.value
    local destination, route = plugin.overlay.destination, plugin.overlay.route
    var.VarClient.WORLDMAP_ZOOM.value = 75
    for _, case in ipairs({
        { 4000, 3311, 4164, 3311, 3460, 1519, 4000, 3311 },
        { 3460, 1519, 4091, 3322, 3387, 1530, 4164, 3311 },
        { 4164, 3311, 4091, 3322, 3387, 1530, 4164, 3311 },
    }) do
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = case[1], z = case[2], level = 0 }
        Event.Logic.Fire()
        local x = plugin.pinX + (case[3] - case[7]) * 3
        local y = plugin.pinY - (case[4] - case[8]) * 3
        hoverAt(x, y)
        local entry = request(1).entries[1]
        assert(entry.label == ("Set Shortest Path destination (%d, %d)"):format(case[3], case[4])
            and entry.args[2].x == case[5] and entry.args[2].z == case[6],
            "map picks must use source coordinates whether the player is on the mainland or in Havenhythe")
        selectEntry(entry)
        assert(selected[#selected].x == case[5] and selected[#selected].z == case[6],
            "the destination callback must receive source coordinates")
        plugin:SetPath(entry.args[2])
        local canvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
        local marker = canvas.items[#canvas.items]
        assert(marker.kind == "sprite"
            and math.abs(viewport.xyGlobal.x + marker.x + marker.width / 2 - x) <= 0.5
            and math.abs(viewport.xyGlobal.y + marker.y + marker.height / 2 - y) <= 0.5,
            "a picked Havenhythe tile must be marked at the exact clicked location")
    end
    var.VarClient.WORLDMAP_PLAYER_COORD.value = previousPlayer
    var.VarClient.WORLDMAP_ZOOM.value = previousZoom
    plugin:SetPath(destination, route)
    Event.Logic.Fire()
end

local oldViewport, oldRouteCanvas = viewport,
    assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
local oldViewportRemovals = viewport.removals
activeInterface, viewport, sprite, tooltip, label = makeMap(1436, 507)
Event.Logic.Fire()
local liveRouteCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
assert(liveRouteCanvas ~= oldRouteCanvas and oldViewport.removals == oldViewportRemovals
    and liveRouteCanvas.items[#liveRouteCanvas.items].spriteID == 21039,
    "replacing a map with a visible route must draw the selected destination on the new native tree")
local replacementEntry = expectTarget(1492, 532, 3210, 3400)
selectEntry(replacementEntry)
assert(selected[#selected] == replacementEntry.args[2],
    "the rebuilt map must still allow selecting a destination")

local staleHover = assert(viewport.hooks[repeatHook]).callback
local staleClick = assert(activeInterface.canvas.hooks[clickHook]).callback
local staleWheel = assert(activeInterface.canvas.hooks[wheelHook]).callback
viewport.hooks = {} -- The client can also clear hooks immediately before shutdown.
local beforeDestroy = viewport.removals
local canvasBeforeDestroy = activeInterface.canvas.removals
local staleLogic = next(Event.Logic.listeners) and select(2, next(Event.Logic.listeners))
local staleMenu = next(Event.MiniMenuReady.listeners) and select(2, next(Event.MiniMenuReady.listeners))
plugin:Destroy()
assert(canvasState.created[#canvasState.created].destroyed,
    "shutdown must remove its native sprite and route canvas")
assert(viewport.removals == beforeDestroy + 7, "destroy removes its hover and gesture hooks")
assert(activeInterface.canvas.removals == canvasBeforeDestroy + 4 and not next(activeInterface.canvas.hooks),
    "destroy removes its native map-canvas gesture hooks")
assert(not next(viewport.hooks))
assert(not next(Event.Logic.listeners) and not next(Event.MiniMenuReady.listeners)
    and not next(Event.WindowSizeChanged.listeners) and not next(Event.WindowFocusChanged.listeners),
    "destroy removes only its event subscriptions")
local selectedBeforeShutdownInput = #selected
assert(staleHover(deadComponent, 1267, 500) == true
    and staleClick(deadComponent, 1492, 500) == true
    and staleWheel(deadComponent, -1) == true
    and #selected == selectedBeforeShutdownInput,
    "queued input after shutdown must leave the selected route untouched")
assert(request(1).entryCount == 1)
plugin:Destroy()
staleLogic()
staleMenu({ miniMenu = nativeMenu(1) })
assert(not viewport.hooks[hoverHook] and not viewport.hooks[repeatHook] and not viewport.hooks[leaveHook],
    "callbacks already queued during teardown must not rebind native hooks")

print("native world-map destination tests passed")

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

local function expectTarget(x, y, expectedX, expectedZ, scaleX, scaleY, hook, approximate)
    local priorSelections = #selected
    hoverAt(x, y, scaleX, scaleY, hook)
    local menu = request(1)
    assert(menu.entryCount == 2 and menu.swaps == 1)
    local entry = menu.entries[1]
    local expectedLabel = ("Set Shortest Path destination (%d, %d)%s"):format(
        expectedX, expectedZ, approximate and " [approximate]" or "")
    assert(entry.label == expectedLabel, entry.label .. " ~= " .. expectedLabel)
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
    expectTarget(1886, 467, 3314, 3285, nil, nil, nil, true)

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
expectTarget(1492, 532, 3110, 3450, 1.5, 2.25, nil, true)
gesture(releaseHook, 1852, 742)
local offscreen = expectTarget(1492, 532, 3090, 3470, nil, nil, nil, true)
Event.Logic.Fire()
assert(request(1).entryCount == 2, "releasing a drag must preserve the tracked map origin")
for _, position in ipairs({ { -25, 500 }, { 3440, 500 }, { 1500, -25 }, { 1500, 1440 } }) do
    sprite.xyGlobal.x, sprite.xyGlobal.y = position[1], position[2]
    expectTarget(1492, 532, 3090, 3470, nil, nil, nil, true)
end

hoverAt(1492, 532, 1.5, 2.25)
assert(interface.canvas.hooks[wheelHook].callback(interface.canvas, -1) == true)
var.VarClient.WORLDMAP_ZOOM.value = 100
expectTarget(1492, 532, 3119, 3453, nil, nil, nil, true)
-- The centre-pivot fallback is approximate; returning real geometry overrides it.
sprite.spriteID = 22446
sprite.xyGlobal.x, sprite.xyGlobal.y = oldPinX, oldPinY
expectTarget(1492, 532, 3208, 3400)
gesture(clickHook, 1532, 492, viewport)
sprite.spriteID = 22448
gesture(holdHook, 1412, 552, viewport)
gesture(releaseHook, 1412, 552, viewport)
expectTarget(1532, 492, 3248, 3425, nil, nil, nil, true)
assert(plugin:GetDiagnostic():find("projection=approximate", 1, true))
var.VarClient.WORLDMAP_ZOOM.value = 50
expectTarget(1492, 532, 3153, 3466, nil, nil, nil, true)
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

-- Reopening at the default zoom seeds a new assumed centre, not the stale pan.
gesture(clickHook, 1492, 532)
sprite.spriteID = 22448
gesture(holdHook, 1792, 682)
viewport.visibleGlobal = false
Event.Logic.Fire()
viewport.visibleGlobal = true
Event.Logic.Fire()
expectTarget(1492, 532, 3155, 3297, nil, nil, nil, true)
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

do
    local savedInterface, savedViewport, savedSprite, savedTooltip, savedLabel =
        activeInterface, viewport, sprite, tooltip, label
    local savedVar, savedMouse, savedAvailable, savedPlayerAvailable = var, mouse, available, playerAvailable
    local destination, route, transitions, cursor = plugin.overlay.destination, plugin.overlay.route,
        plugin.overlay.transitions, plugin.overlay.cursor
    local selectionCount = #selected

    local function startCold(x, z, configure)
        activeInterface = nil
        Event.Logic.Fire()
        var = { VarClient = {
            WORLDMAP_PLAYER_COORD = { value = { x = x or 3200, z = z or 3500, level = 0 } },
            WORLDMAP_FOCUS = { value = { x = x or 3200, z = z or 3500, level = 0 } },
            WORLDMAP_ZOOM = { value = 100 },
        } }
        available, playerAvailable = true, true
        interface, viewport, sprite, tooltip, label = makeMap(774.5, 374.5)
        activeInterface = interface
        viewport.width, viewport.height = 800, 600
        if configure then configure() end
        Event.Logic.Fire()
    end
    local function approximate(x, z)
        return expectTarget(800, 400, x, z, nil, nil, nil, true)
    end
    local function mark(entry, x, y)
        selectEntry(entry)
        assert(selected[#selected] == entry.args[2], "dispatch must preserve the captured source object")
        plugin:SetPath(entry.args[2])
        local canvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
        local marker = canvas.items[#canvas.items]
        assert(not canvas.hidden and marker and marker.kind == "sprite" and marker.spriteID == 21039)
        assert(viewport.xyGlobal.x + marker.x + marker.width / 2 == x
            and viewport.xyGlobal.y + marker.y + marker.height / 2 == y,
            "picking and drawing must share the effective projection")
        return canvas
    end
    local function noAction()
        hoverAt(800, 400)
        assert(request(1).entryCount == 1, "an unsupported or uncalibrated map must withhold selection")
        local canvas = plugin.overlay.categoryID
            and viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID)
        assert(not canvas or canvas.hidden, "an unavailable projection must not display an overlay")
    end
    local function traceHas(phase, mode)
        for line in plugin:GetDiagnostic(false, true):gmatch("[^\n]+") do
            if line:find("phase=" .. phase, 1, true) and line:find("mode=" .. mode, 1, true) then
                return true
            end
        end
        return false
    end

    -- Losing/recovering an anchor changes only the label, not a frozen tile.
    startCold()
    local calibrated = expectTarget(800, 400, 3200, 3500)
    local before = allocations
    sprite.spriteID = 22448
    local lost = approximate(3200, 3500)
    assert(lost.args[2] == calibrated.args[2] and allocations == before)
    assert(plugin:GetDiagnostic(true, false):find("reason=ready (approximate)", 1, true))
    sprite.spriteID = 22446
    assert(expectTarget(800, 400, 3200, 3500).args[2] == calibrated.args[2] and allocations == before)
    -- A recognized real pin outside the viewport is also not a geographic anchor.
    sprite.xyGlobal.x = 1074.5
    assert(approximate(3200, 3500).args[2] == calibrated.args[2])

    -- No wheel is required to continue a calibrated view through a zoom.
    startCold()
    expectTarget(800, 400, 3200, 3500)
    sprite.spriteID = 22448
    var.VarClient.WORLDMAP_ZOOM.value = 50
    local frozenEstimate = approximate(3244, 3483)
    assert(frozenEstimate.args[2].x == 3244 and frozenEstimate.args[2].z == 3483
        and frozenEstimate.args[2].level == 0)
    local canvas = mark(frozenEstimate, 801, 400)
    assert(traceHas("zoom-start", "pin") and traceHas("zoom-estimate", "approximate"))
    assert(plugin:GetDiagnostic(true, false):find(
        "origin=(2843.750,3683.000) units=2.000 zoomPivot=viewport-center", 1, true))
    local clears = canvas.clears
    for _ = 1, 24 do
        Event.Logic.Fire()
        assert(approximate(3244, 3483).args[2] == frozenEstimate.args[2])
    end
    assert(canvas.clears == clears and plugin.traceCount <= 16)
    local stableTrace = plugin:GetDiagnostic(false, true)
    for _ = 1, 20 do Event.Logic.Fire(); approximate(3244, 3483) end
    assert(plugin:GetDiagnostic(false, true) == stableTrace,
        "stable frames must stop recording after the diagnostic sampling window")
    gesture(wheelHook, 800, 400, viewport)
    gesture(wheelHook, 800, 400)
    assert(approximate(3244, 3483).args[2] == frozenEstimate.args[2] and canvas.clears == clears)
    assert(traceHas("wheel", "approximate"))

    -- Pin correction continues after the percentage is unchanged.
    sprite.spriteID = 22446
    for i = 0, 8 do
        sprite.xyGlobal.x, sprite.xyGlobal.y = 754.5 + 2 * i, 364.5 + 2 * i
        mark(expectTarget(800, 400, 3210 - i, 3495 + i), 800, 400)
    end
    assert(traceHas("anchor", "approximate"), "pin reacquisition must preserve a pre-correction sample")
    selectEntry(frozenEstimate)
    assert(selected[#selected] == frozenEstimate.args[2]
        and selected[#selected].x == 3244 and selected[#selected].z == 3483)
    local beforeGates = #selected
    playerAvailable = false
    selectEntry(frozenEstimate)
    assert(#selected == beforeGates)
    playerAvailable = true
    var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
    selectEntry(frozenEstimate)
    assert(#selected == beforeGates)
    var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
    label.content = "RuneScape Underground"
    selectEntry(frozenEstimate)
    assert(#selected == beforeGates)
    label.content = "RuneScape Surface"
    activeInterface = nil
    Event.Logic.Fire()
    activeInterface = interface
    Event.Logic.Fire()
    selectEntry(frozenEstimate)
    assert(#selected == beforeGates, "a frozen approximate action must not survive close/reopen")

    -- Intermediate percentages compose and reverse without tile-rounding origins.
    startCold()
    expectTarget(800, 400, 3200, 3500)
    sprite.spriteID = 22448
    for _, zoom in ipairs({ 75, 50, 37 }) do
        var.VarClient.WORLDMAP_ZOOM.value = zoom
        Event.Logic.Fire()
    end
    approximate(3273, 3472)
    for _, zoom in ipairs({ 50, 75, 100 }) do
        var.VarClient.WORLDMAP_ZOOM.value = zoom
        Event.Logic.Fire()
    end
    approximate(3200, 3500)
    expectTarget(801, 399, 3200, 3500, nil, nil, nil, true)
    expectTarget(802, 398, 3201, 3501, nil, nil, nil, true)

    -- Rebasing mid-drag preserves only subsequent movement at the new scale.
    startCold()
    expectTarget(800, 400, 3200, 3500)
    gesture(clickHook, 800, 400)
    gesture(clickHook, 800, 400, viewport)
    sprite.spriteID = 22448
    gesture(holdHook, 830, 380)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    mark(approximate(3236, 3478), 801, 400)
    gesture(holdHook, 840, 390)
    gesture(holdHook, 840, 390, viewport)
    gesture(releaseHook, 840, 390)
    gesture(releaseHook, 840, 390, viewport)
    mark(approximate(3231, 3483), 801, 400)

    -- Wheel delivery preserves the starting sample; duplicate notifications
    -- cannot create extra zoom-estimate samples or apply geometry twice.
    startCold()
    expectTarget(800, 400, 3200, 3500)
    sprite.spriteID = 22448
    gesture(wheelHook, 800, 400)
    gesture(wheelHook, 800, 400, viewport)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    approximate(3244, 3483)
    local estimates = 0
    for _ = 1, 24 do Event.Logic.Fire(); approximate(3244, 3483) end
    for line in plugin:GetDiagnostic(false, true):gmatch("[^\n]+") do
        if line:find("phase=zoom-estimate", 1, true) then
            estimates = estimates + 1
            assert(line:find("mode=approximate", 1, true))
        end
    end
    assert(estimates == 1 and traceHas("wheel", "pin") and plugin.traceCount <= 16)

    -- Without the default opening zoom, cold arrows and absent/malformed
    -- variables still cannot synthesize a Surface anchor.
    startCold(3200, 9800, function() sprite.spriteID = 22448 end)
    noAction()
    for _, configure in ipairs({
        function() interface.children[5] = nil end,
        function() tooltip.visibleGlobal = false end,
        function() tooltip.type = ui.ComponentType.SPRITE end,
        function() tooltip.children = {} end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD = nil end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = nil end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = "bad" end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500 } end,
        function() var.VarClient.WORLDMAP_ZOOM = nil end,
        function() var.VarClient.WORLDMAP_ZOOM.value = "50" end,
        function() var.VarClient.WORLDMAP_ZOOM.value = 0 end,
        function() var.VarClient = nil end,
        function() var = nil end,
    }) do
        startCold(nil, nil, configure)
        noAction()
    end
    startCold(nil, nil, function()
        var.VarClient.WORLDMAP_FOCUS = nil
        sprite.spriteID = 22448
    end)
    noAction()
    sprite.spriteID = 22446
    expectTarget(800, 400, 3200, 3500)

    -- Each conservative reset erases calibration. Valid variables plus an
    -- arrow cannot recover it; a visible pin and fresh hover can.
    for _, reset in ipairs({
        function()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
            noAction()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
        end,
        function()
            var.VarClient.WORLDMAP_ZOOM.value = 0
            noAction()
            var.VarClient.WORLDMAP_ZOOM.value = 100
        end,
        function()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3201, z = 3500, level = 0 }
            var.VarClient.WORLDMAP_ZOOM.value = 50
            noAction()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3200, z = 3500, level = 0 }
            var.VarClient.WORLDMAP_ZOOM.value = 100
        end,
        function() viewport.width = 799; noAction(); viewport.width = 800 end,
        function()
            Event.WindowFocusChanged.Fire({ hasFocus = false })
            Event.WindowFocusChanged.Fire({ hasFocus = true })
        end,
        function() Event.WindowSizeChanged.Fire({ newWidth = 1600, newHeight = 1200 }) end,
    }) do
        startCold()
        local captured = expectTarget(800, 400, 3200, 3500)
        sprite.spriteID = 22448
        reset()
        noAction()
        selectEntry(captured)
        assert(selected[#selected] == captured.args[2],
            "dispatch must not invent a projection-availability gate for a frozen valid tile")
        sprite.spriteID = 22446
        expectTarget(800, 400, 3200, 3500)
    end

    do
        local function startDefault(configure)
            startCold(3297, 10132, function()
                var.VarClient.WORLDMAP_ZOOM.value = 75
                sprite.spriteID = 22448
                interface.canvas.xyGlobal.x = 225
                interface.canvas.width, interface.canvas.height = 800, 600
                if configure then configure() end
            end)
        end
        local function defaultCentre()
            return expectTarget(625, 332, 3231, 3229, nil, nil, nil, true)
        end

        -- Switching from Underground to Surface bootstraps the assumed centre,
        -- not the dungeon-valued player/focus variables from the native capture.
        startDefault(function() label.content = "RuneScape Underground" end)
        assert(request(1).entryCount == 1)
        label.content = "RuneScape Surface"
        Event.Logic.Fire()
        assert(request(1).entryCount == 1, "default projection still requires fresh native hover")
        local initial = expectTarget(625, 332, 3231, 3229, 2, 1.5, nil, true)
        assert(initial.args[2].x == 3231 and initial.args[2].z == 3229 and initial.args[2].level == 0)
        local defaultCanvas = mark(initial, 625, 332)
        assert(traceHas("default-center", "approximate"))
        local clears = defaultCanvas.clears
        local initialAllocations = allocations
        for _ = 1, 24 do
            Event.Logic.Fire()
            assert(defaultCentre().args[2] == initial.args[2])
        end
        assert(defaultCanvas.clears == clears and allocations == initialAllocations,
            "stable default picks must reuse the frozen coordinate and draw commands")

        gesture(clickHook, 625, 332)
        gesture(holdHook, 655, 302)
        gesture(holdHook, 655, 302, viewport)
        gesture(releaseHook, 655, 302)
        mark(expectTarget(625, 332, 3221, 3219, nil, nil, nil, true), 625, 332)
        var.VarClient.WORLDMAP_ZOOM.value = 50
        mark(expectTarget(800, 400, 3309, 3185, nil, nil, nil, true), 801, 400)
        var.VarClient.WORLDMAP_ZOOM.value = 75
        expectTarget(625, 332, 3221, 3219, nil, nil, nil, true)
        selectEntry(initial)
        assert(selected[#selected] == initial.args[2],
            "a default-view selection must stay frozen across pan and zoom")

        local beforeReopen = #selected
        viewport.visibleGlobal = false
        Event.Logic.Fire()
        viewport.visibleGlobal = true
        Event.Logic.Fire()
        assert(request(1).entryCount == 1)
        defaultCentre()
        selectEntry(initial)
        assert(#selected == beforeReopen, "reopening invalidates the old default-view menu generation")

        -- Real geometry overrides the assumption and restores normal labels.
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
        var.VarClient.WORLDMAP_FOCUS.value = var.VarClient.WORLDMAP_PLAYER_COORD.value
        sprite.spriteID = 22446
        mark(expectTarget(800, 400, 3200, 3500), 800, 400)
        interface.children[5] = nil
        noAction()
        interface.children[5], sprite.spriteID = tooltip, 22448
        noAction()
        sprite.spriteID = 22446
        expectTarget(800, 400, 3200, 3500)

        -- The off-map default can have no player marker or pin layer at all.
        for _, configure in ipairs({
            function() interface.children[5] = nil end,
            function() tooltip.visibleGlobal = false end,
            function() tooltip.type = ui.ComponentType.SPRITE end,
            function() tooltip.children = {} end,
            function() sprite.spriteID = 22446; sprite.visibleGlobal = false end,
        }) do
            startDefault(configure)
            local entry = defaultCentre()
            mark(entry, 625, 332)
            var.VarClient.WORLDMAP_ZOOM.value = 50
            Event.Logic.Fire()
            assert(defaultCentre().args[2] == entry.args[2])
            mark(expectTarget(800, 400, 3319, 3195, nil, nil, nil, true), 801, 400)
        end
        startDefault(function()
            viewport.xyGlobal.x, viewport.xyGlobal.y = 100, 50
            viewport.width, viewport.height = 1200, 800
        end)
        mark(expectTarget(625, 332, 3231, 3229, nil, nil, nil, true), 625, 332)
        mark(expectTarget(700, 450, 3256, 3190, nil, nil, nil, true), 700, 449)
        -- Replay the supplied 3440x1440 native geometry. The legend clips only
        -- the hover layer; (3231,3229) is assumed at the full canvas centre.
        startDefault(function()
            viewport.width, viewport.height = 3215, 1408
            interface.canvas.xyGlobal.x = 0
            interface.canvas.width, interface.canvas.height = 3440, 1408
            tooltip.visibleGlobal = false
        end)
        mark(expectTarget(1720, 736, 3231, 3229, nil, nil, nil, true), 1720, 736)
        mark(expectTarget(2140, 694, 3371, 3243, nil, nil, nil, true), 2140, 694)
        expectTarget(1492, 532, 3155, 3297, nil, nil, nil, true)
        -- At the old projection's (3299,3220) tile centre, target the measured
        -- intended tile (3307,3231), with the same picking/drawing transform.
        mark(expectTarget(1948, 730, 3307, 3231, nil, nil, nil, true), 1948, 730)
        local canvasDiagnostic = plugin:GetDiagnostic(true, false)
        assert(canvasDiagnostic:find("origin=(2657.667,3474.333) units=3.000", 1, true)
            and canvasDiagnostic:find("calibration=default-canvas-center", 1, true))
        startCold(nil, nil, function() var.VarClient.WORLDMAP_ZOOM.value = 75 end)
        expectTarget(800, 400, 3200, 3500)
        assert(plugin:GetDiagnostic(true, false):find("calibration=player-pin", 1, true))
        startCold(nil, nil, function()
            var.VarClient.WORLDMAP_ZOOM.value = 75
            interface.canvas = nil
        end)
        expectTarget(800, 400, 3200, 3500)

        -- Missing or invalid drawing geometry cannot bootstrap an origin, nor
        -- can restoring it later recenter an already-open view.
        for _, invalidate in ipairs({
            function() interface.canvas = nil end,
            function() interface.canvas.visibleGlobal = false end,
            function() interface.canvas.type = ui.ComponentType.SPRITE end,
            function() interface.canvas.categoryID = 0 end,
            function() interface.canvas.dynamicID = 0 end,
            function() interface.canvas.width = 0 end,
            function() interface.canvas.height = 0 end,
        }) do
            local restoredCanvas
            startDefault(function()
                restoredCanvas = interface.canvas
                invalidate()
            end)
            noAction()
            interface.canvas = restoredCanvas
            restoredCanvas.visibleGlobal, restoredCanvas.type = true, ui.ComponentType.LAYER
            restoredCanvas.categoryID, restoredCanvas.dynamicID = -1, -1
            restoredCanvas.width, restoredCanvas.height = 800, 600
            noAction()
        end

        -- Invalid opening state consumes the bootstrap opportunity. Restoring
        -- variables or reaching 75% later cannot recenter a potentially moved view.
        for _, configure in ipairs({
            function() var.VarClient.WORLDMAP_PLAYER_COORD = nil end,
            function() var.VarClient.WORLDMAP_PLAYER_COORD.value = "bad" end,
            function() var.VarClient.WORLDMAP_ZOOM = nil end,
            function() var.VarClient.WORLDMAP_ZOOM.value = 50 end,
            function() var.VarClient.WORLDMAP_ZOOM.value = "75" end,
            function() var.VarClient.WORLDMAP_ZOOM.value = 0 end,
            function() var = nil end,
            function() playerAvailable = false end,
        }) do
            startDefault(configure)
            noAction()
            var = { VarClient = {
                WORLDMAP_PLAYER_COORD = { value = { x = 3297, z = 10132, level = 0 } },
                WORLDMAP_FOCUS = { value = { x = 3297, z = 10132, level = 0 } },
                WORLDMAP_ZOOM = { value = 75 },
            } }
            playerAvailable = true
            noAction()
        end

        -- A default calibration obeys the same context reset gates as a pin
        -- calibration. Ordinary menu/logic refreshes must never seed it again.
        for _, reset in ipairs({
            function()
                var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
                noAction()
                var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3297, z = 10132, level = 0 }
            end,
            function()
                var.VarClient.WORLDMAP_ZOOM.value = 0
                noAction()
                var.VarClient.WORLDMAP_ZOOM.value = 75
            end,
            function()
                var.VarClient.WORLDMAP_FOCUS.value = { x = 3298, z = 10132, level = 0 }
                noAction()
                var.VarClient.WORLDMAP_FOCUS.value = { x = 3297, z = 10132, level = 0 }
            end,
            function() viewport.width = 801; noAction(); viewport.width = 800 end,
            function()
                interface.canvas.xyGlobal.x = 226
                noAction()
                interface.canvas.xyGlobal.x = 225
            end,
            function()
                interface.canvas.xyGlobal.y = 33
                noAction()
                interface.canvas.xyGlobal.y = 32
            end,
            function() interface.canvas.width = 801; noAction(); interface.canvas.width = 800 end,
            function() interface.canvas.height = 601; noAction(); interface.canvas.height = 600 end,
            function()
                interface.canvas.visibleGlobal = false
                noAction()
                interface.canvas.visibleGlobal = true
            end,
            function()
                local canvas = interface.canvas
                interface.canvas = nil
                noAction()
                interface.canvas = canvas
            end,
            function()
                Event.WindowFocusChanged.Fire({ hasFocus = false })
                Event.WindowFocusChanged.Fire({ hasFocus = true })
            end,
            function() Event.WindowSizeChanged.Fire({ newWidth = 1600, newHeight = 1200 }) end,
        }) do
            startDefault()
            local captured = defaultCentre()
            mark(captured, 625, 332)
            reset()
            Event.Logic.Fire()
            noAction()
            selectEntry(captured)
            assert(selected[#selected] == captured.args[2],
                "projection resets must not invalidate an otherwise valid frozen menu")
            var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
            var.VarClient.WORLDMAP_FOCUS.value = var.VarClient.WORLDMAP_PLAYER_COORD.value
            sprite.spriteID = 22446
            expectTarget(800, 400, 3200, 3500)
        end
    end

    -- Havenhythe labels stay in displayed space; callbacks stay in source space.
    startCold(4164, 3311)
    local haven = expectTarget(800, 400, 4164, 3311)
    assert(haven.args[2].x == 3460 and haven.args[2].z == 1519 and haven.args[2].level == 0)
    mark(haven, 800, 400)
    sprite.spriteID = 22448
    var.VarClient.WORLDMAP_ZOOM.value = 50
    haven = approximate(4208, 3294)
    assert(haven.args[2].x == 3504 and haven.args[2].z == 1502 and haven.args[2].level == 0)
    mark(haven, 801, 400)

    startCold(1, 1, function()
        sprite.xyGlobal.x, sprite.xyGlobal.y = 778.5, 370.5
    end)
    expectTarget(804, 396, 1, 1)
    sprite.spriteID = 22448
    approximate(0, 0)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    hoverAt(800, 400)
    assert(request(1).entryCount == 1
        and plugin:GetDiagnostic(true, false):find("projected tile outside world bounds", 1, true))

    -- Prifddinas opens at 100% with no pin when the player is elsewhere.
    -- Replay the native geometry and stale player/focus from the supplied capture.
    local function startPrif(configure)
        startCold(2790, 3452, function()
            label.content = "Prifddinas"
            viewport.width, viewport.height = 3215, 1408
            tooltip.visibleGlobal = false
            if configure then configure() end
        end)
    end
    startPrif()
    assert(request(1).entryCount == 1, "Prifddinas still requires native hover calibration")
    local prifCentre = expectTarget(1720, 736, 2208, 3360, 1.5, 2, nil, true)
    assert(prifCentre.args[2].level == 1, "Prifddinas picks must target the city plane")
    mark(prifCentre, 1720, 736)
    local prifAllocations = allocations
    assert(expectTarget(1720, 736, 2208, 3360, nil, nil, nil, true).args[2] == prifCentre.args[2]
        and allocations == prifAllocations, "stable Prifddinas picks must reuse the coordinate")
    local southwest = expectTarget(1080, 1120, 2048, 3264, nil, nil, nil, true)
    assert(southwest.args[2].level == 0, "the southwest map section uses plane zero")
    local northwest = expectTarget(1332, 356, 2111, 3455, nil, nil, nil, true)
    assert(northwest.args[2].level == 0, "the northwest map section uses plane zero")
    for _, point in ipairs({ { 1076, 736 }, { 2104, 736 }, { 1720, 352 }, { 1720, 1124 } }) do
        hoverAt(point[1], point[2])
        assert(request(1).entryCount == 1, "blank space outside Prifddinas must not select world tiles")
    end
    gesture(clickHook, 1720, 736)
    gesture(holdHook, 1760, 716)
    gesture(releaseHook, 1760, 716)
    expectTarget(1720, 736, 2198, 3355, nil, nil, nil, true)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    expectTarget(1832, 736, 2226, 3355, nil, nil, nil, true)
    selectEntry(prifCentre)
    assert(selected[#selected] == prifCentre.args[2], "Prifddinas picks stay frozen after pan and zoom")

    -- Switching between two supported maps must invalidate hooks, projection,
    -- cached planes, and menu callbacks even without a close/reopen.
    startCold(2208, 3360, function()
        var.VarClient.WORLDMAP_PLAYER_COORD.value.level = 1
    end)
    local surfacePick = expectTarget(800, 400, 2208, 3360)
    assert(surfacePick.args[2].level == 0)
    label.content = "Prifddinas"
    local beforeSwitch = #selected
    selectEntry(surfacePick)
    assert(#selected == beforeSwitch, "a Surface menu must be rejected immediately after a map switch")
    Event.Logic.Fire()
    assert(request(1).entryCount == 1, "switching maps needs fresh hover calibration")
    local cityPick = expectTarget(800, 400, 2208, 3360)
    assert(cityPick.args[2] ~= surfacePick.args[2] and cityPick.args[2].level == 1,
        "identical display tiles on different maps must not reuse a cached source plane")
    local cityRoute = {
        { x = 2208, z = 3360, level = 1 }, { x = 2209, z = 3360, level = 1 },
    }
    plugin:SetPath(cityRoute[2], cityRoute)
    local cityCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
    assert(cityCanvas.items[1].kind == "triangle"
        and cityCanvas.items[#cityCanvas.items].kind == "sprite",
        "the city route and destination must render on Prifddinas")
    label.content = "RuneScape Surface"
    selectEntry(cityPick)
    assert(#selected == beforeSwitch, "a city menu must be rejected immediately on return to Surface")
    Event.Logic.Fire()
    expectTarget(800, 400, 2208, 3360)
    local surfaceCanvas = assert(viewport:GetChild(plugin.overlay.categoryID, plugin.overlay.dynamicID))
    assert(#surfaceCanvas.items == 0, "Surface must not retain city-plane route or destination drawables")

    -- A real city pin takes precedence over the fixed opening anchor.
    startPrif(function()
        tooltip.visibleGlobal = true
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 2210, z = 3365, level = 1 }
    end)
    local pinned = expectTarget(800, 400, 2210, 3365)
    mark(pinned, 800, 400)
    sprite.spriteID = 22448
    expectTarget(800, 400, 2210, 3365, nil, nil, nil, true)
    sprite.spriteID = 22446
    expectTarget(800, 400, 2210, 3365)

    startPrif(function()
        -- A stale visible pin for a player outside the selected map cannot anchor it.
        tooltip.visibleGlobal = true
    end)
    expectTarget(1720, 736, 2208, 3360, nil, nil, nil, true)
    var.VarClient.WORLDMAP_FOCUS.value = { x = 2791, z = 3452, level = 0 }
    hoverAt(1720, 736)
    assert(request(1).entryCount == 1, "a context change must not silently reuse the default anchor")
    startPrif(function() var.VarClient.WORLDMAP_ZOOM.value = 75 end)
    hoverAt(1720, 736)
    assert(request(1).entryCount == 1, "a cold Prifddinas map at a different zoom has no verified anchor")

    activeInterface = nil
    Event.Logic.Fire()
    var, mouse, available, playerAvailable = savedVar, savedMouse, savedAvailable, savedPlayerAvailable
    activeInterface, interface, viewport, sprite, tooltip, label =
        savedInterface, savedInterface, savedViewport, savedSprite, savedTooltip, savedLabel
    plugin:SetPath(destination, route, transitions, cursor)
    Event.Logic.Fire()
    while #selected > selectionCount do table.remove(selected) end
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

sprite.spriteID = 22448
local approximateAtShutdown = expectTarget(1492, 532, 3210, 3400, nil, nil, nil, true)
sprite.spriteID = 22446

local staleHover = assert(viewport.hooks[repeatHook]).callback
local staleClick = assert(activeInterface.canvas.hooks[clickHook]).callback
local staleWheel = assert(activeInterface.canvas.hooks[wheelHook]).callback
viewport.hooks = {} -- The client can also clear hooks immediately before shutdown.
local beforeDestroy = viewport.removals
local canvasBeforeDestroy = activeInterface.canvas.removals
local staleLogic = next(Event.Logic.listeners) and select(2, next(Event.Logic.listeners))
local staleMenu = next(Event.MiniMenuReady.listeners) and select(2, next(Event.MiniMenuReady.listeners))
plugin:Destroy()
local beforeLateSelection = #selected
selectEntry(approximateAtShutdown)
assert(#selected == beforeLateSelection, "destroyed selectors must reject frozen approximate actions")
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

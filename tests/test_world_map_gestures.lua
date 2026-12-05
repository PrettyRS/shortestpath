package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
h.Open(1436, 507)
h.expectTarget(1492, 532, 3210, 3400)
local oldPinX, oldPinY = h.sprite.xyGlobal.x, h.sprite.xyGlobal.y
-- Replay the supplied visible-pin capture independently: the arrow capture
-- used another player position/zoom and is not a continuous calibration pair.
local playerVariable = var.VarClient.WORLDMAP_PLAYER_COORD
local capturedPlayer, capturedFocus = playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value
playerVariable.value = { level = 0, x = 2974, z = 3205 }
var.VarClient.WORLDMAP_FOCUS.value = playerVariable.value
var.VarClient.WORLDMAP_ZOOM.value = 200
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1528, 671
h.expectTarget(2175, 662, 3052, 3209)
playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value = capturedPlayer, capturedFocus
var.VarClient.WORLDMAP_ZOOM.value = 75
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY

h.expectTarget(1492, 532, 3210, 3400)
h.gesture(h.clickHook, 1492, 532)
-- Deliberately move the native pin differently from the input estimate.
-- The trace must retain that disagreement rather than logging the corrected
-- origin and making every prediction appear accurate.
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX + 12, oldPinY - 6
h.gesture(h.holdHook, 1507, 529)
h.expectTarget(1507, 529, 3211, 3399)
local holdMeasurement
for line in h.plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=hold", 1, true) then holdMeasurement = line end
end
assert(
    holdMeasurement
        and holdMeasurement:find("inputUI=(1507.000,529.000)", 1, true)
        and holdMeasurement:find("mouseUI=(1507.000,529.000)", 1, true)
        and holdMeasurement:find("pinUI=(1473.500,526.500)", 1, true)
        and holdMeasurement:find("errorUI=(3.000,3.000)", 1, true),
    "gesture measurements must expose native-versus-predicted movement in the same UI units"
)
h.gesture(h.releaseHook, 1510, 530)
Event.Logic.Fire()
local anchorMeasurement
for line in h.plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=anchor", 1, true) then anchorMeasurement = line end
end
assert(
    anchorMeasurement and anchorMeasurement:find("errorUI=(6.000,6.000)", 1, true),
    "recalibration must preserve the residual from before the native anchor overwrote the estimate"
)
local fullDiagnostic = h.plugin:GetDiagnostic()
local statusOnly = h.plugin:GetDiagnostic(true, false)
local traceOnly = h.plugin:GetDiagnostic(false, true)
local countersOnly = h.plugin:GetDiagnostic(false, false)
assert(
    fullDiagnostic:find("reason=", 1, true)
        and fullDiagnostic:find("phase=hold", 1, true)
        and fullDiagnostic:find("phase=anchor", 1, true),
    "default diagnostics must preserve status and the recorded gesture trace"
)
assert(
    statusOnly:find("projection=", 1, true)
        and statusOnly:find("reason=", 1, true)
        and not statusOnly:find("trace phase=", 1, true)
        and not statusOnly:find("\n", 1, true),
    "status-only diagnostics must not format recorded trace samples"
)
assert(
    traceOnly:find("phase=hold", 1, true)
        and traceOnly:find("phase=anchor", 1, true)
        and not traceOnly:find("menuEvents=", 1, true)
        and not traceOnly:find("projection=", 1, true)
        and not traceOnly:find("reason=", 1, true),
    "trace-only diagnostics must contain recorded measurements without status"
)
assert(countersOnly == "", "disabling status and trace must yield no selector diagnostic output")
local originalGetInterface, originalTrace, originalTraceCount =
    ui.Interfaces.GetInterface, h.plugin.trace.samples, h.plugin.trace.count
ui.Interfaces.GetInterface = function() error("disabled status must not query the native map") end
h.plugin.trace.samples = setmetatable({}, {
    __index = function() error("disabled trace must not read recorded samples") end,
})
h.plugin.trace.count = 1
assert(
    h.plugin:GetDiagnostic(false, false) == "",
    "all disabled diagnostics must skip both native status and trace access"
)
ui.Interfaces.GetInterface = originalGetInterface
assert(
    h.plugin:GetDiagnostic(true, false) == statusOnly,
    "status-only diagnostics must skip even malformed recorded samples"
)
h.plugin.trace.samples, h.plugin.trace.count = originalTrace, originalTraceCount
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY
h.expectTarget(1492, 532, 3210, 3400)
assert(h.interface.canvas.hooks[h.wheelHook].callback(h.interface.canvas, -1) == true)
var.VarClient.WORLDMAP_ZOOM.value = 100
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX - 6, oldPinY - 7
Event.Logic.Fire()
-- Zoom geometry can keep changing after the zoom variable has reached its
-- target. Preserve the starting state and the latest native frames, even
-- after the history wraps and the initial settling interval has elapsed.
for _ = 1, 20 do
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = h.sprite.xyGlobal.x - 1, h.sprite.xyGlobal.y + 0.5
    Event.Logic.Fire()
end
local zoomMeasurement, latestFrame
for line in h.plugin:GetDiagnostic():gmatch("[^\n]+") do
    if line:find("phase=wheel", 1, true) then zoomMeasurement = line end
    if line:find("phase=frame", 1, true) then latestFrame = line end
end
assert(
    zoomMeasurement
        and zoomMeasurement:find("zoom=75.000", 1, true)
        and zoomMeasurement:find("pinUI=(1461.500,532.500)", 1, true)
        and latestFrame
        and latestFrame:find("zoom=100.000", 1, true)
        and latestFrame:find("pinUI=(1435.500,535.500)", 1, true),
    "zoom measurements must retain both the initial scale and the latest native geometry in chronological order"
)
var.VarClient.WORLDMAP_ZOOM.value = 75
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY

do
    local originalPlayer, originalFocus = playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value
    playerVariable.value = { level = 0, x = 3297, z = 3344 }
    var.VarClient.WORLDMAP_FOCUS.value = playerVariable.value
    var.VarClient.WORLDMAP_ZOOM.value = 200
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1696, 711
    h.expectTarget(1945, 1012, 3325, 3310)
    -- Capture 1: a (+66,-155) UI drag moves the native pin (+72,-152).
    -- Many small input events must give the same raster origin as one event.
    h.gesture(h.clickHook, 1945, 1012)
    for step = 1, 65 do
        h.gesture(h.holdHook, 1945 + step, 1012 + math.floor(-155 * step / 66))
    end
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1768, 559
    h.gesture(h.holdHook, 2011, 857)
    h.gesture(h.holdHook, 2011, 857, h.viewport)
    local measurement
    for line in h.plugin:GetDiagnostic():gmatch("[^\n]+") do
        if line:find("phase=hold", 1, true) then measurement = line end
    end
    assert(
        measurement and measurement:find("errorUI=(0.000,0.000)", 1, true),
        "the captured tile-snapped native pan must not retain the old (-6,-3) UI residual"
    )
    h.gesture(h.releaseHook, 2011, 857)
    h.expectTarget(2011, 857, 3324, 3310)

    -- Capture 2: panning the view south moves the player image north.
    -- Native canvas clicks remain valid even if an icon covers the hover layer.
    h.viewport.isMouseOver = false
    h.gesture(h.clickHook, 1926, 1063)
    h.sprite.spriteID = 22447
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1728, 32
    h.gesture(h.holdHook, 1886, 465)
    h.gesture(h.releaseHook, 1886, 465)
    h.expectTarget(1886, 467, 3314, 3285, nil, nil, nil, true)

    -- Capture 3: a returning native pin overrides the estimate even when no
    -- corresponding drag callbacks were observed.
    h.sprite.spriteID = 22446
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1752, 63
    Event.Logic.Fire()
    h.expectTarget(2070, 480, 3334, 3295)

    -- Capture 4: zoom is already 100% while the center keeps moving one tile
    -- per frame. Follow real geometry rather than preserving a guessed pivot.
    h.hoverAt(1780, 173)
    assert(h.interface.canvas.hooks[h.wheelHook].callback(h.interface.canvas, -1) == true)
    var.VarClient.WORLDMAP_ZOOM.value = 100
    for step = 0, 8 do
        h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1744, 223 - step * 4
        Event.Logic.Fire()
        h.expectTarget(1780, 173, 3300, 3363 - step)
    end
    playerVariable.value, var.VarClient.WORLDMAP_FOCUS.value = originalPlayer, originalFocus
    var.VarClient.WORLDMAP_ZOOM.value = 75
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY
end

h.expectTarget(1492, 532, 3210, 3400, 1.5, 2.25)
h.gesture(h.clickHook, 1492, 532)
-- The native marker is replaced, not moved to an offscreen coordinate.
h.sprite.spriteID = 22448
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 3391, 1390
h.gesture(h.holdHook, 1792, 682)
-- A duplicate event from the overlay must not apply the same pan twice.
h.gesture(h.holdHook, 1792, 682, h.viewport)
h.expectTarget(1492, 532, 3110, 3450, 1.5, 2.25, nil, true)
h.gesture(h.releaseHook, 1852, 742)
local offscreen = h.expectTarget(1492, 532, 3090, 3470, nil, nil, nil, true)
Event.Logic.Fire()
assert(h.request(1).entryCount == 2, "releasing a drag must preserve the tracked map origin")
for _, position in ipairs({ { -25, 500 }, { 3440, 500 }, { 1500, -25 }, { 1500, 1440 } }) do
    h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = position[1], position[2]
    h.expectTarget(1492, 532, 3090, 3470, nil, nil, nil, true)
end

h.hoverAt(1492, 532, 1.5, 2.25)
assert(h.interface.canvas.hooks[h.wheelHook].callback(h.interface.canvas, -1) == true)
var.VarClient.WORLDMAP_ZOOM.value = 100
h.expectTarget(1492, 532, 3119, 3453, nil, nil, nil, true)
-- The centre-pivot fallback is approximate; returning real geometry overrides it.
h.sprite.spriteID = 22446
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY
h.expectTarget(1492, 532, 3208, 3400)
h.gesture(h.clickHook, 1532, 492, h.viewport)
h.sprite.spriteID = 22448
h.gesture(h.holdHook, 1412, 552, h.viewport)
h.gesture(h.releaseHook, 1412, 552, h.viewport)
h.expectTarget(1532, 492, 3248, 3425, nil, nil, nil, true)
assert(h.plugin:GetDiagnostic():find("projection=approximate", 1, true))
var.VarClient.WORLDMAP_ZOOM.value = 50
h.expectTarget(1492, 532, 3153, 3466, nil, nil, nil, true)
h.selectEntry(offscreen)
assert(
    h.selected[#h.selected] == offscreen.args[2]
        and h.selected[#h.selected].x == 3090
        and h.selected[#h.selected].z == 3470,
    "an offscreen-pin menu selection must keep its frozen tile after further panning and zooming"
)
table.remove(h.selected)
assert(
    not h.interface.canvas.enabled and h.interface.canvas.clickthrough,
    "observing the map canvas must not change its enabled or clickthrough state"
)

print("gestures passed")

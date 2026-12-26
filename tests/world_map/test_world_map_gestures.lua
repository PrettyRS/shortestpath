package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map/world_map_fixture").new()
require("tests/world_map/world_map_actions").new(h)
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
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX + 12, oldPinY - 6
h.gesture(h.holdHook, 1507, 529)
h.expectTarget(1507, 529, 3211, 3399)
h.gesture(h.releaseHook, 1510, 530)
Event.Logic.Fire()
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY
h.expectTarget(1492, 532, 3210, 3400)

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

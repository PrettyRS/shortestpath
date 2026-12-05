package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
h.Open(1436, 507)
h.expectTarget(1492, 532, 3210, 3400)
local oldPinX, oldPinY = h.sprite.xyGlobal.x, h.sprite.xyGlobal.y
local playerVariable = var.VarClient.WORLDMAP_PLAYER_COORD
-- A real pin reappearance corrects accumulated input tracking.
h.sprite.spriteID = 22446
h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = oldPinX, oldPinY
var.VarClient.WORLDMAP_ZOOM.value = 75
h.expectTarget(1492, 532, 3210, 3400)
assert(h.plugin:GetDiagnostic():find("projection=pin", 1, true))
h.gesture(h.clickHook, 1492, 532)
h.sprite.spriteID = 22448
h.gesture(h.holdHook, 1792, 682)
h.gesture(h.releaseHook, 1792, 682)
local originalFocus = var.VarClient.WORLDMAP_FOCUS.value
var.VarClient.WORLDMAP_FOCUS.value = { level = 0, x = 3205, z = 3400 }
h.withheld()
assert(h.plugin:GetDiagnostic():find("recenter player", 1, true))
var.VarClient.WORLDMAP_FOCUS.value = originalFocus
h.sprite.spriteID = 22446
h.expectTarget(1492, 532, 3210, 3400)

h.gesture(h.clickHook, 1492, 532)
h.sprite.spriteID = 22448
h.gesture(h.holdHook, 1792, 682)
Event.WindowFocusChanged.Fire({ hasFocus = false })
Event.WindowFocusChanged.Fire({ hasFocus = true })
h.withheld()
h.sprite.spriteID = 22446
h.expectTarget(1492, 532, 3210, 3400)

h.gesture(h.clickHook, 1492, 532)
h.sprite.spriteID = 22448
h.gesture(h.holdHook, 1792, 682)
h.gesture(h.releaseHook, 1792, 682)
Event.WindowSizeChanged.Fire({ newWidth = 3440, newHeight = 1440 })
h.withheld()
h.sprite.spriteID = 22446
h.expectTarget(1492, 532, 3210, 3400)

-- Reopening at the default zoom seeds a new assumed centre, not the stale pan.
h.gesture(h.clickHook, 1492, 532)
h.sprite.spriteID = 22448
h.gesture(h.holdHook, 1792, 682)
h.viewport.visibleGlobal = false
Event.Logic.Fire()
h.viewport.visibleGlobal = true
Event.Logic.Fire()
h.expectTarget(1492, 532, 3155, 3297, nil, nil, nil, true)
h.sprite.spriteID = 22446
h.expectTarget(1492, 532, 3210, 3400)

for _, bad in ipairs({
    { x = 12800, z = 3400, level = 0 },
    { x = 3200, z = -1, level = 0 },
    { x = 0, z = 0, level = 0 },
    { x = 3200, z = 3400, level = 4 },
    { x = 3200.5, z = 3400, level = 0 },
}) do
    playerVariable.value = bad
    h.withheld()
end
playerVariable.value = 123
h.withheld()
playerVariable.value = nil
h.withheld()
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)
local zoomVariable = var.VarClient.WORLDMAP_ZOOM
for _, bad in ipairs({ 0, -25, math.huge, 0 / 0, "75" }) do
    zoomVariable.value = bad
    h.withheld()
end
zoomVariable.value = 75
playerVariable.value = CoordGrid.new(0, 199, 199, 62, 62)
h.hoverAt(1492, 532)
assert(h.request(1).entryCount == 1, "out-of-bounds east targets must be withheld")
playerVariable.value = CoordGrid.new(0, 0, 0, 1, 1)
h.hoverAt(1400, 532)
assert(h.request(1).entryCount == 1, "out-of-bounds west targets must be withheld")
h.hoverAt(1458, 535)
local originMenu = h.request(1)
assert(
    originMenu.entries[1].label == "Set Shortest Path destination (0, 0)",
    "world origin is a valid target when projected from a valid nearby player anchor"
)
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)

h.hoverAt(200, 532)
assert(h.request(1).entryCount == 1, "outside the horizontal viewport/legend is not map imagery")
h.hoverAt(300, 20)
assert(h.request(1).entryCount == 1, "top bars are outside the map viewport")
h.hoverAt(3441, 532)
assert(h.request(1).entryCount == 1, "the far side of the viewport is excluded")
h.hoverAt(1492, 1441)
assert(h.request(1).entryCount == 1, "the viewport's bottom edge is excluded")
h.hoverAt(1492, 532)
assert(h.request(1).entryCount == 2)

h.label.visibleGlobal = false
assert(h.request(1).entryCount == 1, "a hidden name label cannot certify Surface")
h.label.visibleGlobal = true
h.label.content = ""
assert(h.request(1).entryCount == 1, "a blank map name cannot certify Surface")
h.label.content = "RuneScape Surface"
h.label.type = ui.ComponentType.SPRITE
assert(h.request(1).entryCount == 1, "only the observed label layout is supported")
h.label.type = ui.ComponentType.LABEL

print("validity passed")

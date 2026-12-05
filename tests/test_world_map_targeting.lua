package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
local cold = h.request(1)
assert(cold.entryCount == 1 and cold.swaps == 0, "an unopened native map has no destination action")

h.Open(1697, 711)
assert(h.request(1).entryCount == 1, "an open map requires a calibrated native hover before offering an action")

local first = h.expectTarget(1722, 736, 3200, 3400, 1, 1, h.hoverHook)
assert(first.args[2].level == 0)
assert(h.viewport.enabled and h.viewport.clickthrough, "observer hooks may not alter native interaction")
local ordered = h.request(3)
assert(
    ordered.entries[1].label == "native 1"
        and ordered.entries[2].label == "native 2"
        and ordered.entries[3].label:find("Set Shortest Path destination", 1, true) == 1
        and ordered.entries[4].label == "native 3"
        and ordered.swaps == 1,
    "append and a single swap preserve the original default and relative native order"
)
local empty = h.request(0)
assert(empty.entryCount == 0 and empty.swaps == 0, "an empty native menu may not acquire an action")

h.expectTarget(1753, 736, 3210, 3400)
h.expectTarget(1692, 736, 3190, 3400)
h.expectTarget(1722, 706, 3200, 3410)
h.expectTarget(1722, 767, 3200, 3390)
h.expectTarget(1753, 706, 3210, 3410)
h.expectTarget(1692, 767, 3190, 3390)
assert(h.tooltip.xyGlobal.x == 400, "tooltip parent has a distinct origin from the pin sprite")

h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 1442, 507
h.expectTarget(1498, 532, 3210, 3400)
h.expectTarget(1467, 502, 3200, 3410)
h.sprite.xyGlobal.x = 1436
var.VarClient.WORLDMAP_ZOOM.value = 100
h.expectTarget(1502, 532, 3210, 3400)
h.expectTarget(1422, 532, 3190, 3400)
h.expectTarget(1461, 492, 3200, 3410)
h.expectTarget(1461, 573, 3200, 3390)
var.VarClient.WORLDMAP_ZOOM.value = 50
h.expectTarget(1482, 532, 3210, 3400)
var.VarClient.WORLDMAP_ZOOM.value = 37
h.expectTarget(1537, 532, 3250, 3400)
var.VarClient.WORLDMAP_ZOOM.value = 75
h.sprite.xyGlobal.x = 1442
h.expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
Event.Logic.Fire()
local wrapped = h.expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
Event.Logic.Fire()
assert(h.request(1).entryCount == 2, "fresh native wrappers must not erase a valid mouse calibration")
h.selectEntry(wrapped)
assert(
    h.selected[#h.selected].x == 3210 and h.selected[#h.selected].z == 3400,
    "native menu callbacks must accept fresh wrappers for the same Surface map"
)
table.remove(h.selected)
h.iteratorReportsVisibility = false
h.expectTarget(1498, 532, 3210, 3400, 1.5, 2.25)
h.iteratorReportsVisibility = true
assert(h.plugin:GetDiagnostic():find("reason=ready", 1, true))
h.expectTarget(1498, 532, 3210, 3400, 2, 1.25)

local allocationsBefore = h.allocations
local reusable = h.expectTarget(1498, 532, 3210, 3400).args[2]
for _ = 1, 8 do
    local repeated = h.expectTarget(1498, 532, 3210, 3400)
    assert(repeated.args[2] == reusable, "the frozen tile must reuse its immutable coordinate")
end
assert(h.allocations == allocationsBefore, "the unchanged tile must not allocate another CoordGrid")

local frozen = h.expectTarget(1498, 532, 3210, 3400)
h.mouse = { x = 1800, y = 800 }
h.sprite.xyGlobal.x = 1350
h.selectEntry(frozen)
assert(
    #h.selected == 1 and h.selected[1] == frozen.args[2] and h.selected[1].x == 3210,
    "selecting later uses the menu's frozen tile, not current mouse or pin"
)
h.label.content = "RuneScape Underground"
h.selectEntry(frozen)
assert(#h.selected == 1, "selection must recheck the current Surface layout")
Event.Logic.Fire()
assert(not h.viewport.hooks[h.hoverHook], "unsupported layouts must detach native hooks")
assert(h.request(1).entryCount == 1)
h.label.content = "RuneScape Surface"
Event.Logic.Fire()
h.sprite.xyGlobal.x = 1436
assert(h.request(1).entryCount == 1, "reopen needs a fresh calibrated hover")
local currentEntry = h.expectTarget(1492, 532, 3210, 3400)

h.playerAvailable = false
assert(h.request(1).entryCount == 1)
h.selectEntry(currentEntry)
assert(#h.selected == 1, "a missing player must not receive a late menu selection")
h.playerAvailable = true
local playerVariable = var.VarClient.WORLDMAP_PLAYER_COORD
local liveEntry = h.expectTarget(1492, 532, 3210, 3400)
playerVariable.value = nil
h.selectEntry(liveEntry)
assert(#h.selected == 1, "selection must recheck the player's current world coordinate")
playerVariable.value = CoordGrid.new(0, 50, 53, 0, 8)
h.available = false
assert(h.viewport.hooks[h.repeatHook].callback(h.viewport, 100, 100))
assert(h.request(1).entryCount == 1, "a platform without mouse coordinates cannot offer the action")
h.available = true
h.mouse = nil
assert(h.viewport.hooks[h.repeatHook].callback(h.viewport, 100, 100))
assert(h.request(1).entryCount == 1, "a missing mouse sample cannot calibrate")
h.hoverAt(1492, 532)
h.viewport.isMouseOver = false
assert(h.request(1).entryCount == 1, "a different UI covering the map cannot borrow the last hover position")
h.viewport.isMouseOver = true
assert(h.request(1).entryCount == 2)
assert(h.viewport.hooks[h.leaveHook].callback(h.viewport) == true)
h.viewport.isMouseOver = true
h.mouse = { x = 1492, y = 532 }
assert(h.request(1).entryCount == 1, "overlaid UI inside the map rectangle is ineligible after native mouse leave")
h.viewport.isMouseOver = false
assert(h.request(1).entryCount == 1, "leaving the map invalidates the pointer")

h.sprite.visibleGlobal = false
h.withheld()
h.sprite.visibleGlobal = true
h.tooltip.visibleGlobal = false
h.withheld()
h.tooltip.visibleGlobal = true
h.tooltip.children = {}
h.withheld()
h.tooltip.children = { h.component({ type = ui.ComponentType.LABEL, spriteID = 22446, visibleGlobal = true }) }
h.withheld()
h.tooltip.children = { h.sprite }
h.sprite.spriteID = 22445
h.withheld()
h.sprite.spriteID = 22446
h.sprite.width = 0
h.withheld()
h.sprite.width = 51
h.interface.children[5] = nil
h.withheld()
h.interface.children[5] = h.tooltip
h.tooltip.type = ui.ComponentType.SPRITE
h.withheld()
h.tooltip.type = ui.ComponentType.LAYER

print("targeting passed")

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
h.Open(1436, 507)
local first = h.expectTarget(1492, 532, 3210, 3400)
h.selectEntry(first)
Event.Logic.Fire()
local beforeHiddenRemovals, beforeHiddenCanvasRemovals = h.viewport.removals, h.interface.canvas.removals
h.viewport.width = 0
h.queuedInput(h.viewport, h.interface.canvas)
Event.Logic.Fire()
assert(h.request(1).entryCount == 1, "a zero-size viewport cannot offer an action")
h.viewport.width = 3215
h.viewport.visibleGlobal = false
h.queuedInput(h.viewport, h.interface.canvas)
Event.Logic.Fire()
assert(h.request(1).entryCount == 1, "a hidden viewport cannot offer a route action")
assert(
    h.viewport.removals == beforeHiddenRemovals and h.interface.canvas.removals == beforeHiddenCanvasRemovals,
    "closing a hidden native tree must not mutate its hooks"
)
h.viewport.visibleGlobal = true
Event.Logic.Fire()
assert(h.request(1).entryCount == 1, "reopened viewport needs a new hover calibration")
h.expectTarget(1492, 532, 3210, 3400)

Event.WindowSizeChanged.Fire({ newWidth = 2400, newHeight = 1200 })
assert(h.request(1).entryCount == 1, "resize invalidates the old pixel-to-UI scale")
assert(h.plugin:GetDiagnostic():find("no native hover calibration", 1, true))
h.expectTarget(1492, 532, 3210, 3400, 1.25, 1.5)

local previousViewport = h.viewport
local previousCanvas = h.activeInterface.canvas
local previousRemovals = previousViewport.removals
local pendingAtClose = h.expectTarget(1492, 532, 3210, 3400)
h.activeInterface = nil
h.queuedInput(previousViewport, previousCanvas)
Event.Logic.Fire()
assert(h.request(1).entryCount == 1, "an unloaded map cannot keep its destination menu")
h.selectEntry(pendingAtClose)
assert(#h.selected == 1, "a menu from an unloaded map may not select a destination")
h.activeInterface, h.viewport, h.sprite, h.tooltip, h.label = h.makeMap(1697, 711)
Event.Logic.Fire()
assert(previousViewport.removals == previousRemovals, "unloaded native components must not be accessed on detach")
assert(h.request(1).entryCount == 1, "replacement map has no calibrated pointer yet")
h.expectTarget(1722, 736, 3200, 3400)
assert(h.viewport.hooks[h.hoverHook] and previousViewport.hooks[h.hoverHook])
local beforeReplacement = h.expectTarget(1722, 736, 3200, 3400)
local replacedViewport = h.viewport
local replacedCanvas = h.activeInterface.canvas
local replacedRemovals = h.viewport.removals
local replacedCanvasRemovals = replacedCanvas.removals
h.activeInterface, h.viewport, h.sprite, h.tooltip, h.label = h.makeMap(1436, 507)
Event.Logic.Fire()
h.queuedInput(replacedViewport, replacedCanvas)
assert(replacedViewport.removals == replacedRemovals, "replacement must not unsubscribe an unloaded native tree")
assert(
    replacedCanvas.removals == replacedCanvasRemovals,
    "rebuilding the native map must not mutate the old canvas hooks"
)
assert(h.request(1).entryCount == 1, "a rebuilt map must be hovered before adding an action")
h.selectEntry(beforeReplacement)
assert(
    #h.selected == 2 and h.selected[2].x == 3200 and h.selected[2].z == 3400,
    "a frozen Surface tile remains meaningful across native wrapper and tree rebuilds"
)
h.expectTarget(1492, 532, 3210, 3400)
h.viewport.type = ui.ComponentType.SPRITE
h.queuedInput(h.viewport, h.activeInterface.canvas)
Event.Logic.Fire()
assert(h.request(1).entryCount == 1, "a rebuilt map's non-layer viewport cannot accept input")
h.viewport.type = ui.ComponentType.LAYER
Event.Logic.Fire()
h.expectTarget(1492, 532, 3210, 3400)
local liveCanvas = h.activeInterface.canvas
local staleCanvasClick = assert(liveCanvas.hooks[h.clickHook]).callback
liveCanvas.type = ui.ComponentType.SPRITE
assert(staleCanvasClick(h.deadComponent, 1492, 500) == true)
assert(h.plugin.projection.panX == nil, "a replaced game-canvas type cannot start a map gesture")
liveCanvas.type = ui.ComponentType.LAYER
Event.Logic.Fire()
h.expectTarget(1492, 532, 3210, 3400)

for _ = 1, 2 do
    local before = #h.selected
    local pending = h.expectTarget(1492, 532, 3210, 3400)
    -- Closing the native map can clear hooks without unloading its interface.
    h.viewport.hooks = {}
    h.viewport.visibleGlobal = false
    Event.Logic.Fire()
    assert(h.request(1).entryCount == 1, "a closed map must not retain its destination action")
    h.selectEntry(pending)
    assert(#h.selected == before, "closing a reset map must invalidate pending actions")
    h.viewport.visibleGlobal = true
    Event.Logic.Fire()
    assert(h.request(1).entryCount == 1, "reopening after a hook reset requires fresh calibration")
    h.selectEntry(h.expectTarget(1492, 532, 3210, 3400))
    assert(
        #h.selected == before + 1 and h.selected[#h.selected].x == 3210 and h.selected[#h.selected].z == 3400,
        "destination selection must work after every close/reopen cycle"
    )
end

local destination = { x = 3210, z = 3400, level = 0 }
local route = {}
for x = 3200, 3210 do
    route[#route + 1] = { x = x, z = 3400, level = 0 }
end
h.plugin:SetPath(destination, route, nil, 1)
local oldViewport, oldRouteCanvas =
    h.viewport, assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
local oldViewportRemovals = h.viewport.removals
h.activeInterface, h.viewport, h.sprite, h.tooltip, h.label = h.makeMap(1436, 507)
Event.Logic.Fire()
local liveRouteCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
assert(
    liveRouteCanvas ~= oldRouteCanvas
        and oldViewport.removals == oldViewportRemovals
        and liveRouteCanvas.items[#liveRouteCanvas.items].spriteID == 21039,
    "replacing a map with a visible route must draw the selected destination on the new native tree"
)
local replacementEntry = h.expectTarget(1492, 532, 3210, 3400)
h.selectEntry(replacementEntry)
assert(h.selected[#h.selected] == replacementEntry.args[2], "the rebuilt map must still allow selecting a destination")

h.sprite.spriteID = 22448
local approximateAtShutdown = h.expectTarget(1492, 532, 3210, 3400, nil, nil, nil, true)
h.sprite.spriteID = 22446

local staleHover = assert(h.viewport.hooks[h.repeatHook]).callback
local staleClick = assert(h.activeInterface.canvas.hooks[h.clickHook]).callback
local staleWheel = assert(h.activeInterface.canvas.hooks[h.wheelHook]).callback
h.viewport.hooks = {} -- The client can also clear hooks immediately before shutdown.
local beforeDestroy = h.viewport.removals
local canvasBeforeDestroy = h.activeInterface.canvas.removals
local staleLogic = next(Event.Logic.listeners) and select(2, next(Event.Logic.listeners))
local staleMenu = next(Event.MiniMenuReady.listeners) and select(2, next(Event.MiniMenuReady.listeners))
h.plugin:Destroy()
local beforeLateSelection = #h.selected
h.selectEntry(approximateAtShutdown)
assert(#h.selected == beforeLateSelection, "destroyed selectors must reject frozen approximate actions")
assert(
    h.canvasState.created[#h.canvasState.created].destroyed,
    "shutdown must remove its native sprite and route canvas"
)
assert(h.viewport.removals == beforeDestroy + 7, "destroy removes its hover and gesture hooks")
assert(
    h.activeInterface.canvas.removals == canvasBeforeDestroy + 4 and not next(h.activeInterface.canvas.hooks),
    "destroy removes its native map-canvas gesture hooks"
)
assert(not next(h.viewport.hooks))
assert(
    not next(Event.Logic.listeners)
        and not next(Event.MiniMenuReady.listeners)
        and not next(Event.WindowSizeChanged.listeners)
        and not next(Event.WindowFocusChanged.listeners),
    "destroy removes only its event subscriptions"
)
local selectedBeforeShutdownInput = #h.selected
assert(
    staleHover(h.deadComponent, 1267, 500) == true
        and staleClick(h.deadComponent, 1492, 500) == true
        and staleWheel(h.deadComponent, -1) == true
        and #h.selected == selectedBeforeShutdownInput,
    "queued input after shutdown must leave the selected route untouched"
)
assert(h.request(1).entryCount == 1)
h.plugin:Destroy()
staleLogic()
staleMenu({ miniMenu = h.nativeMenu(1) })
assert(
    not h.viewport.hooks[h.hoverHook] and not h.viewport.hooks[h.repeatHook] and not h.viewport.hooks[h.leaveHook],
    "callbacks already queued during teardown must not rebind native hooks"
)

print("lifecycle passed")

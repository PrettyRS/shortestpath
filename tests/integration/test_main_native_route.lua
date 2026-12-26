package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
env.callbacks.onOrthenDevicesChanged(false)
env.callbacks.onMagicCarpetsChanged(false)
env:WarmPlanner()
env.callbacks.onLodestonesChanged(true)
env.callbacks.onSpellbookTeleportsChanged(true)
env.callbacks.onBoatTransportsChanged(true)
env.callbacks.onSpiritTreesChanged(true)
env.callbacks.onFairyRingsChanged(true)
env.player = env.coordinate(3200, 3200, 0)
env:SelectDestination(env.coordinate(2760, 3480, 0))
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
local selectedCamelotTeleport = false
for _, transition in pairs(env.mapTransitions) do
    if transition and transition.name == "Camelot Teleport" then
        selectedCamelotTeleport = true
        break
    end
end
assert(selectedCamelotTeleport, "selecting a route must refresh live spell availability before planning")
assert(
    env.instructionSpriteID == 1001 and env.instructionObjectID == nil,
    "native spell suggestions must retain their spellbook sprite"
)
env:ClearNativeRoute()
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.player = env.coordinate(100, 100, 0)
env:SelectDestination(env.coordinate(108, 100, 0))
assert(
    env.destinationArrow
        and env.destinationArrow.coordFine.x == 108 * 512 + 256
        and env.destinationArrow.coordFine.z == 100 * 512 + 256,
    "a native selection must immediately mark the destination tile centre"
)
assert(
    env.mapDestination and env.mapDestination.x == 108,
    "a native selection must immediately show a destination marker on the map"
)
local hintAddsBeforeMovement = env.hintAdds
env.eventCallbacks.routefinder_advance_route()
local initialCollisionQueries = env.collisionQueries
assert(
    env.mapRoute
        and env.mapRoute[1].x == 100
        and env.mapRoute[#env.mapRoute].x == 108
        and env.mapRoute[env.mapCursor].x == 100,
    "the map preview must receive the computed source-space walking route and its starting cursor"
)

env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 8, "eight crumbs should be drawn from 100 to 108")

env.drawn = {}
env.routeEnd = env.coordinate(102, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 6, "the server route destination should clear accepted crumbs")
assert(
    env.mapRoute[env.mapCursor].x == 102,
    "server-backed progress must trim the map preview to the remaining walking route"
)

env.drawn = {}
env.routeEnd = nil
env.player = env.coordinate(101, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 7, "walking away should restore crumbs")

env.drawn = {}
env.player = env.coordinate(104, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 4, "advancing along the route should remove traversed crumbs")

env.drawn = {}
env.player = env.coordinate(103, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 5, "moving backward should restore the remaining crumbs")
assert(env.collisionQueries == initialCollisionQueries, "ordinary movement must not recalculate the plotted route")
assert(env.hintAdds == hintAddsBeforeMovement, "ordinary movement must not replace an unchanged destination arrow")

local beforeDeviationQueries = env.collisionQueries
env.routeEnd = env.coordinate(103, 50, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.collisionQueries == beforeDeviationQueries,
    "an off-path server route destination must not recalculate before the player deviates"
)
env.routeEnd = nil

env.player = env.coordinate(103, 109, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.collisionQueries == beforeDeviationQueries,
    "remaining within RuneLite's ten-tile path radius must retain the route"
)

env.player = env.coordinate(103, 110, 0)
env.eventCallbacks.routefinder_update_route()
for _ = 1, 2 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(
    env.collisionQueries > beforeDeviationQueries,
    "deviating ten tiles from every route tile should recalculate the full route"
)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn == 10 and env.drawn[#env.drawn].x == 108 and env.drawn[#env.drawn].z == 100,
    "the recalculated route should run directly from the player's physical tile"
)

local afterDeviationQueries = env.collisionQueries
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.collisionQueries == afterDeviationQueries,
    "a stationary player must not repeatedly recalculate the replacement route"
)

env.player = env.coordinate(104, 109, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.collisionQueries == afterDeviationQueries,
    "following the recalculated route should only advance its breadcrumb cursor"
)

env.player = env.coordinate(500, 500, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(env.collisionQueries > initialCollisionQueries, "a teleport to a different chunk should recalculate the route")

env:ClearNativeRoute()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0)

env.player = env.coordinate(100, 100, 0)
env:SelectDestination(env.coordinate(300, 100, 0))
assert(env.calculationIndicatorActive, "starting a route should arm the delayed calculation indicator")
for _ = 1, 512 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(not env.calculationIndicatorActive, "finishing a route should clear the calculation indicator")
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 104, "breadcrumbs should stop at the 104-tile render radius")

env.player = env.coordinate(100, 100, 1)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "breadcrumbs from another floor must not render")

env.callbacks.onLodestonesChanged(true)
env.callbacks.onSpellbookTeleportsChanged(true)
env.callbacks.onBoatTransportsChanged(true)
env.callbacks.onSpiritTreesChanged(true)
env.callbacks.onFairyRingsChanged(true)
env:DefaultToggles(false)
env.player = env.coordinate(100, 100, 0)
env.collisionOpen = false
env.forcedOpenTiles["0:120:100"] = true
env:SelectDestination(env.coordinate(120, 100, 0))
env.eventCallbacks.routefinder_advance_route()
env.collisionOpen = true
for _ = 1, 8 do
    env.eventCallbacks.routefinder_advance_route()
end
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 20, "the automatic retry should complete without requiring a second map click")
env.forcedOpenTiles["0:120:100"] = nil

env:ClearNativeRoute()
env.collisionOpen = false
env:SelectDestination(env.coordinate(120, 100, 0))
env.eventCallbacks.routefinder_advance_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.failureMessages[#env.failureMessages] == "No walkable route could be found.",
    "a route failure should also appear over the player's tile"
)
local queriesAfterFailedRetry = env.collisionQueries
env.eventCallbacks.routefinder_advance_route()
assert(env.collisionQueries == queriesAfterFailedRetry, "an unreachable route must not retry indefinitely")
env.collisionOpen = true

env:ClearNativeRoute()
env.blockedTiles["0:104:100"] = true
env:SelectDestination(env.coordinate(104, 100, 0))
env.eventCallbacks.routefinder_advance_route()
assert(
    env.destinationArrow and env.destinationArrow.coordFine.x == 103 * 512 + 256,
    "a snapped destination must move the native arrow to the walkable tile"
)
assert(
    env.mapDestination and env.mapDestination.x == 103,
    "a snapped destination must move the world-map marker to the walkable tile"
)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn == 3 and env.drawn[#env.drawn].x == 103 and env.drawn[#env.drawn].z == 100,
    "the route should end at the adjusted map pin"
)

env:ClearNativeRoute()
env.blockedTiles["0:104:100"] = nil
env.player = env.coordinate(100, 100, 0)
env:SelectDestination(env.coordinate(110, 100, 0))
env.eventCallbacks.routefinder_advance_route()
local reachedBeforeArrival = env.destinationReachedCount
env.player = env.coordinate(107, 103, 0)
env.eventCallbacks.routefinder_update_route()
assert(
    env.destinationReachedCount == reachedBeforeArrival + 1,
    "clearing a reached destination should show the player a transient message"
)
assert(env.destinationArrow == nil, "arrival must remove the destination hint arrow")
assert(env.mapDestination == nil and env.mapRoute == nil, "arrival must remove the map marker and route")
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "entering the destination radius should clear the active route")
print("main native_route tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
env:DefaultToggles(false)
env:WarmPlanner()
env.player = env.coordinate(100, 100, 0)
env:SelectDestination(env.coordinate(109, 100, 0))

env:ClearNativeRoute()
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "Clear route must leave no active native path")
assert(env.destinationArrow == nil, "Clear route must remove the destination hint arrow")
assert(env.mapDestination == nil and env.mapRoute == nil, "Clear route must remove the map marker and route")

-- Replacing a pending search must draw only the newest destination.
env:SelectDestination(env.coordinate(300, 100, 0))
env:SelectDestination(env.coordinate(109, 100, 0))
assert(
    env.destinationArrow and env.destinationArrow.coordFine.x == 109 * 512 + 256,
    "replacing a pending search must immediately replace the destination arrow"
)
assert(
    env.mapDestination and env.mapDestination.x == 109,
    "replacing a pending search must immediately replace the world-map destination marker"
)
env:FinishNativeSearch()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 9 and env.drawn[#env.drawn].x == 109)

assert(env.shortestPath.StartFromPlayer(env.coordinate(105, 100, 0)))
env.eventCallbacks.routefinder_advance_route()
env:ClearNativeRoute()
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 5 and env.drawn[#env.drawn].x == 105, "clearing the native route must leave API paths intact")
assert(env.destinationArrow == nil, "an independent API path must not retain a cleared native destination arrow")
assert(
    env.mapDestination == nil and env.mapRoute == nil,
    "an independent API path must not retain a cleared native destination marker"
)
env.shortestPath.ClearPath()

env:SelectDestination(env.coordinate(110, 100, 0))
env:FinishNativeSearch()
env.player = env.coordinate(108, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "arrival must not restart the native route without another selection")
env.player = env.coordinate(100, 100, 0)
env:SelectDestination(env.coordinate(110, 100, 0))
env:FinishNativeSearch()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn == 10 and env.drawn[#env.drawn].x == 110,
    "selecting the same tile again after arrival should start a new native route"
)
env:ClearNativeRoute()
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "Clear route must not resume a previously selected tile")
env:SelectDestination(env.coordinate(110, 100, 0))
env:FinishNativeSearch()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn == 10 and env.drawn[#env.drawn].x == 110,
    "selecting the cleared tile again should start a new native route"
)
env:SelectDestination(env.coordinate(109, 100, 0))
env:FinishNativeSearch()
local isAvailable = Player.IsAvailable
Player.IsAvailable = function() return false end
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "logging out must discard the native-map route")
assert(env.destinationArrow == nil, "logout must remove the destination hint arrow")
assert(env.mapDestination == nil and env.mapRoute == nil, "logout must remove the map marker and route")
Player.IsAvailable = isAvailable
env.eventCallbacks.routefinder_advance_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "logging back in must not resume an old native destination")
assert(env.destinationArrow == nil, "login must not restore a discarded destination arrow")
assert(env.mapDestination == nil, "login must not restore a discarded map destination marker")
env:SelectDestination(env.coordinate(109, 100, 0))
env:FinishNativeSearch()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn == 9 and env.drawn[#env.drawn].x == 109,
    "a fresh native selection after login should resume route calculation"
)
assert(env.destinationArrow, "a fresh selection after login must create a destination arrow")
local worldIsAvailable = World.IsAvailable
World.IsAvailable = function() return false end
env.eventCallbacks.routefinder_advance_route()
assert(env.destinationArrow == nil, "world loading must remove a stale physical destination arrow")
assert(
    env.mapDestination and env.mapDestination.x == 109,
    "world loading must not discard the selected source-world map marker"
)
World.IsAvailable = worldIsAvailable
env.eventCallbacks.routefinder_update_route()
assert(
    env.destinationArrow and env.destinationArrow.coordFine.x == 109 * 512 + 256,
    "a confirmed destination must regain its arrow when the world becomes available"
)
print("main native_lifecycle tests passed")

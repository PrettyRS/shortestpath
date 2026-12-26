package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
env:DefaultToggles(false)
env:WarmPlanner()
env:SelectDestination(env.coordinate(115, 100, 0))
env:FinishNativeSearch()
assert(env.destinationArrow and env.mapDestination and env.mapRoute, "the route must be active before shutdown")

PluginShutdown()
assert(env.destinationArrow == nil, "shutdown must remove the destination hint arrow")
assert(env.mapDestination == nil and env.mapRoute == nil, "shutdown must remove the map marker and route")
assert(
    env.nativeMapDestroyed and env.nativeMapSelect == nil,
    "shutdown must destroy and release the native destination selector"
)
assert(env.eventCallbacks.routefinder_mount_settings == nil, "shutdown must unsubscribe native settings mounting")
assert(
    env.eventCallbacks.routefinder_item_inventory_added == nil
        and env.eventCallbacks.routefinder_item_inventory_updated == nil
        and env.eventCallbacks.routefinder_item_inventory_removed == nil,
    "shutdown must remove all item inventory subscriptions"
)
assert(
    env.eventCallbacks.shortestpath_world_map_clear_route == nil,
    "shutdown must unsubscribe the world-map button menu"
)
print("main lifecycle tests passed")

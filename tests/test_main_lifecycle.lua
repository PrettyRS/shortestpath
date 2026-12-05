package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/main_fixture").new()
env.mapViewport.IterateDynamicComponents = function(_, visit)
    env.mapTreeReads = env.mapTreeReads + 1
    visit({
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 1,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 220, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = true,
        spriteID = 400,
    }, false)
end
env.mapViewport.visibleGlobal = true
env.callbacks.onTrackFlashingPOIs()
local readsBeforeShutdown = env.mapTreeReads
env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 5000 })
assert(env.mapTreeReads == readsBeforeShutdown, "an armed probe must not inspect the map before its first shortcut")
env.eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8,
    modifiers = 3,
    isRepeat = false,
})
assert(env.mapTreeReads > readsBeforeShutdown, "the shortcut must capture a baseline before shutdown")
env.callbacks.onFindPOISprites()
assert(
    env.menuInspectionStatus:lower():find("armed", 1, true),
    "switching from a timed probe must arm direct mode without retaining sampling"
)
local readsBeforeDirectShutdown = env.mapTreeReads
env.eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8,
    modifiers = 3,
    isRepeat = false,
})
assert(
    env.mapTreeReads > readsBeforeDirectShutdown,
    "the direct shortcut must make a fresh native query after switching modes"
)
local statusBeforeShutdown, logsBeforeShutdown = env.menuInspectionStatus, #env.poiTrackingLogs

PluginShutdown()
assert(
    env.menuInspectionStatus == statusBeforeShutdown and #env.poiTrackingLogs == logsBeforeShutdown,
    "shutdown must discard a sampling probe without reporting another status or probe dump"
)
env.mapViewport.visibleGlobal = false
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
assert(
    env.eventCallbacks.shortestpath_inspect_world_map_menu == nil
        and env.eventCallbacks.shortestpath_inspect_world_map_key == nil
        and env.eventCallbacks.shortestpath_inspect_world_map_lifecycle == nil,
    "shutdown must unsubscribe map inspection inputs and lifecycle tracking"
)
print("main lifecycle tests passed")

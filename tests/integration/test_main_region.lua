package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
env.callbacks.onOrthenDevicesChanged(false)
env:WarmPlanner()
env.eventCallbacks.routefinder_update_route()
env.regionMode = true
env.regionOffsetX = 704
env.regionOffsetZ = 1792
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.player = env.coordinate(4446, 3393, 0)
env.regionSourceUnavailable = true
env.eventCallbacks.routefinder_update_route()
assert(
    env.playerMarker.x == 100 and env.playerMarker.z == 100,
    "an unresolved initial region mapping must preserve the last stable position"
)
local queriesBeforeSourceMapping = env.collisionQueries
env:SelectDestination(env.coordinate(3749, 1602, 0))
assert(
    env.mapDestination and env.mapDestination.x == 3749 and env.mapDestination.z == 1602,
    "picking a destination must immediately mark the map even before instance mapping is ready"
)
for _ = 1, 2 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(
    env.collisionQueries == queriesBeforeSourceMapping,
    "a selected destination should wait for its initial source-world mapping"
)
assert(
    env.destinationArrow == nil,
    "an unmapped regional destination must not place an arrow at source-world coordinates"
)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "an unmapped regional player position must not plot a route in physical space")
env.regionSourceUnavailable = false
env.eventCallbacks.routefinder_update_route()
assert(
    env.playerMarker.x == 3742 and env.playerMarker.z == 1601,
    "region player positions must use the copied zone's source-world coordinate"
)
-- The queued native selection must start when the source-world mapping resolves.
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(#env.debugMessages > 0, "the optional debug dependency should receive route instrumentation")
local foundOrthenState = false
for _, message in ipairs(env.debugMessages) do
    if
        message:find("Orthen devices: enabled=false", 1, true)
        and message:find("state=variables", 1, true)
        and message:find("Base Camp", 1, true)
        and message:find("Crypt", 1, true)
    then
        foundOrthenState = true
        break
    end
end
assert(foundOrthenState, "route debug output should expose Orthen toggle and unlock state")
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn > 0 and env.drawn[#env.drawn].x == 4453 and env.drawn[#env.drawn].z == 3394,
    "source-world routes must draw at their copied region coordinates"
)
assert(
    env.destinationArrow
        and env.destinationArrow.coordFine.x == 4453 * 512 + 256
        and env.destinationArrow.coordFine.z == 3394 * 512 + 256,
    "the destination arrow must target the copied region tile, not its source"
)
assert(
    env.mapDestination and env.mapDestination.x == 3749 and env.mapDestination.z == 1602,
    "the map marker must retain source coordinates when the physical arrow is region-mapped"
)
local hintAddsBeforeMappingGap = env.hintAdds
env.regionSourceUnavailable = true
env.eventCallbacks.routefinder_update_route()
assert(
    env.playerMarker.x == 3742 and env.playerMarker.z == 1601,
    "a transient region-source lookup gap must retain the confirmed source mapping"
)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    #env.drawn > 0 and env.drawn[#env.drawn].x == 4453 and env.drawn[#env.drawn].z == 3394,
    "source-world breadcrumbs must survive a transient region-source lookup gap"
)
assert(
    env.destinationArrow
        and env.destinationArrow.coordFine.x == 4453 * 512 + 256
        and env.hintAdds == hintAddsBeforeMappingGap,
    "a cached region mapping must retain the arrow without registering it again"
)
env.regionSourceUnavailable = false
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = false })
local messagesBeforeDisabledRoute = #env.debugMessages
env:ClearNativeRoute()
env:SelectDestination(env.coordinate(3748, 1602, 0))
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(
    #env.debugMessages == messagesBeforeDisabledRoute,
    "disabling the optional dependency should stop route instrumentation"
)
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = true })
env.regionSourceUnavailable = true
env:SelectDestination(env.coordinate(3800, 1600, 0))
assert(env.destinationArrow == nil, "an unconfirmed destination zone must not use a guessed instance offset")
assert(
    env.mapDestination and env.mapDestination.x == 3800,
    "an unconfirmed physical destination zone must not hide the selected map destination"
)
env.regionSourceUnavailable = false
env:ClearNativeRoute()
env.drawn = {}
env.regionMode = false
env.regionOffsetX = 0
env.regionOffsetZ = 0
print("main region tests passed")

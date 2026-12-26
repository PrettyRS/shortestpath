package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
assert(
    type(env.shortestPath.Start) == "function"
        and type(env.shortestPath.StartFromPlayer) == "function"
        and type(env.shortestPath.ClearPath) == "function",
    "the plugin should export its core-owned path lifecycle API"
)
assert(
    env.shortestPath.Step == nil and env.shortestPath.DrawPath == nil,
    "API consumers should not schedule path maths or drawing themselves"
)
assert(
    type(env.shortestPath.Events) == "table"
        and type(env.shortestPath.Events.DestinationReached.Subscribe) == "function",
    "the public API should expose route lifecycle events"
)
local startedEvents = {}
local readyEvents = {}
local reachedEvents = {}
local clearedEvents = {}
local function onRouteStarted(event) startedEvents[#startedEvents + 1] = event end
local function onRouteReady(event) readyEvents[#readyEvents + 1] = event end
local function onDestinationReached(event)
    reachedEvents[#reachedEvents + 1] = event
end
local function onRouteCleared(event) clearedEvents[#clearedEvents + 1] = event end
local startedAfterFailingListener = 0
local function failingRouteStartedListener()
    error("intentional lifecycle listener failure")
end
local function routeStartedAfterFailure()
    startedAfterFailingListener = startedAfterFailingListener + 1
end
assert(env.shortestPath.Events.RouteStarted.Subscribe(onRouteStarted))
assert(env.shortestPath.Events.RouteStarted.Subscribe(failingRouteStartedListener))
assert(env.shortestPath.Events.RouteStarted.Subscribe(routeStartedAfterFailure))
assert(env.shortestPath.Events.RouteReady.Subscribe(onRouteReady))
assert(env.shortestPath.Events.DestinationReached.Subscribe(onDestinationReached))
assert(env.shortestPath.Events.RouteCleared.Subscribe(onRouteCleared))
local invalidSubscription, invalidSubscriptionError = env.shortestPath.Events.RouteReady.Subscribe("not a callback")
assert(not invalidSubscription and invalidSubscriptionError, "event subscriptions should reject non-functions")
assert(env.callbacks.getUseOrthenDevices() == true, "Orthen devices should be enabled by default")
assert(env.callbacks.getUseMagicCarpets() == true, "magic carpets should be enabled by default")
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.callbacks.onOrthenDevicesChanged(false)
assert(env.persistentValues.useOrthenDevices == false, "the Orthen-device setting should persist")
env.callbacks.onMagicCarpetsChanged(false)
assert(env.persistentValues.useMagicCarpets == false, "the magic-carpet setting should persist")
local apiStarted, apiError = env.shortestPath.Start(env.coordinate(100, 100, 0), env.coordinate(103, 100, 0))
assert(apiStarted and not apiError)
assert(
    #startedEvents == 1
        and startedEvents[1].start.x == 100
        and startedEvents[1].destination.x == 103
        and startedAfterFailingListener == 1,
    "accepted API routes should emit RouteStarted"
)
for _ = 1, 1024 do
    env.eventCallbacks.routefinder_advance_route()
    env.drawn = {}
    env.eventCallbacks.routefinder_draw_breadcrumbs()
    if #env.drawn > 0 then break end
end
assert(#env.drawn == 3 and env.drawn[#env.drawn].x == 103, "the core should calculate and draw a submitted API route")
assert(
    #readyEvents == 1 and readyEvents[1].nodeCount == 4 and readyEvents[1].resolvedDestination.x == 103,
    "completed API calculations should emit RouteReady"
)
env.routeEnd = env.coordinate(102, 100, 0)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 1 and env.drawn[1].x == 103, "API paths should hide server-accepted route tiles")
env.routeEnd = nil
env.player = env.coordinate(103, 100, 0)
env.eventCallbacks.routefinder_update_route()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "arriving at an API destination should stop path drawing")
assert(
    #reachedEvents == 1 and reachedEvents[1].destination.x == 103 and reachedEvents[1].position.x == 103,
    "arrival should emit DestinationReached with route and player coordinates"
)

env.shortestPath.ClearPath()
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "API paths should be explicitly clearable")

env.callbacks.onLodestonesChanged(true)
env.callbacks.onSpellbookTeleportsChanged(true)
env.callbacks.onBoatTransportsChanged(true)
env.callbacks.onSpiritTreesChanged(true)
env.callbacks.onFairyRingsChanged(true)
env.player = env.coordinate(3213, 3376, 0)
assert(env.shortestPath.StartFromPlayer(env.coordinate(3230, 3220, 0)))
for _ = 1, 1024 do
    env.eventCallbacks.routefinder_advance_route()
    env.eventCallbacks.routefinder_update_route()
    if env.lodestoneInstruction then break end
end
assert(env.lodestoneInstruction == "Lumbridge", "completed API routes should drive anchored teleport instructions")
assert(
    env.instructionSpriteID == 1001 and env.instructionObjectID == nil,
    "API lodestone suggestions must retain the scanned Home Teleport icon"
)
env.shortestPath.ClearPath()
assert(env.lodestoneInstruction == nil, "clearing an API route should clear its teleport instruction")
assert(#clearedEvents == 1 and clearedEvents[1].reason == "cleared", "explicit API cleanup should emit RouteCleared")

env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.player = env.coordinate(100, 100, 0)
env.drawnOptions = {}
assert(env.shortestPath.Start(env.coordinate(100, 100, 0), env.coordinate(108, 100, 0), {
    colour = 0x123456FF,
    opacity = 0.5,
    scale = 1.5,
    heightOffset = 12,
    bounceHeight = 30,
    bounceDuration = 4,
    animated = false,
    ignoreDepth = true,
}))
for _ = 1, 256 do
    env.eventCallbacks.routefinder_advance_route()
    env.drawn = {}
    env.drawnOptions = {}
    env.eventCallbacks.routefinder_draw_breadcrumbs()
    if #env.drawn > 0 then break end
end
assert(
    #env.drawn == 8
        and env.drawnOptions[1].colour == 0x123456FF
        and env.drawnOptions[1].opacity == 0.5
        and env.drawnOptions[1].ignoreDepth == true
        and env.drawnOptions[1].scale == nil
        and env.drawnOptions[1].heightOffset == nil
        and env.drawnOptions[1].bounceHeight == nil
        and env.drawnOptions[1].bounceDuration == nil
        and env.drawnOptions[1].animated == nil,
    "the core renderer should apply API breadcrumb visual overrides"
)
env.shortestPath.ClearPath()
assert(env.shortestPath.Events.RouteStarted.Unsubscribe(onRouteStarted))
assert(env.shortestPath.Events.RouteStarted.Unsubscribe(failingRouteStartedListener))
assert(env.shortestPath.Events.RouteStarted.Unsubscribe(routeStartedAfterFailure))
assert(env.shortestPath.Events.RouteReady.Unsubscribe(onRouteReady))
assert(env.shortestPath.Events.DestinationReached.Unsubscribe(onDestinationReached))
assert(env.shortestPath.Events.RouteCleared.Unsubscribe(onRouteCleared))
assert(
    not env.shortestPath.Events.RouteCleared.Unsubscribe(onRouteCleared),
    "unsubscribing an absent lifecycle listener should be safe"
)
print("main api tests passed")

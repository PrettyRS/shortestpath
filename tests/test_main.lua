package.path = "./?.lua;./?/init.lua;" .. package.path

local callbacks
local debugMessages = {}
RouteDebug = {
    Log = function(_, message)
        debugMessages[#debugMessages + 1] = message
    end,
    Reset = function() end,
    Realtime = function() end,
    Recalculation = function() end,
}
local statuses = {}
local collisionQueries = 0
local collisionOpen = true
local playerMarker
local adjustedPin
local blockedTiles = {}
local forcedOpenTiles = {}
local lodestoneInstruction
local clearedPins = 0
local failureMessages = {}
local destinationReachedCount = 0
local mapRedraws = 0
local calculationIndicatorActive = false
local persistentValues = {
    showMapIcons = true,
    windowX = 77,
    windowY = 99,
    trackPlayer = true,
}
PersistentDB = {
    GetBool = function(_, key) return persistentValues[key] end,
    SetBool = function(_, key, value)
        persistentValues[key] = value
        return true
    end,
    GetInt = function(_, key) return persistentValues[key] end,
    SetInt = function(_, key, value)
        persistentValues[key] = value
        return true
    end,
}
package.loaded["src/ui"] = {
    new = function(value)
        callbacks = value
        return {
            Build = function() return true end,
            AdvanceLogicTick = function() end,
            SetStatus = function(_, status) statuses[#statuses + 1] = status end,
            ShowFailure = function(_, message)
                failureMessages[#failureMessages + 1] = message
            end,
            ShowDestinationReached = function()
                destinationReachedCount = destinationReachedCount + 1
            end,
            SetLodestoneInstruction = function(_, name)
                lodestoneInstruction = name
            end,
            SetTransportInstruction = function(_, name)
                lodestoneInstruction = name
            end,
            ClearLodestoneInstruction = function()
                lodestoneInstruction = nil
            end,
            SetPlayerPosition = function(_, coordinate)
                playerMarker = coordinate
            end,
            ClearPlayerPosition = function() playerMarker = nil end,
            SetPathCalculationActive = function(_, active)
                calculationIndicatorActive = active
            end,
            ClearPin = function() clearedPins = clearedPins + 1 end,
            SetDestination = function(_, coordinate, adjusted)
                adjustedPin = {
                    x = coordinate.x,
                    z = coordinate.z,
                    level = coordinate.level,
                    adjusted = adjusted,
                }
            end,
            RedrawMap = function() mapRedraws = mapRedraws + 1 end,
            Destroy = function() end,
        }
    end,
}
package.loaded["src/collision"] = {
    HasMapSquare = function() return true end,
    CanStep = function() return true end,
    NeighborMask = function(x, z, level)
        collisionQueries = collisionQueries + 1
        local tileKey = level .. ":" .. x .. ":" .. z
        if blockedTiles[tileKey] then return 0 end
        if forcedOpenTiles[tileKey] then return 0xFF end
        return collisionOpen and 0xFF or 0
    end,
}

local function coordinate(x, z, level)
    return {
        x = x,
        z = z,
        level = level,
        ToPacked = function(self)
            return self.level * 200000000 + self.x * 16384 + self.z
        end,
    }
end

CoordGrid = {
    new = function(level, mapSquareX, mapSquareZ, localX, localZ)
        local value = coordinate(mapSquareX * 64 + localX, mapSquareZ * 64 + localZ, level)
        value.mapSquareX, value.mapSquareZ = mapSquareX, mapSquareZ
        value.localX, value.localZ = localX, localZ
        return value
    end,
}

local player = coordinate(100, 100, 0)
local routeEnd = nil
local characterName = "Character A"
Player = {
    IsAvailable = function() return true end,
    GetEntity = function()
        return {
            coordGrid = player,
            routeEnd = routeEnd,
            isValid = true,
            displayName = characterName,
        }
    end,
}

local regionMode = false
local regionOffsetX = 0
local regionOffsetZ = 0
local regionSourceUnavailable = false
World = {
    IsAvailable = function() return true end,
    IsRegion = function() return regionMode end,
    GetRegionSourceForCoordGrid = function(coord)
        if not regionMode or regionSourceUnavailable then return nil end
        local sourceX = coord.x - regionOffsetX
        local sourceZ = coord.z - regionOffsetZ
        return coordinate(sourceX - sourceX % 8, sourceZ - sourceZ % 8, coord.level)
    end,
}

local eventCallbacks = {}
local function eventType()
    return {
        Subscribe = function(name, callback) eventCallbacks[name] = callback end,
        Unsubscribe = function(name) eventCallbacks[name] = nil end,
    }
end
Event = {
    Logic = eventType(),
    ServerLogic = eventType(),
    Draw = eventType(),
}

id = {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER =
            "component:magic-abilities",
    },
}
var = {
    VarPlayer = {
        THAS_TELEPORT_HUBS_VAR1 = { value = (1 << 28) - 1 },
        THAS_TELEPORT_HUBS_VAR2 = { value = 1 },
        PLAYER_FORT_LODESTONE = { value = 1 },
        arch_research_orthen_portals_1_completed = { value = 1 },
        arch_research_orthen_portals_2_completed = { value = 1 },
        arch_research_orthen_portals_3_completed = { value = 1 },
    },
}
config = {
    Quest = {
        {
            name = "The Fremennik Trials",
            hasFinishedQuest = true,
        },
    },
}
ui = {
    Interfaces = {
        GetComponent = function(_, componentID)
            if componentID == "component:magic-abilities" then
                return {
                    IterateDynamicComponents = function(_, callback)
                        for _, name in ipairs({
                            "Camelot Teleport",
                            "Kandarin monastery Teleport",
                        }) do
                            callback({
                                rgba = 0xFFFFFFFF,
                                opConfig = {
                                    opBaseName = name,
                                    GetOpName = function(_, index)
                                        return index == 0 and "Cast" or ""
                                    end,
                                },
                            }, false)
                        end
                    end,
                }
            end
            return nil
        end,
    },
}

local drawn = {}
local drawnOptions = {}
package.loaded["src/breadcrumb"] = {
    BeginFrame = function() end,
    Reset = function() end,
    Draw = function(options)
        drawn[#drawn + 1] = options.coordGrid
        drawnOptions[#drawnOptions + 1] = options
    end,
}

local shortestPath = dofile("main.lua")
assert(type(shortestPath.Start) == "function"
    and type(shortestPath.StartFromPlayer) == "function"
    and type(shortestPath.ClearPath) == "function",
    "the plugin should export its core-owned path lifecycle API")
assert(shortestPath.Step == nil and shortestPath.DrawPath == nil,
    "API consumers should not schedule path maths or drawing themselves")
assert(type(shortestPath.Events) == "table"
    and type(shortestPath.Events.DestinationReached.Subscribe) == "function",
    "the public API should expose route lifecycle events")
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
assert(shortestPath.Events.RouteStarted.Subscribe(onRouteStarted))
assert(shortestPath.Events.RouteStarted.Subscribe(failingRouteStartedListener))
assert(shortestPath.Events.RouteStarted.Subscribe(routeStartedAfterFailure))
assert(shortestPath.Events.RouteReady.Subscribe(onRouteReady))
assert(shortestPath.Events.DestinationReached.Subscribe(onDestinationReached))
assert(shortestPath.Events.RouteCleared.Subscribe(onRouteCleared))
local invalidSubscription, invalidSubscriptionError =
    shortestPath.Events.RouteReady.Subscribe("not a callback")
assert(not invalidSubscription and invalidSubscriptionError,
    "event subscriptions should reject non-functions")
assert(callbacks.getShowMapIcons() == true,
    "the map-icon setting should load from persistent storage")
assert(callbacks.getUseOrthenDevices() == true,
    "Orthen devices should be enabled by default")
assert(callbacks.getUseMagicCarpets() == true,
    "magic carpets should be enabled by default")
assert(callbacks.getTrackPlayer() == true,
    "the player-tracking setting should load from persistent storage")
callbacks.onTrackPlayerChanged(false)
assert(persistentValues.trackPlayer == false,
    "the player-tracking setting should persist when changed")
assert(callbacks.getWindowPosition().x == 77
    and callbacks.getWindowPosition().y == 99,
    "the saved window position should load from persistent storage")
callbacks.onWindowPositionChanged(222, 333)
assert(persistentValues.windowX == 222 and persistentValues.windowY == 333,
    "window position changes should persist across restarts")
callbacks.onShowMapIconsChanged(false)
assert(persistentValues.showMapIcons == false,
    "the map-icon setting should persist when changed")
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
callbacks.onOrthenDevicesChanged(false)
assert(persistentValues.useOrthenDevices == false,
    "the Orthen-device setting should persist")
callbacks.onMagicCarpetsChanged(false)
assert(persistentValues.useMagicCarpets == false,
    "the magic-carpet setting should persist")
local apiStarted, apiError = shortestPath.Start(
    coordinate(100, 100, 0),
    coordinate(103, 100, 0)
)
assert(apiStarted and not apiError)
assert(#startedEvents == 1
    and startedEvents[1].start.x == 100
    and startedEvents[1].destination.x == 103
    and startedAfterFailingListener == 1,
    "accepted API routes should emit RouteStarted")
for _ = 1, 1024 do
    eventCallbacks.routefinder_advance_route()
    drawn = {}
    eventCallbacks.routefinder_draw_breadcrumbs()
    if #drawn > 0 then break end
end
assert(#drawn == 3 and drawn[#drawn].x == 103,
    "the core should calculate and draw a submitted API route")
assert(#readyEvents == 1
    and readyEvents[1].nodeCount == 4
    and readyEvents[1].resolvedDestination.x == 103,
    "completed API calculations should emit RouteReady")
routeEnd = coordinate(102, 100, 0)
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 1
    and drawn[1].x == 103,
    "API paths should hide server-accepted route tiles")
routeEnd = nil
player = coordinate(103, 100, 0)
eventCallbacks.routefinder_update_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0,
    "arriving at an API destination should stop path drawing")
assert(#reachedEvents == 1
    and reachedEvents[1].destination.x == 103
    and reachedEvents[1].position.x == 103,
    "arrival should emit DestinationReached with route and player coordinates")

shortestPath.ClearPath()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "API paths should be explicitly clearable")

callbacks.onLodestonesChanged(true)
callbacks.onSpellbookTeleportsChanged(true)
callbacks.onBoatTransportsChanged(true)
callbacks.onSpiritTreesChanged(true)
callbacks.onFairyRingsChanged(true)
player = coordinate(3213, 3376, 0)
assert(shortestPath.StartFromPlayer(coordinate(3230, 3220, 0)))
for _ = 1, 1024 do
    eventCallbacks.routefinder_advance_route()
    eventCallbacks.routefinder_update_route()
    if lodestoneInstruction then break end
end
assert(lodestoneInstruction == "Lumbridge",
    "completed API routes should drive anchored teleport instructions")
shortestPath.ClearPath()
assert(lodestoneInstruction == nil,
    "clearing an API route should clear its teleport instruction")
assert(#clearedEvents == 1 and clearedEvents[1].reason == "cleared",
    "explicit API cleanup should emit RouteCleared")

callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(100, 100, 0)
drawnOptions = {}
assert(shortestPath.Start(
    coordinate(100, 100, 0),
    coordinate(108, 100, 0),
    {
        colour = 0x123456FF,
        opacity = 0.5,
        scale = 1.5,
        heightOffset = 12,
        bounceHeight = 30,
        bounceDuration = 4,
        animated = false,
        ignoreDepth = true,
    }
))
for _ = 1, 256 do
    eventCallbacks.routefinder_advance_route()
    drawn = {}
    drawnOptions = {}
    eventCallbacks.routefinder_draw_breadcrumbs()
    if #drawn > 0 then break end
end
assert(#drawn == 8
    and drawnOptions[1].colour == 0x123456FF
    and drawnOptions[1].opacity == 0.5
    and drawnOptions[1].ignoreDepth == true
    and drawnOptions[1].scale == nil
    and drawnOptions[1].heightOffset == nil
    and drawnOptions[1].bounceHeight == nil
    and drawnOptions[1].bounceDuration == nil
    and drawnOptions[1].animated == nil,
    "the core renderer should apply API breadcrumb visual overrides")
shortestPath.ClearPath()
assert(shortestPath.Events.RouteStarted.Unsubscribe(onRouteStarted))
assert(shortestPath.Events.RouteStarted.Unsubscribe(failingRouteStartedListener))
assert(shortestPath.Events.RouteStarted.Unsubscribe(routeStartedAfterFailure))
assert(shortestPath.Events.RouteReady.Unsubscribe(onRouteReady))
assert(shortestPath.Events.DestinationReached.Unsubscribe(onDestinationReached))
assert(shortestPath.Events.RouteCleared.Unsubscribe(onRouteCleared))
assert(not shortestPath.Events.RouteCleared.Unsubscribe(onRouteCleared),
    "unsubscribing an absent lifecycle listener should be safe")

callbacks.onMinimumTeleportDistanceChanged(1000)
assert(persistentValues.minimumTeleportDistance == 250,
    "the minimum teleport distance should be capped at 250 tiles")
callbacks.onMinimumTeleportDistanceChanged(100)
assert(persistentValues.minimumTeleportDistance == 100,
    "the minimum teleport distance should persist when changed")
callbacks.onMinimumTeleportDistanceChanged(0)
callbacks.onCharterShipsChanged(true)
assert(persistentValues.useCharterShips == true,
    "the charter-ship setting should persist when changed")
callbacks.onCharterShipsChanged(false)
callbacks.onFairyRingsChanged(false)
assert(persistentValues.useFairyRings == false,
    "the fairy-ring setting should persist when changed")
callbacks.onFairyRingsChanged(true)
eventCallbacks.routefinder_build_ui()
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 100 and playerMarker.z == 100 and playerMarker.level == 0,
    "the map marker should update even when no route is active")

regionMode = true
regionOffsetX = 704
regionOffsetZ = 1792
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(4446, 3393, 0)
regionSourceUnavailable = true
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 100 and playerMarker.z == 100,
    "an unresolved initial region mapping must preserve the last stable position")
regionSourceUnavailable = false
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 3742 and playerMarker.z == 1601,
    "region player positions must use the copied zone's source-world coordinate")
callbacks.onSelect(coordinate(3749, 1602, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(#debugMessages > 0,
    "the optional debug dependency should receive route instrumentation")
local foundOrthenState = false
for _, message in ipairs(debugMessages) do
    if message:find("Orthen devices: enabled=false", 1, true)
        and message:find("state=variables", 1, true)
        and message:find("Base Camp", 1, true)
        and message:find("Crypt", 1, true) then
        foundOrthenState = true
        break
    end
end
assert(foundOrthenState,
    "route debug output should expose Orthen toggle and unlock state")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn > 0
    and drawn[#drawn].x == 4453 and drawn[#drawn].z == 3394,
    "source-world routes must draw at their copied region coordinates")
regionSourceUnavailable = true
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 3742 and playerMarker.z == 1601,
    "a transient region-source lookup gap must retain the confirmed source mapping")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn > 0 and drawn[#drawn].x == 4453 and drawn[#drawn].z == 3394,
    "source-world breadcrumbs must survive a transient region-source lookup gap")
regionSourceUnavailable = false
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = false })
local messagesBeforeDisabledRoute = #debugMessages
callbacks.onClear()
callbacks.onSelect(coordinate(3748, 1602, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(#debugMessages == messagesBeforeDisabledRoute,
    "disabling the optional dependency should stop route instrumentation")
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = true })
callbacks.onClear()
drawn = {}
regionMode = false
regionOffsetX = 0
regionOffsetZ = 0

callbacks.onLodestonesChanged(true)
callbacks.onSpellbookTeleportsChanged(true)
callbacks.onBoatTransportsChanged(true)
callbacks.onSpiritTreesChanged(true)
callbacks.onFairyRingsChanged(true)
player = coordinate(3200, 3200, 0)
callbacks.onSelect(coordinate(2760, 3480, 0))
assert(statuses[#statuses] == "Calculating route via Camelot Teleport...",
    "selecting a route must refresh live spell availability before planning")
callbacks.onClear()
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(100, 100, 0)
callbacks.onSelect(coordinate(108, 100, 0))
eventCallbacks.routefinder_advance_route()
local initialCollisionQueries = collisionQueries
assert(mapRedraws > 0, "a completed route should redraw the world-map path")

eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 8, "eight crumbs should be drawn from 100 to 108")

drawn = {}
routeEnd = coordinate(102, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 6, "the server route destination should clear accepted crumbs")

drawn = {}
routeEnd = nil
player = coordinate(101, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 7, "walking away should restore crumbs")

drawn = {}
player = coordinate(104, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 4, "advancing along the route should remove traversed crumbs")

drawn = {}
player = coordinate(103, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 5, "moving backward should restore the remaining crumbs")
assert(collisionQueries == initialCollisionQueries,
    "ordinary movement must not recalculate the plotted route")

local beforeDeviationQueries = collisionQueries
routeEnd = coordinate(103, 50, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == beforeDeviationQueries,
    "an off-path server route destination must not recalculate before the player deviates")
routeEnd = nil

player = coordinate(103, 109, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == beforeDeviationQueries,
    "remaining within RuneLite's ten-tile path radius must retain the route")

player = coordinate(103, 110, 0)
eventCallbacks.routefinder_update_route()
for _ = 1, 2 do eventCallbacks.routefinder_advance_route() end
assert(collisionQueries > beforeDeviationQueries,
    "deviating ten tiles from every route tile should recalculate the full route")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 10 and drawn[#drawn].x == 108 and drawn[#drawn].z == 100,
    "the recalculated route should run directly from the player's physical tile")

local afterDeviationQueries = collisionQueries
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == afterDeviationQueries,
    "a stationary player must not repeatedly recalculate the replacement route")

player = coordinate(104, 109, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == afterDeviationQueries,
    "following the recalculated route should only advance its breadcrumb cursor")

player = coordinate(500, 500, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries > initialCollisionQueries,
    "a teleport to a different chunk should recalculate the route")

callbacks.onClear()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0)

player = coordinate(100, 100, 0)
callbacks.onSelect(coordinate(300, 100, 0))
assert(calculationIndicatorActive,
    "starting a route should arm the delayed calculation indicator")
for _ = 1, 512 do eventCallbacks.routefinder_advance_route() end
assert(not calculationIndicatorActive,
    "finishing a route should clear the calculation indicator")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 104, "breadcrumbs should stop at the 104-tile render radius")

player = coordinate(100, 100, 1)
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "breadcrumbs from another floor must not render")

callbacks.onLodestonesChanged(true)
callbacks.onSpellbookTeleportsChanged(true)
callbacks.onBoatTransportsChanged(true)
callbacks.onSpiritTreesChanged(true)
callbacks.onFairyRingsChanged(true)
player = coordinate(3213, 3376, 0)
callbacks.onSelect(coordinate(3230, 3220, 0))
for _ = 1, 3 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == "Lumbridge",
    "the tile overlay should identify the lodestone to use")
assert(not statuses[#statuses]:find("Use the", 1, true),
    "the map status should no longer contain the lodestone instruction")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "remote post-teleport breadcrumbs must remain outside the local radius")

local beforeLodestoneLandingQueries = collisionQueries
player = coordinate(3232, 3221, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == beforeLodestoneLandingQueries,
    "arriving within range must clear without recalculating the route")
assert(lodestoneInstruction == nil,
    "the lodestone overlay should clear after landing")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "arrival within three tiles should remove remaining breadcrumbs")

callbacks.onClear()
player = coordinate(3104, 3298, 0)
callbacks.onSelect(coordinate(2580, 3853, 0))
for _ = 1, 512 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == "Fremennik Province",
    "a chained boat route should first instruct the remote lodestone teleport")
player = coordinate(2711, 3677, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction == nil,
    "the boat interaction should remain hidden while the dock is far away")
player = coordinate(2636, 3693, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction == nil,
    "the boat interaction should remain hidden seven tiles from the NPC")
player = coordinate(2635, 3693, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction == "Travel with the Sailor to Miscellania",
    "the boat interaction should appear within six tiles of the NPC")

callbacks.onClear()
local originalQuests = config.Quest
config.Quest = {
    { name = "Tree Gnome Village", hasStartedQuest = true,
        hasFinishedQuest = true },
    { name = "The Path of Glouphrie", hasStartedQuest = true,
        hasFinishedQuest = true },
    { name = "A Fairy Tale III - Battle at Ork's Rift",
        hasStartedQuest = true, hasFinishedQuest = true },
}
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(true)
player = coordinate(2730, 3351, 0)
callbacks.onSelect(coordinate(2705, 3576, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == nil,
    "the fairy-ring interaction should remain hidden ten tiles from the ring")
player = coordinate(2734, 3351, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction
        == "Use fairy ring CJR to travel to Sinclair Mansion east",
    "the fairy-ring interaction should appear within six tiles of the ring")

callbacks.onClear()
callbacks.onFairyRingsChanged(false)
callbacks.onSpiritTreesChanged(true)
player = coordinate(3185, 3511, 0)
callbacks.onSelect(coordinate(2542, 3169, 0))
assert(statuses[#statuses]:find("Grand Exchange to Tree Gnome Village", 1, true),
    "the spirit-tree proximity regression must select the intended transition: "
        .. tostring(statuses[#statuses]))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
player = coordinate(3192, 3511, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction == nil,
    "the spirit-tree interaction should remain hidden seven tiles from the tree")
player = coordinate(3191, 3511, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction
        == "Travel through the spirit tree to Tree Gnome Village",
    "the spirit-tree interaction should appear within six tiles of the tree")

callbacks.onClear()
config.Quest = originalQuests
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(100, 100, 0)
collisionOpen = false
forcedOpenTiles["0:120:100"] = true
callbacks.onSelect(coordinate(120, 100, 0))
eventCallbacks.routefinder_advance_route()
assert(statuses[#statuses] == "Retrying route with warmed collision data...",
    "a transient exhausted search should automatically retry once")
collisionOpen = true
for _ = 1, 8 do eventCallbacks.routefinder_advance_route() end
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 20,
    "the automatic retry should complete without requiring a second map click")
forcedOpenTiles["0:120:100"] = nil

callbacks.onClear()
collisionOpen = false
callbacks.onSelect(coordinate(120, 100, 0))
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_advance_route()
assert(statuses[#statuses] == "No walkable route could be found.",
    "a genuinely exhausted search should report failure after one retry")
assert(failureMessages[#failureMessages] == "No walkable route could be found.",
    "a route failure should also appear over the player's tile")
local queriesAfterFailedRetry = collisionQueries
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == queriesAfterFailedRetry,
    "an unreachable route must not retry indefinitely")
collisionOpen = true

callbacks.onClear()
blockedTiles["0:104:100"] = true
adjustedPin = nil
callbacks.onSelect(coordinate(104, 100, 0))
eventCallbacks.routefinder_advance_route()
assert(adjustedPin and adjustedPin.adjusted
    and adjustedPin.x == 103 and adjustedPin.z == 100 and adjustedPin.level == 0,
    "a blocked destination should move to the closest cardinal walkable tile")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 3 and drawn[#drawn].x == 103 and drawn[#drawn].z == 100,
    "the route should end at the adjusted map pin")

callbacks.onClear()
blockedTiles["0:104:100"] = nil
player = coordinate(100, 100, 0)
callbacks.onSelect(coordinate(110, 100, 0))
eventCallbacks.routefinder_advance_route()
local clearedBeforeArrival = clearedPins
local reachedBeforeArrival = destinationReachedCount
player = coordinate(107, 103, 0)
eventCallbacks.routefinder_update_route()
assert(clearedPins == clearedBeforeArrival + 1,
    "entering the three-tile destination radius should clear the map pin")
assert(destinationReachedCount == reachedBeforeArrival + 1,
    "clearing a reached destination should show the player a transient message")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0,
    "entering the destination radius should clear the active route")

callbacks.onClear()
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(3437, 3458, 0)
callbacks.onSelect(coordinate(3431, 3328, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == nil,
    "the swamp-gate Quick travel instruction should remain hidden seven tiles away")
player = coordinate(3438, 3458, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction
        == "Right-click the swamp gate and choose Quick travel",
    "the swamp-gate Quick travel instruction should appear within six tiles")

print("main lifecycle tests passed")

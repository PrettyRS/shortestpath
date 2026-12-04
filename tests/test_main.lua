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
local mountedSettingsParents = {}
local collisionQueries = 0
local collisionOpen = true
local playerMarker
local blockedTiles = {}
local forcedOpenTiles = {}
local lodestoneInstruction
local instructionObjectID, instructionSpriteID
local failureMessages = {}
local destinationReachedCount = 0
local calculationIndicatorActive = false
local menuInspectionStatus
local menuInspectionLogs = {}
local poiTrackingLogs = {}
local mapTreeReads = 0
local mapViewportQueries = 0
local mapViewport
local selectorDiagnosticRequests = {}
log = function(message)
    if message:find("[ShortestPath map inspect] ", 1, true) then
        menuInspectionLogs[#menuInspectionLogs + 1] = message
    end
    if message:lower():find("poi", 1, true) then
        poiTrackingLogs[#poiTrackingLogs + 1] = message
    end
end
Mouse = { GetPosition = function() return nil end }
local persistentValues = {
    mapDiagnosticLandmarks = false,
    mapDiagnosticMenu = true,
    mapDiagnosticTrace = "invalid",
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
    GetStructuredData = function(_, key) return persistentValues[key] end,
    SetStructuredData = function(_, key, value) persistentValues[key] = value; return true end,
}
package.loaded["src/ui"] = {
    new = function(value)
        callbacks = value
        return {
            MountSettings = function(_, parent)
                mountedSettingsParents[#mountedSettingsParents + 1] = parent
            end,
            AdvanceLogicTick = function() end,
            RefreshItemTeleportSettings = function() end,
            ShowFailure = function(_, message)
                failureMessages[#failureMessages + 1] = message
            end,
            ShowDestinationReached = function()
                destinationReachedCount = destinationReachedCount + 1
            end,
            SetLodestoneInstruction = function(_, name, spriteID)
                lodestoneInstruction = name
                instructionObjectID, instructionSpriteID = nil, spriteID
            end,
            SetTransportInstruction = function(_, name, objectID, spriteID)
                lodestoneInstruction = name
                instructionObjectID, instructionSpriteID = objectID, spriteID
            end,
            ClearLodestoneInstruction = function()
                lodestoneInstruction = nil
                instructionObjectID, instructionSpriteID = nil, nil
            end,
            SetPlayerPosition = function(_, coordinate)
                playerMarker = coordinate
            end,
            ClearPlayerPosition = function() playerMarker = nil end,
            SetPathCalculationActive = function(_, active)
                calculationIndicatorActive = active
            end,
            SetMenuInspectionStatus = function(_, text) menuInspectionStatus = text end,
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
        mapSquareX = x // 64,
        mapSquareZ = z // 64,
        localX = x % 64,
        localZ = z % 64,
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

CoordFine = {
    new = function(level, x, y, z)
        return { level = level, x = x, y = y, z = z }
    end,
}
local destinationArrow
local hintAdds = 0
local mapDestination, mapRoute, mapTransitions, mapCursor
HintList = {
    AddArrow = function(args)
        hintAdds = hintAdds + 1
        destinationArrow = args
        return true
    end,
    RemoveArrow = function(name)
        assert(destinationArrow and destinationArrow.name == name,
            "only the registered destination arrow may be removed")
        destinationArrow = nil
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
    MiniMenuOpened = eventType(),
    MiniMenuReady = eventType(),
    KeyDown = eventType(),
    SettingsLayerReady = eventType(),
    InventoryAdded = eventType(),
    InventoryUpdated = eventType(),
    InventoryRemoved = eventType(),
}
GameKey = { F8 = 8 }
ModifierKey = { CONTROL = 2, SHIFT = 1 }

id = {
    Component = setmetatable({
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = 1,
        WORLDMAP_V2__GAME_WORLD = 1421 << 16,
    }, {
        __pairs = function()
            return next, {
                [1] = "TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER",
                [1421 << 16] = "WORLDMAP_V2__GAME_WORLD",
            }, nil
        end,
    }),
}
id.VarClient = {}
id.VarPlayer = {}
id.Interface = {}
var = {
    VarClient = { WORLDMAP_ZOOM = { value = 100 } },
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
    ComponentType = {
        SPRITE = 1, LABEL = 2, LAYER = 3, PANEL = 4,
        GRID = 5, PAGED_LAYER = 6, PAGED_CAROUSEL = 7, GROUP_BOX = 8,
    },
    Interfaces = {
        GetComponent = function(_, componentID)
            if componentID == id.Component.WORLDMAP_V2__GAME_WORLD then
                mapViewportQueries = mapViewportQueries + 1
                return mapViewport
            end
            if componentID == id.Component.TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER then
                return {
                    IterateDynamicComponents = function(_, callback)
                        for _, name in ipairs({
                            "Camelot Teleport",
                            "Kandarin monastery Teleport",
                            "Home Teleport",
                        }) do
                            callback({
                                rgba = 0xFFFFFFFF,
                                spriteID = 1001,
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
mapViewport = {
    interfaceID = 1421, staticID = 0, categoryID = -1, dynamicID = -1,
    type = ui.ComponentType.LAYER, xyGlobal = { x = 0, y = 32 },
    width = 3440, height = 1408, visibleGlobal = false,
    IterateStaticComponents = function() end,
    IterateDynamicComponents = function() end,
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

local nativeMapSelect
local nativeMapDestroyed = false
package.loaded["src/world_map"] = {
    new = function(onDestination)
        nativeMapSelect = onDestination
        return {
            GetDiagnostic = function(_, includeStatus, includeTrace)
                selectorDiagnosticRequests[#selectorDiagnosticRequests + 1] = { includeStatus, includeTrace }
                local lines = {}
                if includeStatus then lines[#lines + 1] = "fixture selector" end
                if includeTrace then lines[#lines + 1] = "trace fixture" end
                return table.concat(lines, "\n")
            end,
            SetPath = function(_, coordinate, route, transitions, cursor)
                mapDestination, mapRoute, mapTransitions, mapCursor = coordinate, route, transitions, cursor
            end,
            Destroy = function()
                nativeMapDestroyed = true
                nativeMapSelect = nil
                mapDestination, mapRoute = nil, nil
            end,
        }
    end,
}

local shortestPath = dofile("main.lua")
assert(callbacks.getMapDiagnosticFilter("mapDiagnosticLandmarks") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticMenu") == true,
    "stored diagnostic choices must override defaults, including an explicitly disabled landmark filter")
assert(callbacks.getMapDiagnosticFilter("mapDiagnosticComponents") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticVariables") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticProjection") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticTrace") == false,
    "missing or invalid diagnostic preferences must use quiet category defaults")

local function selectDestination(target)
    assert(nativeMapSelect, "native selection must be available")
    nativeMapSelect(target)
end

local function worldMapButtonMenu()
    local menu = {
        entries = { { fullText = "Cancel" }, { fullText = "World Map" } },
        entryCount = 2,
    }
    function menu:Add(label, callback, ...)
        self.entryCount = self.entryCount + 1
        self.entries[self.entryCount] = { fullText = label, callback = callback, args = { ... } }
    end
    function menu:Swap(first, second)
        self.entries[first], self.entries[second] = self.entries[second], self.entries[first]
    end
    eventCallbacks.shortestpath_world_map_clear_route({ miniMenu = menu })
    return menu
end

local function clearNativeRouteViaMapButton()
    local menu = worldMapButtonMenu()
    assert(menu.entries[2].fullText == "Clear Shortest Path route",
        "the world-map button should offer to clear the active route")
    menu.entries[2].callback(table.unpack(menu.entries[2].args))
end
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
assert(callbacks.getUseOrthenDevices() == true,
    "Orthen devices should be enabled by default")
assert(callbacks.getUseMagicCarpets() == true,
    "magic carpets should be enabled by default")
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
assert(instructionSpriteID == 1001 and instructionObjectID == nil,
    "API lodestone suggestions must retain the scanned Home Teleport icon")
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
local firstSettingsParent = { width = 420, height = 300 }
local secondSettingsParent = { width = 380, height = 250 }
assert(eventCallbacks.routefinder_mount_content == nil,
    "native content mounting must not be subscribed")
eventCallbacks.routefinder_mount_settings({ component = firstSettingsParent })
eventCallbacks.routefinder_mount_settings({ component = secondSettingsParent })
assert(#mountedSettingsParents == 2
    and mountedSettingsParents[1] == firstSettingsParent
    and mountedSettingsParents[2] == secondSettingsParent,
    "opening settings again must mount on the newly supplied native parent")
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
local queriesBeforeSourceMapping = collisionQueries
selectDestination(coordinate(3749, 1602, 0))
assert(mapDestination and mapDestination.x == 3749
    and mapDestination.z == 1602,
    "picking a destination must immediately mark the map even before instance mapping is ready")
for _ = 1, 2 do eventCallbacks.routefinder_advance_route() end
assert(collisionQueries == queriesBeforeSourceMapping,
    "a selected destination should wait for its initial source-world mapping")
assert(destinationArrow == nil,
    "an unmapped regional destination must not place an arrow at source-world coordinates")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0,
    "an unmapped regional player position must not plot a route in physical space")
regionSourceUnavailable = false
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 3742 and playerMarker.z == 1601,
    "region player positions must use the copied zone's source-world coordinate")
-- The queued native selection must start when the source-world mapping resolves.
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
assert(destinationArrow and destinationArrow.coordFine.x == 4453 * 512 + 256
    and destinationArrow.coordFine.z == 3394 * 512 + 256,
    "the destination arrow must target the copied region tile, not its source")
assert(mapDestination and mapDestination.x == 3749
    and mapDestination.z == 1602,
    "the map marker must retain source coordinates when the physical arrow is region-mapped")
local hintAddsBeforeMappingGap = hintAdds
regionSourceUnavailable = true
eventCallbacks.routefinder_update_route()
assert(playerMarker.x == 3742 and playerMarker.z == 1601,
    "a transient region-source lookup gap must retain the confirmed source mapping")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn > 0 and drawn[#drawn].x == 4453 and drawn[#drawn].z == 3394,
    "source-world breadcrumbs must survive a transient region-source lookup gap")
assert(destinationArrow and destinationArrow.coordFine.x == 4453 * 512 + 256
    and hintAdds == hintAddsBeforeMappingGap,
    "a cached region mapping must retain the arrow without registering it again")
regionSourceUnavailable = false
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = false })
local messagesBeforeDisabledRoute = #debugMessages
clearNativeRouteViaMapButton()
selectDestination(coordinate(3748, 1602, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(#debugMessages == messagesBeforeDisabledRoute,
    "disabling the optional dependency should stop route instrumentation")
PluginDependencyUpdate({ pluginIdentifier = "RouteDebug", enabled = true })
regionSourceUnavailable = true
selectDestination(coordinate(3800, 1600, 0))
assert(destinationArrow == nil,
    "an unconfirmed destination zone must not use a guessed instance offset")
assert(mapDestination and mapDestination.x == 3800,
    "an unconfirmed physical destination zone must not hide the selected map destination")
regionSourceUnavailable = false
clearNativeRouteViaMapButton()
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
selectDestination(coordinate(2760, 3480, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
local selectedCamelotTeleport = false
for _, transition in pairs(mapTransitions) do
    if transition and transition.name == "Camelot Teleport" then
        selectedCamelotTeleport = true
        break
    end
end
assert(selectedCamelotTeleport,
    "selecting a route must refresh live spell availability before planning")
assert(instructionSpriteID == 1001 and instructionObjectID == nil,
    "native spell suggestions must retain their spellbook sprite")
clearNativeRouteViaMapButton()
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(100, 100, 0)
selectDestination(coordinate(108, 100, 0))
assert(destinationArrow and destinationArrow.coordFine.x == 108 * 512 + 256
    and destinationArrow.coordFine.z == 100 * 512 + 256,
    "a native selection must immediately mark the destination tile centre")
assert(mapDestination and mapDestination.x == 108,
    "a native selection must immediately show a destination marker on the map")
local hintAddsBeforeMovement = hintAdds
eventCallbacks.routefinder_advance_route()
local initialCollisionQueries = collisionQueries
assert(mapRoute and mapRoute[1].x == 100 and mapRoute[#mapRoute].x == 108
    and mapRoute[mapCursor].x == 100,
    "the map preview must receive the computed source-space walking route and its starting cursor")

eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 8, "eight crumbs should be drawn from 100 to 108")

drawn = {}
routeEnd = coordinate(102, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 6, "the server route destination should clear accepted crumbs")
assert(mapRoute[mapCursor].x == 102,
    "server-backed progress must trim the map preview to the remaining walking route")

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
assert(hintAdds == hintAddsBeforeMovement,
    "ordinary movement must not replace an unchanged destination arrow")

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

clearNativeRouteViaMapButton()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0)

player = coordinate(100, 100, 0)
selectDestination(coordinate(300, 100, 0))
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
selectDestination(coordinate(3230, 3220, 0))
for _ = 1, 3 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == "Lumbridge",
    "the tile overlay should identify the lodestone to use")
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

player = coordinate(3104, 3298, 0)
selectDestination(coordinate(2580, 3853, 0))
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

clearNativeRouteViaMapButton()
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
selectDestination(coordinate(2705, 3576, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == nil,
    "the fairy-ring interaction should remain hidden ten tiles from the ring")
player = coordinate(2734, 3351, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction
        == "Use fairy ring CJR to travel to Sinclair Mansion east",
    "the fairy-ring interaction should appear within six tiles of the ring")

clearNativeRouteViaMapButton()
callbacks.onFairyRingsChanged(false)
callbacks.onSpiritTreesChanged(true)
player = coordinate(3185, 3511, 0)
selectDestination(coordinate(2542, 3169, 0))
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

clearNativeRouteViaMapButton()
config.Quest = originalQuests
callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(100, 100, 0)
collisionOpen = false
forcedOpenTiles["0:120:100"] = true
selectDestination(coordinate(120, 100, 0))
eventCallbacks.routefinder_advance_route()
collisionOpen = true
for _ = 1, 8 do eventCallbacks.routefinder_advance_route() end
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 20,
    "the automatic retry should complete without requiring a second map click")
forcedOpenTiles["0:120:100"] = nil

clearNativeRouteViaMapButton()
collisionOpen = false
selectDestination(coordinate(120, 100, 0))
eventCallbacks.routefinder_advance_route()
eventCallbacks.routefinder_advance_route()
assert(failureMessages[#failureMessages] == "No walkable route could be found.",
    "a route failure should also appear over the player's tile")
local queriesAfterFailedRetry = collisionQueries
eventCallbacks.routefinder_advance_route()
assert(collisionQueries == queriesAfterFailedRetry,
    "an unreachable route must not retry indefinitely")
collisionOpen = true

clearNativeRouteViaMapButton()
blockedTiles["0:104:100"] = true
selectDestination(coordinate(104, 100, 0))
eventCallbacks.routefinder_advance_route()
assert(destinationArrow and destinationArrow.coordFine.x == 103 * 512 + 256,
    "a snapped destination must move the native arrow to the walkable tile")
assert(mapDestination and mapDestination.x == 103,
    "a snapped destination must move the world-map marker to the walkable tile")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 3 and drawn[#drawn].x == 103 and drawn[#drawn].z == 100,
    "the route should end at the adjusted map pin")

clearNativeRouteViaMapButton()
blockedTiles["0:104:100"] = nil
player = coordinate(100, 100, 0)
selectDestination(coordinate(110, 100, 0))
eventCallbacks.routefinder_advance_route()
local reachedBeforeArrival = destinationReachedCount
player = coordinate(107, 103, 0)
eventCallbacks.routefinder_update_route()
assert(destinationReachedCount == reachedBeforeArrival + 1,
    "clearing a reached destination should show the player a transient message")
assert(destinationArrow == nil, "arrival must remove the destination hint arrow")
assert(mapDestination == nil and mapRoute == nil, "arrival must remove the map marker and route")
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0,
    "entering the destination radius should clear the active route")

callbacks.onLodestonesChanged(false)
callbacks.onSpellbookTeleportsChanged(false)
callbacks.onBoatTransportsChanged(false)
callbacks.onSpiritTreesChanged(false)
callbacks.onFairyRingsChanged(false)
player = coordinate(3437, 3458, 0)
selectDestination(coordinate(3431, 3328, 0))
for _ = 1, 32 do eventCallbacks.routefinder_advance_route() end
assert(lodestoneInstruction == nil,
    "the swamp-gate Quick travel instruction should remain hidden seven tiles away")
player = coordinate(3438, 3458, 0)
eventCallbacks.routefinder_update_route()
assert(lodestoneInstruction
        == "Right-click the swamp gate and choose Quick travel",
    "the swamp-gate Quick travel instruction should appear within six tiles")

local function finishNativeSearch()
    for _ = 1, 32 do
        eventCallbacks.routefinder_advance_route()
        if not calculationIndicatorActive then return end
    end
    error("native-map search did not finish")
end

player = coordinate(100, 100, 0)

clearNativeRouteViaMapButton()
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "Clear route must leave no active native path")
assert(destinationArrow == nil, "Clear route must remove the destination hint arrow")
assert(mapDestination == nil and mapRoute == nil, "Clear route must remove the map marker and route")

-- Replacing a pending search must draw only the newest destination.
selectDestination(coordinate(300, 100, 0))
selectDestination(coordinate(109, 100, 0))
assert(destinationArrow and destinationArrow.coordFine.x == 109 * 512 + 256,
    "replacing a pending search must immediately replace the destination arrow")
assert(mapDestination and mapDestination.x == 109,
    "replacing a pending search must immediately replace the world-map destination marker")
finishNativeSearch()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 9 and drawn[#drawn].x == 109)

assert(shortestPath.StartFromPlayer(coordinate(105, 100, 0)))
eventCallbacks.routefinder_advance_route()
clearNativeRouteViaMapButton()
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 5 and drawn[#drawn].x == 105,
    "clearing the native route must leave API paths intact")
assert(destinationArrow == nil,
    "an independent API path must not retain a cleared native destination arrow")
assert(mapDestination == nil and mapRoute == nil,
    "an independent API path must not retain a cleared native destination marker")
shortestPath.ClearPath()

selectDestination(coordinate(110, 100, 0))
finishNativeSearch()
player = coordinate(108, 100, 0)
eventCallbacks.routefinder_update_route()
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "arrival must not restart the native route without another selection")
player = coordinate(100, 100, 0)
selectDestination(coordinate(110, 100, 0))
finishNativeSearch()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 10 and drawn[#drawn].x == 110,
    "selecting the same tile again after arrival should start a new native route")
clearNativeRouteViaMapButton()
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "Clear route must not resume a previously selected tile")
selectDestination(coordinate(110, 100, 0))
finishNativeSearch()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 10 and drawn[#drawn].x == 110,
    "selecting the cleared tile again should start a new native route")
selectDestination(coordinate(109, 100, 0))
finishNativeSearch()
local isAvailable = Player.IsAvailable
Player.IsAvailable = function() return false end
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "logging out must discard the native-map route")
assert(destinationArrow == nil, "logout must remove the destination hint arrow")
assert(mapDestination == nil and mapRoute == nil, "logout must remove the map marker and route")
Player.IsAvailable = isAvailable
eventCallbacks.routefinder_advance_route()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 0, "logging back in must not resume an old native destination")
assert(destinationArrow == nil, "login must not restore a discarded destination arrow")
assert(mapDestination == nil, "login must not restore a discarded map destination marker")
selectDestination(coordinate(109, 100, 0))
finishNativeSearch()
drawn = {}
eventCallbacks.routefinder_draw_breadcrumbs()
assert(#drawn == 9 and drawn[#drawn].x == 109,
    "a fresh native selection after login should resume route calculation")
assert(destinationArrow, "a fresh selection after login must create a destination arrow")
local worldIsAvailable = World.IsAvailable
World.IsAvailable = function() return false end
eventCallbacks.routefinder_advance_route()
assert(destinationArrow == nil, "world loading must remove a stale physical destination arrow")
assert(mapDestination and mapDestination.x == 109,
    "world loading must not discard the selected source-world map marker")
World.IsAvailable = worldIsAvailable
eventCallbacks.routefinder_update_route()
assert(destinationArrow and destinationArrow.coordFine.x == 109 * 512 + 256,
    "a confirmed destination must regain its arrow when the world becomes available")

local beforeInspection = collisionQueries
callbacks.onInspectWorldMapMenu()
assert(menuInspectionStatus:find("Ctrl+Shift+F8", 1, true))
mapViewport.visibleGlobal = true
eventCallbacks.shortestpath_inspect_world_map_lifecycle()
assert(#menuInspectionLogs == 0, "opening the map must not capture transient widget positions")
eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
})
assert(#menuInspectionLogs > 0 and menuInspectionStatus:find("Captured map state #1", 1, true),
    "the inspection shortcut should report the current settled map")
do
    local function capture()
        menuInspectionLogs = {}
        eventCallbacks.shortestpath_inspect_world_map_key({
            gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
        })
        return table.concat(menuInspectionLogs, "\n")
    end
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticLandmarks", true)
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticMenu", false)
    local output = capture()
    assert(output:find("landmark-summary", 1, true)
        and not output:find("selector ", 1, true)
        and not output:find("target ", 1, true)
        and not output:find("var ", 1, true)
        and not output:find("entry[", 1, true)
        and #selectorDiagnosticRequests == 0,
        "landmark-only settings must produce a shareable dump without collecting unrelated selector sections")
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", true)
    output = capture()
    local request = selectorDiagnosticRequests[#selectorDiagnosticRequests]
    assert(output:find("selector fixture selector", 1, true)
        and not output:find("trace fixture", 1, true)
        and request[1] == true and request[2] == false,
        "changing projection output while armed must enable only the requested selector section")
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", false)
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticTrace", true)
    output = capture()
    request = selectorDiagnosticRequests[#selectorDiagnosticRequests]
    assert(output:find("selector trace fixture", 1, true)
        and not output:find("fixture selector", 1, true)
        and request[1] == false and request[2] == true,
        "trace-only capture must not re-enable projection status")
    for _, filter in ipairs(require("src/world_map_diagnostic_filters")) do
        callbacks.onMapDiagnosticFilterChanged(filter.key, true)
        assert(callbacks.getMapDiagnosticFilter(filter.key) == true and persistentValues[filter.key] == true,
            "each diagnostic checkbox must persist its enabled state")
        callbacks.onMapDiagnosticFilterChanged(filter.key, false)
        assert(callbacks.getMapDiagnosticFilter(filter.key) == false and persistentValues[filter.key] == false,
            "each diagnostic checkbox must persist its disabled state")
    end
    local requestsBeforeDisabledCapture = #selectorDiagnosticRequests
    capture()
    assert(#menuInspectionLogs == 2 and #selectorDiagnosticRequests == requestsBeforeDisabledCapture,
        "disabling all sections must leave only capture markers and skip selector collection")
    callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", true)
end
mapViewport.visibleGlobal = false
eventCallbacks.shortestpath_inspect_world_map_lifecycle()
assert(menuInspectionStatus:find("inspection stopped", 1, true))
assert(collisionQueries == beforeInspection,
    "diagnostics must not change or recalculate the active destination")
-- Definition lookup is immediate and independent of map geometry, snapshots and route selection.
do
    local definitions = {
        [401] = { id = 401, configName = "GENERAL_STORE_ELEMENT", category = 8,
            spriteID = 22360, spriteMouseOverID = -1, text = "General store", subjectText = "Shop",
            isMultiMapElement = false },
        [402] = { id = 402, configName = "OTHER_ELEMENT", category = 8,
            spriteID = 22555, spriteMouseOverID = -1, text = "Other", subjectText = "Other" },
        [88] = { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1, spriteMouseOverID = -1 },
        [3402] = { id = 3402, configName = "THIGUI_CRAFTINGSHOPICON_RS3",
            spriteID = 22384, spriteMouseOverID = -1 },
        [90] = { id = 90, configName = "ANCIENT_RUNE_ICON", spriteID = 22384, spriteMouseOverID = -1 },
        [3900] = { id = 3900, configName = "ANCIENT_RUNE_ICON_RS3",
            spriteID = 20903, spriteMouseOverID = -1 },
    }
    local iterations, definitionLookups = 0, 0
    config.MapElement = setmetatable({ FromID = function(elementID)
        definitionLookups = definitionLookups + 1
        return definitions[elementID]
    end }, {
        __pairs = function()
            iterations = iterations + 1
            return next, definitions, nil
        end,
    })
    local mapReads, viewportReads = mapTreeReads, mapViewportQueries
    local routeQueries, selectorRequests = collisionQueries, #selectorDiagnosticRequests
    local logCount = #menuInspectionLogs
    callbacks.onFindPOIDefinitions()
    assert(iterations == 1 and mapTreeReads == mapReads and mapViewportQueries == viewportReads
        and collisionQueries == routeQueries and #selectorDiagnosticRequests == selectorRequests,
        "definition lookup must query configs once without opening or traversing map UI, snapshots or routes")
    local output = table.concat(menuInspectionLogs, "\n")
    assert(#menuInspectionLogs > logCount and output:find("poi-definition-match", 1, true)
        and output:find("GENERAL_STORE", 1, true) and output:find("22360", 1, true)
        and output:find("poi-definition-summary", 1, true)
        and not output:find("22555", 1, true),
        "known supplied sprite IDs must resolve their map-element definitions")
    local baseIndex, rs3Index
    for index = logCount + 1, #menuInspectionLogs do
        local line = menuInspectionLogs[index]
        if line:find("poi-definition-match element=88 ", 1, true) then
            baseIndex = index
            assert(line:find("sprite=-1 ", 1, true) and line:find("pair=88:3402", 1, true)
                and line:find("variant=base", 1, true))
        elseif line:find("poi-definition-match element=3402 ", 1, true) then
            rs3Index = index
            assert(line:find("sprite=22384 ", 1, true) and line:find("pair=88:3402", 1, true)
                and line:find("variant=rs3", 1, true))
        end
    end
    assert(baseIndex and rs3Index == baseIndex + 1
        and output:find("matches=5 reported=5", 1, true)
        and output:find("pairsFound=2 pairsReported=2 counterparts=1", 1, true),
        "the main action must emit the old base beside its high-ID RS3 variant and count companion definitions")
    assert(menuInspectionStatus:find("complete: 5 matching", 1, true)
        and menuInspectionStatus:find("2 complete base/_RS3 pairs, 2 reported; 1 companion definitions", 1, true)
        and menuInspectionStatus:find("coordinates are not exposed", 1, true),
        "main must forward complete definition and pair counts and the coordinate limitation to settings status")
    local lookupsAfterQuery = definitionLookups
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1520 })
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(iterations == 1 and definitionLookups == lookupsAfterQuery
        and mapTreeReads == mapReads and mapViewportQueries == viewportReads,
        "ordinary logic, menu and hotkey callbacks must not repeat definition or map UI queries")
    definitions[401].spriteID = 22555
    definitions[402].spriteMouseOverID = 22360
    definitions[3402].spriteID = 22385
    menuInspectionLogs = {}
    callbacks.onFindPOIDefinitions()
    output = table.concat(menuInspectionLogs, "\n")
    local refreshedRS3
    for _, line in ipairs(menuInspectionLogs) do
        if line:find("poi-definition-match element=3402 ", 1, true) then refreshedRS3 = line end
    end
    assert(iterations == 2 and output:find("OTHER_ELEMENT", 1, true)
        and output:find("GENERAL_STORE_ELEMENT", 1, true)
        and output:find("selection=name:store", 1, true)
        and refreshedRS3 and refreshedRS3:find("sprite=22385 ", 1, true)
        and refreshedRS3:find("pair=88:3402", 1, true)
        and menuInspectionStatus:find("complete: 6 matching", 1, true),
        "a repeated explicit action must preserve named definitions and refresh paired artwork")
    config.MapElement = nil
end

-- A direct native-sprite query must report unchanged supplied IDs by viewport scope.
do
    local mapSprite = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 10,
        type = ui.ComponentType.SPRITE, xyGlobal = { x = 220, y = 170 },
        width = 16, height = 16, visibleGlobal = true, spriteID = 22360,
    }
    local legendSprite = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 11,
        type = ui.ComponentType.SPRITE, xyGlobal = { x = 3500, y = 170 },
        width = 16, height = 16, visibleGlobal = true, spriteID = 22360,
    }
    local otherSprite = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 12,
        type = ui.ComponentType.SPRITE, xyGlobal = { x = 310, y = 170 },
        width = 16, height = 16, visibleGlobal = true, spriteID = 22555,
    }
    mapViewport.IterateDynamicComponents = function(_, visit)
        mapTreeReads = mapTreeReads + 1
        visit(mapSprite, false)
        visit(legendSprite, false)
        visit(otherSprite, false)
    end
    local function matchingOutput()
        local lines = {}
        for _, line in ipairs(menuInspectionLogs) do
            if line:find("poi-sprite-", 1, true) then lines[#lines + 1] = line end
        end
        return table.concat(lines, "\n")
    end
    local routeQueries, selectorRequests = collisionQueries, #selectorDiagnosticRequests
    local mapReads, oldLogCount = mapTreeReads, #menuInspectionLogs
    callbacks.onFindPOISprites()
    assert(menuInspectionStatus:lower():find("armed", 1, true)
        and menuInspectionStatus:find("Ctrl+Shift+F8", 1, true),
        "direct-query action must arm the shortcut without scanning")
    assert(mapTreeReads == mapReads and #menuInspectionLogs == oldLogCount,
        "arming while closed must not capture snapshots or traverse map components")
    mapViewport.visibleGlobal = true
    for tick = 1500, 1505 do
        eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(mapTreeReads == mapReads and #menuInspectionLogs == oldLogCount,
        "opening and settling the map must not trigger an automatic sprite query")
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    local first = matchingOutput()
    assert(mapTreeReads > mapReads and first:find("GENERAL_STORE", 1, true)
        and first:find("22360", 1, true)
        and first:find("xy=(220,170)", 1, true)
        and first:find("xy=(3500,170)", 1, true)
        and first:find("scope=map", 1, true)
        and first:find("scope=outside-map", 1, true),
        "one shortcut must report native ID, name and geometry separately in and outside the map")
    assert(first:find("poi-sprite-summary", 1, true)
        and first:find("mapMatches=1", 1, true)
        and first:find("outsideMapMatches=1", 1, true)
        and not first:find("22555", 1, true)
        and not first:find("poi-change", 1, true),
        "unchanged supplied sprites must match directly, without unrelated IDs or timed diffs")
    assert(collisionQueries == routeQueries and #selectorDiagnosticRequests == selectorRequests,
        "sprite queries must not route or collect filtered snapshot sections")
    oldLogCount, mapReads = #menuInspectionLogs, mapTreeReads
    for tick = 1506, 1510 do
        eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(mapTreeReads == mapReads and #menuInspectionLogs == oldLogCount,
        "armed direct mode must not poll the tree or dump context menus between shortcuts")
    mapSprite.xyGlobal.x = 245
    menuInspectionLogs = {}
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    local second = matchingOutput()
    assert(second:find("xy=(245,170)", 1, true)
        and not second:find("xy=(220,170)", 1, true)
        and second:find("mapMatches=1", 1, true)
        and second:find("outsideMapMatches=1", 1, true),
        "a repeated shortcut after panning must query current positions afresh")
    assert(collisionQueries == routeQueries and #selectorDiagnosticRequests == selectorRequests,
        "repeat queries must not affect route selection or ordinary snapshot diagnostics")
    mapViewport.visibleGlobal = false
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1511 })
    assert(menuInspectionStatus:lower():find("stopp", 1, true),
        "closing a seen map must end direct-query mode")
    mapReads = mapTreeReads
    local viewportReads = mapViewportQueries
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1512 })
    assert(mapTreeReads == mapReads and mapViewportQueries == viewportReads,
        "closed direct mode must release viewport polling")
    callbacks.onFindPOISprites()
    callbacks.onInspectWorldMapMenu()
    mapViewport.visibleGlobal = true
    menuInspectionLogs = {}
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1513 })
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(not matchingOutput():find("poi-sprite-", 1, true)
        and menuInspectionStatus:find("Captured map state", 1, true),
        "switching to snapshot mode must cancel the direct sprite query")
    mapViewport.visibleGlobal = false
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1514 })
    callbacks.onFindPOISprites()
    callbacks.onTrackFlashingPOIs()
    mapViewport.visibleGlobal = true
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1515 })
    menuInspectionLogs = {}
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(not matchingOutput():find("poi-sprite-", 1, true)
        and menuInspectionStatus:lower():find("baseline captured", 1, true),
        "switching to the timed probe must cancel direct mode and capture its own baseline")
    mapViewport.visibleGlobal = false
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1516 })
    mapViewport.IterateDynamicComponents = function() end
    assert(collisionQueries == routeQueries, "diagnostic mode changes must leave the active route untouched")
end

local clearMenu = worldMapButtonMenu()
assert(clearMenu.entries[3].fullText == "World Map"
    and clearMenu.entries[2].fullText == "Clear Shortest Path route",
    "the world-map button must retain its native default beside the route-clear action")
clearMenu.entries[2].callback(table.unpack(clearMenu.entries[2].args))
assert(mapDestination == nil and mapRoute == nil and destinationArrow == nil,
    "clearing from the world-map button must remove both map visuals and the native arrow")

-- Track a real inspector/engine session against a changing native component tree.
do
    local icon = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 1,
        type = ui.ComponentType.SPRITE, xyGlobal = { x = 220, y = 170 },
        width = 16, height = 16, visibleGlobal = true, spriteID = 400,
    }
    local hiddenIcon = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 3,
        type = ui.ComponentType.SPRITE, xyGlobal = { x = 260, y = 170 },
        width = 16, height = 16, visibleGlobal = false, spriteID = 500,
    }
    local hiddenBranch = {
        interfaceID = 1421, staticID = 0, categoryID = 7, dynamicID = 2,
        type = ui.ComponentType.LAYER, xyGlobal = { x = 200, y = 150 },
        width = 100, height = 100, visibleGlobal = false,
        IterateStaticComponents = function() end,
        IterateDynamicComponents = function(_, visit)
            mapTreeReads = mapTreeReads + 1
            visit(hiddenIcon, false)
        end,
    }
    mapViewport.IterateDynamicComponents = function(_, visit)
        mapTreeReads = mapTreeReads + 1
        visit(icon, false)
        visit(hiddenBranch, false)
    end
    local function normalCaptureCount()
        local count = 0
        for _, line in ipairs(menuInspectionLogs) do
            if line:find("BEGIN capture=", 1, true) then count = count + 1 end
        end
        return count
    end
    local snapshots = normalCaptureCount()
    local beforeTrackingQueries = collisionQueries
    local beforeSelectorRequests = #selectorDiagnosticRequests
    local beforeTrackingReads, beforeBaselineLogs = mapTreeReads, #poiTrackingLogs
    callbacks.onTrackFlashingPOIs()
    assert(menuInspectionStatus:lower():find("armed", 1, true)
        and menuInspectionStatus:lower():find("baseline", 1, true)
        and menuInspectionStatus:find("Ctrl+Shift+F8", 1, true),
        "arming while the map is closed must explain the manual baseline shortcut")
    assert(mapTreeReads == beforeTrackingReads and collisionQueries == beforeTrackingQueries,
        "arming the tracker must not inspect map components or plan a route")
    mapViewport.visibleGlobal = true
    for tick = 2000, 2010 do
        eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(mapTreeReads == beforeTrackingReads and #poiTrackingLogs == beforeBaselineLogs,
        "opening and settling the map must not traverse its tree or capture a baseline")
    assert(normalCaptureCount() == snapshots and collisionQueries == beforeTrackingQueries,
        "waiting for the first shortcut must not capture snapshots or alter routing")
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(mapTreeReads > beforeTrackingReads and #poiTrackingLogs > beforeBaselineLogs
        and poiTrackingLogs[#poiTrackingLogs]:find("poi-baseline", 1, true)
        and menuInspectionStatus:lower():find("baseline captured", 1, true),
        "the first shortcut must capture the settled map as the baseline")
    local baselineLogs = #poiTrackingLogs
    icon.xyGlobal.x, icon.spriteID = 245, 401
    hiddenBranch.visibleGlobal, hiddenIcon.visibleGlobal = true, true
    for tick = 2011, 2020 do
        eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(#poiTrackingLogs == baselineLogs and normalCaptureCount() == snapshots,
        "sampling must not dump component snapshots or periodic changes")
    eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(normalCaptureCount() == snapshots, "one-shot menu captures must stay suppressed during tracking")
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    local result = table.concat(poiTrackingLogs, "\n"):lower()
    assert(#poiTrackingLogs > baselineLogs and result:find("sprite", 1, true),
        "the second shortcut must finish and emit actual component changes")
    assert(normalCaptureCount() == snapshots and #selectorDiagnosticRequests == beforeSelectorRequests,
        "tracking must bypass the one-shot captures and snapshot-filter diagnostics")
    assert(menuInspectionStatus:lower():find("finish", 1, true),
        "finishing a probe must update the visible diagnostic status")
    local readsAfterFinish, queriesAfterFinish = mapTreeReads, mapViewportQueries
    for tick = 2021, 2025 do
        eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(mapTreeReads == readsAfterFinish and mapViewportQueries == queriesAfterFinish,
        "finished probes must release the engine and stop polling the native map tree")

    callbacks.onTrackFlashingPOIs()
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3000 })
    readsAfterFinish = mapTreeReads
    mapViewport.visibleGlobal = false
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3001 })
    assert(menuInspectionStatus:lower():find("map-closed", 1, true),
        "closing the map after it was seen must stop even an unstarted probe")
    assert(mapTreeReads == readsAfterFinish, "closing before the baseline must not traverse the map")
    queriesAfterFinish = mapViewportQueries
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3002 })
    assert(mapTreeReads == readsAfterFinish and mapViewportQueries == queriesAfterFinish,
        "closing the map must not leave the tracker polling")

    mapViewport.visibleGlobal = true
    callbacks.onTrackFlashingPOIs()
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4000 })
    local readsBeforeRestart = mapTreeReads
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(mapTreeReads > readsBeforeRestart, "the first shortcut must capture a baseline before restart")
    readsBeforeRestart = mapTreeReads
    callbacks.onTrackFlashingPOIs()
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4001 })
    assert(mapTreeReads == readsBeforeRestart
        and menuInspectionStatus:lower():find("armed", 1, true),
        "restarting a probe must wait for another explicit baseline")
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(mapTreeReads > readsBeforeRestart, "the first shortcut after restart must take a fresh baseline")
    mapViewport.visibleGlobal = false
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4002 })
    readsAfterFinish, queriesAfterFinish = mapTreeReads, mapViewportQueries
    eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4003 })
    assert(mapTreeReads == readsAfterFinish and mapViewportQueries == queriesAfterFinish,
        "closing after a baseline must stop sampling without further polling")
    assert(collisionQueries == beforeTrackingQueries and normalCaptureCount() == snapshots,
        "tracking, closing, and restarting must not change routing or start normal captures")
end

-- Target measurement freezes the selected tile before routing, then captures
-- actual standing coordinates without requiring an open map or another menu.
do
    local savedPlayer, savedRouteEnd = player, routeEnd
    local savedRegion, savedOffsetX, savedOffsetZ = regionMode, regionOffsetX, regionOffsetZ
    player, routeEnd = coordinate(100, 100, 0), nil
    callbacks.onMeasureMapTargeting()
    selectDestination(coordinate(110, 100, 0))
    finishNativeSearch()
    clearNativeRouteViaMapButton()
    player, routeEnd = coordinate(120, 112, 0), coordinate(200, 200, 0)
    mapViewport.visibleGlobal = false
    local queries, viewportQueries = collisionQueries, mapViewportQueries
    menuInspectionLogs = {}
    eventCallbacks.shortestpath_inspect_world_map_lifecycle()
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    local output = table.concat(menuInspectionLogs, "\n")
    assert(output:find("selected source=(110,100,0)", 1, true)
        and output:find("intended source=(120,112,0)", 1, true)
        and output:find("delta source=(+10,+12,+0) display=(+10,+12)", 1, true)
        and not output:find("intended source=(200,200,0)", 1, true)
        and menuInspectionStatus:find("Target comparison captured", 1, true),
        "the intended tile must use the standing player, not routeEnd or a cleared destination")
    assert(collisionQueries == queries and mapViewportQueries == viewportQueries
        and mapDestination == nil and destinationArrow == nil,
        "comparison must not reopen the map, restart routing or restore cleared visuals")

    callbacks.onMeasureMapTargeting()
    selectDestination(coordinate(3504, 1502, 0))
    clearNativeRouteViaMapButton()
    regionMode, regionOffsetX, regionOffsetZ = true, 512, 512
    player, routeEnd = coordinate(4026, 2026, 0), coordinate(4100, 2100, 0)
    local available = World.IsAvailable
    World.IsAvailable = function() return false end
    menuInspectionLogs = {}
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    assert(#menuInspectionLogs == 0 and menuInspectionStatus:find("unavailable", 1, true))
    World.IsAvailable = available
    eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
    })
    output = table.concat(menuInspectionLogs, "\n")
    assert(output:find("intended source=(3514,1514,0) display=(4218,3306,0)", 1, true)
        and output:find("player physical=(4026,2026,0)", 1, true)
        and output:find("delta source=(+10,+12,+0) display=(+10,+12)", 1, true),
        "region-mapped player tiles must compare against the original source-space selection")
    player, routeEnd = savedPlayer, savedRouteEnd
    regionMode, regionOffsetX, regionOffsetZ = savedRegion, savedOffsetX, savedOffsetZ
end

selectDestination(coordinate(109, 100, 0))
finishNativeSearch()

-- Item routes use the production provider with isolated backpack/worn containers.
do
    clearNativeRouteViaMapButton()
    shortestPath.ClearPath()
    callbacks.onLodestonesChanged(false)
    callbacks.onSpellbookTeleportsChanged(false)
    callbacks.onBoatTransportsChanged(false)
    callbacks.onSpiritTreesChanged(false)
    callbacks.onFairyRingsChanged(false)
    callbacks.onOrthenDevicesChanged(false)
    callbacks.onMagicCarpetsChanged(false)
    callbacks.onItemTeleportsChanged(true)
    local oldInventory, oldInvConfigs, oldMembers = Inventory, config.Inv, World.IsMembers
    config.Inv = { INV = { id = 101, configName = "inv" }, [202] = { id = 202, configName = "worn" } }
    local backpack, worn = {}, {}
    local scans = 0
    Inventory = { Find = function(container)
        scans = scans + 1
        local containerID = type(container) == "table" and container.id or container
        local slots = containerID == 101 and backpack or worn
        return { isValid = true, slotCount = #slots, GetSlot = function(_, index) return slots[index] end }
    end }
    World.IsMembers = function() return true end
    local function slot(itemID, count) return { obj = { id = itemID }, count = count or 1 } end
    local function changed(containerID)
        eventCallbacks.routefinder_item_inventory_updated({ inv = { id = containerID or 101 } })
    end
    local function tick(count)
        for _ = 1, count or 16 do eventCallbacks.routefinder_advance_route() end
    end
    local function resetPosition()
        player, routeEnd = coordinate(3213, 3376, 0), nil
    end
    local function itemTransition()
        for index, transition in pairs(mapTransitions or {}) do
            if transition.itemTeleportKey then return transition, index end
        end
    end
    resetPosition()
    backpack = { slot(8008) }
    changed()
    selectDestination(coordinate(3221, 3248, 0))
    tick()
    assert(lodestoneInstruction == "Break Lumbridge teleport to Lumbridge")
    local transition, landingIndex = itemTransition()
    assert(transition and transition.name == "Lumbridge" and mapRoute[landingIndex + 1],
        "a tablet route must retain access identity and a real walking suffix")
    local before = collisionQueries
    changed(999)
    local scansBeforeBank = scans
    tick(1)
    assert(scans == scansBeforeBank and collisionQueries == before, "bank updates must not dirty item state")

    -- Server routeEnd cannot consume a tablet; only physical arrival can.
    routeEnd = coordinate(3219, 3248, 0)
    eventCallbacks.routefinder_update_route()
    assert(lodestoneInstruction == "Break Lumbridge teleport to Lumbridge")
    backpack = {}
    changed()
    tick()
    assert(not itemTransition() and lodestoneInstruction == nil and collisionQueries > before,
        "removing an unconsumed tablet at its origin must replace the stale route")
    routeEnd = nil
    backpack = { slot(8008) }
    changed()
    tick()
    assert(itemTransition(), "new item access must rerun an active native route")
    selectDestination(coordinate(3230, 3248, 0))
    tick()
    before = collisionQueries
    backpack = {}
    player = coordinate(3219, 3248, 0)
    changed()
    tick(1)
    eventCallbacks.routefinder_update_route()
    assert(collisionQueries == before and itemTransition() and lodestoneInstruction == nil,
        "physical landing after spending the last tablet must preserve walking")
    clearNativeRouteViaMapButton()

    -- Charge changes, duplicates and transfers preserve effective keys.
    resetPosition()
    backpack = { slot(1712), slot(1712) }
    changed()
    selectDestination(coordinate(3087, 3505, 0))
    tick()
    before = collisionQueries
    backpack, worn = {}, { slot(1710) }
    changed(); changed(202); tick(1)
    assert(collisionQueries == before, "positive charge changes and backpack/worn transfers must not churn routes")
    clearNativeRouteViaMapButton()
    backpack, worn = { slot(44542), slot(2566) }, {}
    assert(callbacks.onPassageReadyChanged == nil, "Passage charges are assumed without a readiness callback")
    changed()
    selectDestination(coordinate(2442, 3098, 0))
    tick()
    assert(lodestoneInstruction == "Use Ring of duelling to Castle Wars")
    assert(instructionObjectID == 2566 and instructionSpriteID == nil,
        "native item suggestions must retain the jewellery object sprite")
    backpack = { slot(44542) }
    callbacks.onPassageSlotChanged(1, 2, "ring_of_duelling")
    changed(); tick()
    assert(lodestoneInstruction == "Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars")
    assert(instructionObjectID == 44542 and instructionSpriteID == nil,
        "Passage suggestions must show the Passage object rather than its stored jewellery")
    assert(callbacks.onPassageSlotChanged(1, 3, "ring_of_duelling") == false)
    assert(callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling"
        and callbacks.getItemTeleportSettings().passages[1].slots[3] == "")
    assert(callbacks.onPassageColourChanged(2, "red") == false,
        "two indistinguishable colours must not silently borrow another Passage's layout")
    assert(callbacks.getItemTeleportSettings().passages[2].colour == "purple")
    callbacks.onItemTeleportsChanged(false); tick()
    assert(callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling")
    callbacks.onItemTeleportsChanged(true); tick()
    assert(itemTransition())
    characterName = "Character B"
    tick(1)
    assert(callbacks.getItemTeleportSettings().passages[1].slots[2] == ""
        and callbacks.getItemTeleportSettings().passages[2].slots[6] == "")
    callbacks.onPassageColourChanged(2, "green")
    callbacks.onPassageSlotChanged(2, 6, "amulet_of_glory")
    characterName = "Character A"
    tick(1)
    assert(callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling"
        and callbacks.getItemTeleportSettings().passages[2].colour == "purple"
        and callbacks.getItemTeleportSettings().passages[2].slots[6] == "")
    characterName = ""
    tick(1)
    assert(not callbacks.hasItemTeleportCharacter())
    assert(callbacks.onPassageColourChanged(1, "green") == false)
    callbacks.onPassageSlotChanged(1, 2, "")
    characterName = "Character A"
    tick(1)
    assert(callbacks.getItemTeleportSettings().passages[1].colour == "red"
        and callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling",
        "logout edits must not save to the previous character")
    persistentValues["itemTeleportSettings:Legacy"] = {
        passages = {
            purple = { ready = false, slots = { "", "ring_of_duelling", "", "", "", "" } },
            yellow = { ready = false, slots = { "", "", "", "", "", "amulet_of_glory" } },
        },
    }
    characterName = "Legacy"; tick(1)
    local migrated = callbacks.getItemTeleportSettings()
    assert(#migrated.passages == 2 and migrated.passages[1].colour == "purple"
        and migrated.passages[1].slots[2] == "ring_of_duelling"
        and migrated.passages[2].colour == "yellow"
        and migrated.passages[2].slots[6] == "amulet_of_glory",
        "existing per-character colour profiles must migrate into the two item editors")
    callbacks.onPassageSlotChanged(1, 3, "combat_bracelet")
    assert(persistentValues["itemTeleportSettings:Legacy"].passages[1].ready == nil,
        "saving migrated profiles must discard obsolete charge-readiness state")
    characterName = "Character A"; tick(1)
    clearNativeRouteViaMapButton()

    local starts, ready, clears = {}, {}, {}
    local function started(event) starts[#starts + 1] = event end
    local function completed(event) ready[#ready + 1] = event end
    local function cleared(event) clears[#clears + 1] = event end
    shortestPath.Events.RouteStarted.Subscribe(started)
    shortestPath.Events.RouteReady.Subscribe(completed)
    shortestPath.Events.RouteCleared.Subscribe(cleared)
    local collisionAPI = package.loaded["src/collision"]
    local originalMask = collisionAPI.NeighborMask
    local dx, dz = { -1, 1, 0, 0, -1, 1, -1, 1 }, { 0, 0, -1, 1, -1, -1, 1, 1 }
    collisionAPI.NeighborMask = function(x, z, level)
        originalMask(x, z, level)
        if x < 3210 or x > 3232 or z < 3245 or z > 3380 then return 0 end
        local mask = 0
        for index = 1, 8 do
            local toX, toZ = x + dx[index], z + dz[index]
            if toX >= 3210 and toX <= 3232 and toZ >= 3245 and toZ <= 3380 then
                mask = mask | (1 << (index - 1))
            end
        end
        return mask
    end
    resetPosition()
    backpack = { slot(8008) }; changed(); tick(1)
    assert(shortestPath.StartFromPlayer(coordinate(3228, 3248, 0), { drawPath = false, colour = 0x123456FF }))
    tick()
    assert(#starts == 1 and #ready == 1)
    local routeID = ready[1].routeID
    backpack = {}; changed(); tick()
    assert(#starts == 1 and #clears == 0 and #ready == 2 and ready[2].routeID == routeID
        and ready[2].start.x == 3213 and ready[2].destination.x == 3228,
        "internal API refresh must preserve identity and original payload without lifecycle replacement events")
    drawn = {}; eventCallbacks.routefinder_draw_breadcrumbs()
    assert(#drawn == 0, "internal API refresh must preserve drawPath=false")
    shortestPath.ClearPath()
    resetPosition()
    backpack = { slot(8008) }; changed(); tick(1)
    assert(shortestPath.Start(coordinate(3213, 3376, 0), coordinate(3228, 3248, 0),
        { colour = 0x123456FF, opacity = 0.4 }))
    tick()
    player = coordinate(3214, 3376, 0)
    backpack = {}; changed(); tick()
    drawn, drawnOptions = {}, {}; eventCallbacks.routefinder_draw_breadcrumbs()
    assert(drawn[1] and drawnOptions[1].colour == 0x123456FF
        and drawnOptions[1].opacity == 0.4, "explicit-start refresh must preserve visual options")
    shortestPath.ClearPath()

    -- Deferred warmup searches must not publish the captured old snapshot.
    local planner = require("src/route_planner")
    local warmStep = planner.WarmStep
    planner.WarmStep = function() return false end
    resetPosition(); backpack = { slot(8008) }; changed()
    assert(shortestPath.StartFromPlayer(coordinate(3228, 3248, 0)))
    selectDestination(coordinate(3228, 3248, 0))
    backpack = {}; changed(); tick(1)
    planner.WarmStep = warmStep
    tick()
    assert(not itemTransition() and lodestoneInstruction == nil,
        "warmup refresh must rebuild both native and API jobs from the current snapshot")
    collisionAPI.NeighborMask = originalMask
    -- Small synthetic corridors isolate ownership, pending jobs and item access
    -- before a boat without asking the world graph to search large regions.
    do
        local originalStart, originalStep = planner.Start, planner.Step
        local requests, hold = {}, false
        local landingX, landingLevel = 120, 0
        local key = "item:ring_of_kinship:daemonheim"
        local function transition()
            return {
                itemTeleportKey = key, transportID = "item_teleports", kind = "Item teleport",
                name = "Daemonheim", instruction = "Use Ring of kinship to Daemonheim",
                originX = 100, originZ = 100, originLevel = 0,
                destinationX = landingX, destinationZ = 100, destinationLevel = landingLevel,
            }
        end
        planner.Start = function(x, z, level, targetX, targetZ, targetLevel, options)
            local access = options.useItemTeleports and options.availableItemTeleports[key]
            local item = access and transition() or nil
            requests[#requests + 1] = { x = x, item = item }
            return {
                legs = item and { { transition = item }, { transition = { transportID = "boats" } } } or {},
                transport = { id = "boats" },
                nodes = item and {
                    { x = x, z = z, level = level },
                    { x = landingX, z = 100, level = landingLevel, transition = item },
                    { x = landingX + 1, z = 100, level = landingLevel },
                    { x = targetX, z = targetZ, level = targetLevel },
                } or {
                    { x = x, z = z, level = level },
                    { x = targetX, z = targetZ, level = targetLevel },
                },
            }
        end
        planner.Step = function(job)
            if hold then return nil, nil, false end
            return job.nodes, nil, true
        end
        shortestPath.ClearPath(); clearNativeRouteViaMapButton()
        player, routeEnd = coordinate(100, 100, 0), nil
        backpack, worn = {}, { slot(15707) }; changed(202); tick(1)
        selectDestination(coordinate(150, 100, 0)); tick(1)
        assert(itemTransition())
        backpack = { slot(8008) }; changed(); tick(1)
        local beforeUnusedLoss = #requests
        backpack = {}; changed(); tick(1)
        assert(#requests == beforeUnusedLoss, "losing an unused item alternative must not replan")
        callbacks.onSpecialisedEquipmentChanged("ring_of_kinship", false); tick(1)
        assert(not itemTransition() and lodestoneInstruction == nil)
        callbacks.onSpecialisedEquipmentChanged("ring_of_kinship", true); tick(1)
        assert(itemTransition(), "reenabling a possessed family must rerun active routes")
        local count = #requests
        worn = {}; changed(202); tick(1)
        assert(#requests == count + 1 and not itemTransition(),
            "losing an item access leg must reroute even when the final transport is a boat")
        clearNativeRouteViaMapButton()
        worn = { slot(15707) }; changed(202); tick(1)
        hold = true
        selectDestination(coordinate(150, 100, 0))
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 0)))
        tick(1); count = #requests
        worn = {}; changed(202); tick(1)
        assert(#requests == count + 2 and requests[#requests].item == nil,
            "both pending searches must discard a lost item access leg")
        hold = false; tick(1)
        assert(not itemTransition() and lodestoneInstruction == nil)
        shortestPath.ClearPath(); clearNativeRouteViaMapButton()

        worn = { slot(15707) }; changed(202); tick(1)
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 0))); tick(1)
        local lastID = ready[#ready].routeID
        local startedCount, clearedCount = #starts, #clears
        player = coordinate(110, 100, 0)
        worn = {}; changed(202); tick(1)
        assert(requests[#requests].x == 110 and ready[#ready].routeID == lastID
            and ready[#ready].start.x == 100 and #starts == startedCount and #clears == clearedCount,
            "player-following refresh must use physical position but retain the original public request")
        shortestPath.ClearPath()
        worn = { slot(15707) }; changed(202); tick(1)
        assert(shortestPath.Start(coordinate(100, 100, 0), coordinate(150, 100, 0))); tick(1)
        player = coordinate(111, 100, 0)
        worn = {}; changed(202); tick(1)
        assert(requests[#requests].x == 100, "explicit-start refresh must not follow the player")
        shortestPath.ClearPath()
        player = coordinate(100, 100, 0)
        worn = { slot(15707) }; changed(202); tick(1)
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 0))); tick(1)
        count = #requests
        player = coordinate(120, 100, 0)
        worn = {}; changed(202); tick(1)
        eventCallbacks.routefinder_update_route()
        assert(#requests == count and lodestoneInstruction == nil,
            "an API walking suffix must survive loss of physically consumed access")
        drawn = {}; eventCallbacks.routefinder_draw_breadcrumbs()
        assert(#drawn > 0, "consuming the API teleport must retain its remaining walking route")
        shortestPath.ClearPath()

        player = coordinate(100, 100, 0)
        worn = { slot(15707) }; changed(202); tick(1)
        selectDestination(coordinate(150, 100, 0))
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 0))); tick(1)
        count = #requests
        regionMode, regionSourceUnavailable = true, true
        player = coordinate(7000, 7000, 0)
        worn = {}; changed(202); tick(1)
        assert(#requests == count and lodestoneInstruction == nil and itemTransition(),
            "unmapped physical position must postpone loss-based replanning and suppress stale instructions")
        drawn = {}; eventCallbacks.routefinder_draw_breadcrumbs()
        assert(#drawn == 0, "a held player-following refresh must not draw the old API route")
        regionMode, regionSourceUnavailable = false, false
        player = coordinate(120, 100, 0)
        tick(1)
        assert(itemTransition() and requests[#requests].x == 120,
            "mapping recovery at the landing must preserve native walking and resume API refresh from the player")
        shortestPath.ClearPath(); clearNativeRouteViaMapButton()
        landingX, landingLevel = 100, 1
        player = coordinate(100, 100, 0)
        worn = { slot(15707) }; changed(202); tick(1)
        selectDestination(coordinate(150, 100, 1))
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 1))); tick(1)
        count = #requests
        player = coordinate(100, 100, 1)
        worn = {}; changed(202); tick(1)
        eventCallbacks.routefinder_update_route()
        assert(#requests == count and itemTransition() and lodestoneInstruction == nil,
            "same x/z on a different plane must consume the physical landing, not match the pre-teleport origin")
        shortestPath.ClearPath(); clearNativeRouteViaMapButton()
        landingX, landingLevel = 102, 0
        player = coordinate(100, 100, 0)
        worn = { slot(15707) }; changed(202); tick(1)
        selectDestination(coordinate(150, 100, 0)); tick(1)
        count = #requests
        player = coordinate(102, 100, 0)
        worn = {}; changed(202); tick(1)
        assert(#requests == count + 1 and not itemTransition(),
            "arrival tolerance must not consume a landing also within tolerance of its pre-teleport origin")
        clearNativeRouteViaMapButton()
        hold = true
        assert(shortestPath.StartFromPlayer(coordinate(150, 100, 0)))
        local readyBeforeClear = #ready
        shortestPath.ClearPath()
        hold = false; tick(1)
        assert(#ready == readyBeforeClear, "cleared pending jobs must not publish completion")
        planner.Start, planner.Step = originalStart, originalStep
    end
    Inventory, config.Inv, World.IsMembers = oldInventory, oldInvConfigs, oldMembers
    shortestPath.ClearPath()
    shortestPath.Events.RouteStarted.Unsubscribe(started)
    shortestPath.Events.RouteReady.Unsubscribe(completed)
    shortestPath.Events.RouteCleared.Unsubscribe(cleared)
end

mapViewport.visibleGlobal = true
callbacks.onTrackFlashingPOIs()
local readsBeforeShutdown = mapTreeReads
eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 5000 })
assert(mapTreeReads == readsBeforeShutdown, "an armed probe must not inspect the map before its first shortcut")
eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
})
assert(mapTreeReads > readsBeforeShutdown, "the shortcut must capture a baseline before shutdown")
callbacks.onFindPOISprites()
assert(menuInspectionStatus:lower():find("armed", 1, true),
    "switching from a timed probe must arm direct mode without retaining sampling")
local readsBeforeDirectShutdown = mapTreeReads
eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8, modifiers = 3, isRepeat = false,
})
assert(mapTreeReads > readsBeforeDirectShutdown,
    "the direct shortcut must make a fresh native query after switching modes")
local statusBeforeShutdown, logsBeforeShutdown = menuInspectionStatus, #poiTrackingLogs

PluginShutdown()
assert(menuInspectionStatus == statusBeforeShutdown and #poiTrackingLogs == logsBeforeShutdown,
    "shutdown must discard a sampling probe without reporting another status or probe dump")
mapViewport.visibleGlobal = false
assert(destinationArrow == nil, "shutdown must remove the destination hint arrow")
assert(mapDestination == nil and mapRoute == nil, "shutdown must remove the map marker and route")
assert(nativeMapDestroyed and nativeMapSelect == nil,
    "shutdown must destroy and release the native destination selector")
assert(eventCallbacks.routefinder_mount_settings == nil,
    "shutdown must unsubscribe native settings mounting")
assert(eventCallbacks.routefinder_item_inventory_added == nil
    and eventCallbacks.routefinder_item_inventory_updated == nil
    and eventCallbacks.routefinder_item_inventory_removed == nil,
    "shutdown must remove all item inventory subscriptions")
assert(eventCallbacks.shortestpath_world_map_clear_route == nil,
    "shutdown must unsubscribe the world-map button menu")
assert(eventCallbacks.shortestpath_inspect_world_map_menu == nil
        and eventCallbacks.shortestpath_inspect_world_map_key == nil
        and eventCallbacks.shortestpath_inspect_world_map_lifecycle == nil,
    "shutdown must unsubscribe map inspection inputs and lifecycle tracking")

dofile("main.lua")
assert(callbacks.getMapDiagnosticFilter("mapDiagnosticLandmarks") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticProjection") == true
    and callbacks.getMapDiagnosticFilter("mapDiagnosticTrace") == false
    and callbacks.getMapDiagnosticFilter("mapDiagnosticMenu") == false,
    "plugin reload must restore enabled and disabled console filters from persistent settings")
PluginShutdown()

print("main lifecycle tests passed")

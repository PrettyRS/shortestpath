local Coordinates = require("src/coordinates")
local Collision = require("src/collision")
local RoutePlanner = require("src/route_planner")
local RoutefinderUI = require("src/ui")
local Breadcrumb = require("src/breadcrumb")
local DestinationHint = require("src/destination_hint")
local WorldMapMenu = require("src/world_map_menu")
local LinkRequirements = require("src/link_requirements")
local Lodestones = require("src/transports/lodestones")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")
local SpellbookScanner = require("src/transports/spellbook_scanner")
local OrthenDevices = require("src/transports/orthen_devices")
local WorldMap = require("src/world_map")
local WorldMapInspector = require("src/world_map_inspector")

local spellbookDestinations = {}
for _, provider in ipairs({
    StandardSpellbook,
    AncientSpellbook,
    LunarSpellbook,
}) do
    for _, teleport in ipairs(provider.destinations) do
        spellbookDestinations[#spellbookDestinations + 1] = teleport
    end
end

local destination = nil
local route = {}
local routeIndexByPacked = {}
local routeTransitions = {}
local routeCursor = 1
local routeCursorExact = true
local routeCursorDistance = 0
local searchJob = nil
local routeSearchAttempt = 0
local pendingRouteSearch = nil
local waitingForPlayerPosition = false
local apiSearchJob = nil
local apiPathRoute = nil
local apiHintRoute = nil
local apiVisualOptions = nil
local apiDrawPath = true
local apiRequest = nil
local apiSearchGeneration = 0
local rejectedFairyRingOrigins = {}
local rejectedFairyRingDestinations = {}
local ui
local menuInspector
local settings = {}
local activeCharacterName = nil
local unlockedLodestones = nil
local unlockedOrthenDevices = nil
local orthenUnlockState = "unavailable"
local castableSpellbookTeleports = {}
local spellbookScanTick = 0
local spellbookScanState = nil
local linkRequirements = {}
local routeDebugEnabled = RouteDebug ~= nil

local SEARCH_EXPANSIONS_PER_FRAME = 256
local ROUTE_DATA_WARMUP_PER_FRAME = 64
local MAX_ROUTE_SEARCH_ATTEMPTS = 2
local MAX_AUTOMATIC_RETRY_VISITED_TILES = 20000
local TARGET_SNAP_RADIUS = 8
local BREADCRUMB_RENDER_RADIUS = 104
local PUBLIC_VISUAL_OPTIONS = {
    colour = true,
    opacity = true,
    ignoreDepth = true,
}
local RECALCULATE_DISTANCE = 10
local DESTINATION_CLEAR_RADIUS = 3
local TELEPORT_DISTANCE_STORAGE_KEY = "minimumTeleportDistance"
local MAXIMUM_TELEPORT_DISTANCE_SETTING = 250

local BOOLEAN_SETTING_DEFAULTS = {
    useLodestones = true,
    useSpellbookTeleports = true,
    useBoatTransports = true,
    useCharterShips = false,
    useSpiritTrees = true,
    useFairyRings = true,
    useOrthenDevices = true,
    useMagicCarpets = true,
}

local function storedBoolean(key, default)
    local value = PersistentDB:GetBool(key)
    if type(value) == "boolean" then return value end
    return default
end

for name, default in pairs(BOOLEAN_SETTING_DEFAULTS) do
    settings[name] = storedBoolean(name, default)
end

local minimumTeleportDistance = PersistentDB:GetInt(TELEPORT_DISTANCE_STORAGE_KEY)
minimumTeleportDistance = math.max(0, math.min(
    MAXIMUM_TELEPORT_DISTANCE_SETTING,
    math.tointeger(tonumber(minimumTeleportDistance) or 0) or 0
))

local worldMap
local worldMapMenu


local function setStatus(status)
    if ui then
        ui:SetStatus(status)
    end
end

local function updateCalculationIndicator()
    if ui then
        ui:SetPathCalculationActive(
            pendingRouteSearch ~= nil
                or searchJob ~= nil
                or apiSearchJob ~= nil
        )
    end
end

local function setFailure(status)
    updateCalculationIndicator()
    setStatus(status)
    if ui then ui:ShowFailure(status) end
end

local function routeDebug(message)
    if routeDebugEnabled
        and RouteDebug
        and type(RouteDebug.Log) == "function" then
        RouteDebug:Log(message)
    end
end

local function routeDebugf(format, ...)
    if routeDebugEnabled then
        routeDebug(string.format(format, ...))
    end
end

local function resetRouteDebug()
    if routeDebugEnabled
        and RouteDebug
        and type(RouteDebug.Reset) == "function" then
        RouteDebug:Reset()
    end
end

function PluginDependencyUpdate(info)
    if info.pluginIdentifier ~= "RouteDebug" then return end
    routeDebugEnabled = info.enabled == true
    resetRouteDebug()
end

local function playerEntity()
    if not Player.IsAvailable() then
        return nil
    end
    local player = Player.GetEntity()
    if not player or not player.isValid then
        return nil
    end
    return player
end

-- Region-source lookups can briefly return nil while an instance transition is
-- settling. Retain mappings for physical 8x8 zones once the client confirms
-- them, so all route state stays in stable source space through that gap.
local regionSourcesByPhysicalZone = {}

local function regionZoneKey(coordinate)
    return table.concat({
        coordinate.level,
        coordinate.x // 8,
        coordinate.z // 8,
    }, ":")
end

local function sourceWorldCoordinate(coordinate)
    if not coordinate or type(World) ~= "table"
        or type(World.IsAvailable) ~= "function"
        or type(World.IsRegion) ~= "function"
        or type(World.GetRegionSourceForCoordGrid) ~= "function" then
        return coordinate, true
    end
    local key = regionZoneKey(coordinate)
    local source
    local worldAvailable = World.IsAvailable()
    local isRegion = worldAvailable and World.IsRegion()
    if isRegion then
        source = World.GetRegionSourceForCoordGrid(coordinate)
        if source then
            regionSourcesByPhysicalZone[key] = {
                x = source.x,
                z = source.z,
                level = source.level,
            }
        end
    end
    source = source or regionSourcesByPhysicalZone[key]
    if not source then
        -- Static-world coordinates are already in source space. An unavailable
        -- world or an active region without a mapping is transitional instead.
        return coordinate, worldAvailable and not isRegion
    end
    return Coordinates.FromAbsolute(
        source.x + coordinate.x % 8,
        source.z + coordinate.z % 8,
        source.level
    ), true
end

local function regionCoordinateForSource(coordinate, regionCoordinate, sourceCoordinate)
    if not coordinate or not regionCoordinate or not sourceCoordinate
        or (regionCoordinate.x == sourceCoordinate.x
            and regionCoordinate.z == sourceCoordinate.z) then
        return coordinate
    end
    local candidate = Coordinates.FromAbsolute(
        coordinate.x + regionCoordinate.x - sourceCoordinate.x,
        coordinate.z + regionCoordinate.z - sourceCoordinate.z,
        regionCoordinate.level
    )
    local resolved, mappingReady = sourceWorldCoordinate(candidate)
    if mappingReady
        and resolved.x == coordinate.x and resolved.z == coordinate.z
        and resolved.level == coordinate.level then
        return candidate
    end
    return nil
end

local function playerCoordinate()
    local player = playerEntity()
    if not player then return nil end
    -- routeEnd is the server-backed destination of the player's current
    -- movement route. Using it prevents breadcrumbs that the server has
    -- already accepted as traversed from lingering ahead of the player model.
    local coordinate, mappingReady = sourceWorldCoordinate(
        player.routeEnd or player.coordGrid)
    return mappingReady and coordinate or nil
end

local function physicalPlayerCoordinate()
    local player = playerEntity()
    if not player then return nil end
    local coordinate, mappingReady = sourceWorldCoordinate(player.coordGrid)
    return mappingReady and coordinate or nil
end

local function updateDestinationHint(player, sourcePlayer)
    -- Map targets remain in source space even when the in-world arrow is region-mapped.
    worldMap:SetPath(destination, route, routeTransitions, routeCursor)
    if not destination or not World.IsAvailable() then
        DestinationHint.Clear()
        return
    end
    player = player or playerEntity()
    if not player then
        DestinationHint.Clear()
        return
    end
    if not sourcePlayer then
        local mappingReady
        sourcePlayer, mappingReady = sourceWorldCoordinate(player.coordGrid)
        if not mappingReady then
            DestinationHint.Clear()
            return
        end
    end
    DestinationHint.Set(regionCoordinateForSource(
        destination, player.coordGrid, sourcePlayer))
end

local function updateCharacter()
    local player = playerEntity()
    local characterName = player and player.displayName or nil
    if type(characterName) ~= "string" or characterName == "" then return false end
    if characterName == activeCharacterName then return false end

    activeCharacterName = characterName
    unlockedLodestones = nil
    unlockedOrthenDevices = nil
    orthenUnlockState = "unavailable"
    castableSpellbookTeleports = {}
    spellbookScanState = nil
    return true
end

local function sameUnlocks(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for name, value in pairs(left) do
        if value == true and right[name] ~= true then return false end
    end
    for name, value in pairs(right) do
        if value == true and left[name] ~= true then return false end
    end
    return true
end

local function refreshSpellbookTeleports()
    local detectedSpells, detectedState =
        SpellbookScanner.ReadCastable(spellbookDestinations)
    local spellsChanged = false
    if detectedState == "live" and type(detectedSpells) == "table" then
        spellsChanged = not sameUnlocks(
            castableSpellbookTeleports, detectedSpells)
        castableSpellbookTeleports = detectedSpells
    end
    spellbookScanState = detectedState
    return spellsChanged
end

local function refreshLodestoneUnlocks()
    local detectedUnlocks = Lodestones.ReadUnlocks()
    if detectedUnlocks == nil then return false end
    local changed = not sameUnlocks(unlockedLodestones, detectedUnlocks)
    unlockedLodestones = detectedUnlocks
    return changed
end

local function refreshOrthenDeviceUnlocks()
    local detectedUnlocks, detectedState = OrthenDevices.ReadUnlocks()
    orthenUnlockState = detectedState or "unavailable"
    if detectedUnlocks == nil then return false end
    local changed = not sameUnlocks(unlockedOrthenDevices, detectedUnlocks)
    unlockedOrthenDevices = detectedUnlocks
    return changed
end

local function closestPointOnRoute(routeCoordinates, coordinate, indexByPacked)
    if not coordinate or #routeCoordinates == 0 then return nil, math.huge end
    local exactIndex = indexByPacked and indexByPacked[coordinate:ToPacked()]
    if exactIndex then return exactIndex, 0 end

    local bestIndex = 1
    local bestDistance = math.huge
    for index, routeCoordinate in ipairs(routeCoordinates) do
        if coordinate.level == routeCoordinate.level then
            local distance = math.max(
                math.abs(coordinate.x - routeCoordinate.x),
                math.abs(coordinate.z - routeCoordinate.z)
            )
            -- Several trail tiles can be the same number of walking steps
            -- from the player (especially alongside a diagonal or straight
            -- section). Prefer the later one so an equally short correction
            -- rejoins closer to the destination instead of backtracking.
            if distance < bestDistance
                or (distance == bestDistance and index > bestIndex) then
                bestIndex = index
                bestDistance = distance
            end
        end
    end
    return bestIndex, bestDistance
end

local function closestRoutePoint(coordinate)
    return closestPointOnRoute(route, coordinate, routeIndexByPacked)
end

local function updateRouteCursor(coordinate)
    local bestIndex, bestDistance = closestRoutePoint(coordinate)
    if not bestIndex then return end
    routeCursor = bestIndex
    routeCursorDistance = bestDistance
    routeCursorExact = bestDistance == 0
end

local function updateTransportInstruction(
    routeCoordinates, transitions, cursor, coordinate)
    for index = cursor + 1, #routeCoordinates do
        local transition = transitions and transitions[index]
            or routeCoordinates[index].transition
        if transition and (transition.transportID or transition.instruction) then
            if transition.kind == "Lodestone teleport" then
                ui:SetLodestoneInstruction(transition.name)
            elseif (transition.instructionRadius or transition.interactionRadius)
                and (not coordinate
                    or coordinate.level ~= transition.originLevel
                    or math.max(
                        math.abs(coordinate.x - transition.originX),
                        math.abs(coordinate.z - transition.originZ)
                    ) > (transition.instructionRadius
                        or transition.interactionRadius)) then
                ui:ClearLodestoneInstruction()
            else
                ui:SetTransportInstruction(transition.instruction or transition.name)
            end
            return true
        end
    end
    ui:ClearLodestoneInstruction()
    return false
end

local function updateRouteStatus(coordinate)
    if searchJob or #route == 0 then return end
    local hasTransport = updateTransportInstruction(
        route, routeTransitions, routeCursor, coordinate)
    local tilesRemaining = math.max(0, #route - routeCursor) + routeCursorDistance
    if hasTransport then
        setStatus(string.format(
            "%d tiles remaining · transport route",
            tilesRemaining
        ))
        return
    end
    if routeCursorExact and routeCursor == #route then
        setStatus("Destination reached.")
    else
        setStatus(string.format("%d tiles remaining · collision-aware route", tilesRemaining))
    end
end

local function beginRouteSearch(isRetry, reason)
    routeDebugf("begin route search: retry=%s reason=%s",
        tostring(isRetry == true), tostring(reason or "unspecified"))
    updateCharacter()
    refreshLodestoneUnlocks()
    refreshOrthenDeviceUnlocks()
    refreshSpellbookTeleports()
    linkRequirements = LinkRequirements.Read()
    if routeDebugEnabled then
        local orthenNames = {}
        for name, available in pairs(unlockedOrthenDevices or {}) do
            if available == true then orthenNames[#orthenNames + 1] = name end
        end
        table.sort(orthenNames)
        routeDebugf(
            "Orthen devices: enabled=%s state=%s unlocked=%s",
            tostring(settings.useOrthenDevices),
            tostring(orthenUnlockState),
            #orthenNames > 0 and table.concat(orthenNames, ",") or "none")
        routeDebug("link requirements: "
            .. LinkRequirements.Describe(linkRequirements))
    end
    if not isRetry then
        routeSearchAttempt = 0
        rejectedFairyRingOrigins = {}
        rejectedFairyRingDestinations = {}
    end
    waitingForPlayerPosition = false
    searchJob = nil
    route = {}
    routeIndexByPacked = {}
    routeTransitions = {}
    routeCursor = 1
    routeCursorExact = true
    routeCursorDistance = 0
    worldMap:SetPath(destination, route, routeTransitions, routeCursor)
    ui:ClearLodestoneInstruction()
    if not destination then
        return
    end

    if not RoutePlanner.WarmStep(1) then
        pendingRouteSearch = { isRetry = isRetry == true }
        updateCalculationIndicator()
        setStatus("Preparing route data...")
        return
    end
    pendingRouteSearch = nil

    local playerCoord = physicalPlayerCoordinate()
    if not playerCoord then
        waitingForPlayerPosition = true
        setStatus("Waiting for the player position...")
        return
    end

    local startX, startZ = Coordinates.Absolute(playerCoord)
    local targetX, targetZ = Coordinates.Absolute(destination)
    routeDebugf(
        "search attempt %d: (%d,%d,%d) -> (%d,%d,%d)",
        routeSearchAttempt + 1,
        startX,
        startZ,
        playerCoord.level,
        targetX,
        targetZ,
        destination.level)
    local targetHasCollision = Collision.HasMapSquare(targetX, targetZ)
    if not Collision.HasMapSquare(startX, startZ)
        or not targetHasCollision then
        setFailure("No static collision data is available for this area.")
        return
    end
    local collisionOptions = { linkRequirements = linkRequirements }
    local player = playerEntity()
    local targetInCurrentSourceRegion = player ~= nil
        and type(World) == "table"
        and type(World.IsAvailable) == "function"
        and type(World.IsRegion) == "function"
        and World.IsAvailable()
        and World.IsRegion()
        and regionCoordinateForSource(
            destination, player.coordGrid, playerCoord) ~= nil

    local job, routeError = RoutePlanner.Start(
        startX,
        startZ,
        playerCoord.level,
        targetX,
        targetZ,
        destination.level,
        {
        useLodestones = settings.useLodestones,
        unlockedLodestones = unlockedLodestones or {},
        useSpellbookTeleports = settings.useSpellbookTeleports,
        useBoatTransports = settings.useBoatTransports,
        useCharterShips = settings.useCharterShips,
        useSpiritTrees = settings.useSpiritTrees,
        useFairyRings = settings.useFairyRings,
        useOrthenDevices = settings.useOrthenDevices,
        useMagicCarpets = settings.useMagicCarpets,
        availableOrthenDevices = unlockedOrthenDevices or {},
        excludedFairyRingOrigins = rejectedFairyRingOrigins,
        excludedFairyRingDestinations = rejectedFairyRingDestinations,
        availableSpellbookTeleports = castableSpellbookTeleports,
        -- The distance setting is a preference, not a connectivity rule. If
        -- the walking-only attempt fails, allow the retry to consider all
        -- enabled teleports regardless of straight-line distance.
        minimumTeleportDistance = isRetry and 0 or minimumTeleportDistance,
        -- A destination copied into the active instance can be walked to using
        -- its stable source coordinates even when map-feature labels are absent.
        -- Retry without this preference if collision proves it disconnected.
        preferDirectWalking = not isRetry and targetInCurrentSourceRegion,
        nearestTargetRadius = TARGET_SNAP_RADIUS,
        targetBlocked = targetHasCollision
            and Collision.NeighborMask(
                targetX, targetZ, destination.level, collisionOptions) == 0,
        neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level, collisionOptions)
        end,
        debugLog = routeDebugEnabled and routeDebug or nil,
        linkRequirements = linkRequirements,
    })
    if not job then
        setFailure(routeError)
        return
    end

    routeSearchAttempt = routeSearchAttempt + 1
    searchJob = {
        pathfinder = job,
        attempt = routeSearchAttempt,
    }
    updateCalculationIndicator()
    if job.transport then
        setStatus(string.format("Calculating route via %s...", job.transport.name))
    elseif job.linkCount > 0 then
        setStatus(string.format("Calculating route through %d map link%s...", job.linkCount, job.linkCount == 1 and "" or "s"))
    else
        setStatus("Calculating collision-aware route...")
    end
end

local function advanceRouteSearch()
    local routeDataReady = RoutePlanner.WarmStep(ROUTE_DATA_WARMUP_PER_FRAME)
    if pendingRouteSearch then
        if routeDataReady then
            local pending = pendingRouteSearch
            pendingRouteSearch = nil
            beginRouteSearch(pending.isRetry, "map-link data warm-up completed")
        end
        return
    end
    if not searchJob then return end
    local nodes, routeError, done = RoutePlanner.Step(
        searchJob.pathfinder,
        SEARCH_EXPANSIONS_PER_FRAME
    )
    if not done then
        setStatus(string.format(
            "Calculating collision-aware route... %d tiles checked",
            searchJob.pathfinder.visited or 0
        ))
        return
    end

    local completedSearch = searchJob
    searchJob = nil
    if not nodes then
        route = {}
        local failedTransport = completedSearch.pathfinder.transport
        local retryLimit = MAX_ROUTE_SEARCH_ATTEMPTS
        if failedTransport and failedTransport.id == "fairy_rings" then
            retryLimit = 8
            if completedSearch.pathfinder.legIndex
                == #completedSearch.pathfinder.legs
                and failedTransport.destinationCode then
                rejectedFairyRingDestinations[
                    failedTransport.destinationCode] = true
            elseif failedTransport.originCode then
                rejectedFairyRingOrigins[failedTransport.originCode] = true
            end
        end
        local retryUseful = failedTransport
            and failedTransport.id == "fairy_rings"
            or (completedSearch.pathfinder.visited or 0)
                <= MAX_AUTOMATIC_RETRY_VISITED_TILES
        if completedSearch.attempt < retryLimit
            and retryUseful
            and (routeError == "No walkable route could be found."
                or routeError == "No route found within the search limit.") then
            beginRouteSearch(true, "automatic retry after pathfinding failure")
            if searchJob then
                setStatus("Retrying route with warmed collision data...")
            end
            return
        end
        setFailure(routeError)
        return
    end

    local resolvedTargetX = completedSearch.pathfinder.resolvedTargetX
    local resolvedTargetZ = completedSearch.pathfinder.resolvedTargetZ
    if resolvedTargetX and (resolvedTargetX ~= destination.x
        or resolvedTargetZ ~= destination.z) then
        destination = Coordinates.FromAbsolute(
            resolvedTargetX,
            resolvedTargetZ,
            destination.level
        )
        ui:SetDestination(destination, true)
        updateDestinationHint()
    end

    route = {}
    routeIndexByPacked = {}
    routeTransitions = {}
    for index, node in ipairs(nodes) do
        route[index] = Coordinates.FromAbsolute(node.x, node.z, node.level)
        routeIndexByPacked[route[index]:ToPacked()] = index
        routeTransitions[index] = node.transition
    end

    updateRouteCursor(playerCoordinate())
    worldMap:SetPath(destination, route, routeTransitions, routeCursor)
    updateRouteStatus(physicalPlayerCoordinate())
    updateCalculationIndicator()
end

local function findRoute(coordinate)
    destination = coordinate
    ui:SetDestination(coordinate, false)
    beginRouteSearch(false, "new native world-map destination selected")
    updateDestinationHint()
end

local function clearRoute()
    destination = nil
    DestinationHint.Clear()
    worldMap:SetPath(nil)
    waitingForPlayerPosition = false
    route = {}
    routeIndexByPacked = {}
    routeTransitions = {}
    routeCursor = 1
    routeCursorExact = true
    routeCursorDistance = 0
    searchJob = nil
    routeSearchAttempt = 0
    pendingRouteSearch = nil
    rejectedFairyRingOrigins = {}
    rejectedFairyRingDestinations = {}
    resetRouteDebug()
    ui:ClearPin()
    ui:ClearLodestoneInstruction()
    updateCalculationIndicator()
    setStatus("Route cleared.")
end

local function updateDestinationLifecycle()
    if not destination then return end
    if not playerEntity() then
        clearRoute()
    elseif not World.IsAvailable() then
        DestinationHint.Clear()
    elseif waitingForPlayerPosition and physicalPlayerCoordinate() then
        beginRouteSearch(false, "player position became available")
        updateDestinationHint()
    end
end

local function setBooleanSetting(name, enabled, routeReason)
    settings[name] = enabled
    PersistentDB:SetBool(name, enabled)
    if routeReason and destination then beginRouteSearch(false, routeReason) end
end

ui = RoutefinderUI.new({
    onClear = clearRoute,
    onInspectWorldMapMenu = function()
        menuInspector:Arm()
        ui:SetMenuInspectionStatus("Open the map and hover the player pin, then press Ctrl+Shift+F8. Pan/zoom and press again. Close the map to stop.")
    end,
    onLodestonesChanged = function(enabled)
        setBooleanSetting("useLodestones", enabled, "lodestone setting changed")
    end,
    getUseLodestones = function() return settings.useLodestones end,
    getUseSpellbookTeleports = function() return settings.useSpellbookTeleports end,
    onSpellbookTeleportsChanged = function(enabled)
        setBooleanSetting(
            "useSpellbookTeleports", enabled, "spellbook setting changed")
    end,
    getUseBoatTransports = function() return settings.useBoatTransports end,
    onBoatTransportsChanged = function(enabled)
        setBooleanSetting("useBoatTransports", enabled, "boat setting changed")
    end,
    getUseCharterShips = function() return settings.useCharterShips end,
    onCharterShipsChanged = function(enabled)
        setBooleanSetting("useCharterShips", enabled, "charter-ship setting changed")
    end,
    getUseSpiritTrees = function() return settings.useSpiritTrees end,
    onSpiritTreesChanged = function(enabled)
        setBooleanSetting("useSpiritTrees", enabled, "spirit-tree setting changed")
    end,
    getUseFairyRings = function() return settings.useFairyRings end,
    onFairyRingsChanged = function(enabled)
        setBooleanSetting("useFairyRings", enabled, "fairy-ring setting changed")
    end,
    getUseOrthenDevices = function() return settings.useOrthenDevices end,
    onOrthenDevicesChanged = function(enabled)
        setBooleanSetting(
            "useOrthenDevices", enabled, "Orthen-device setting changed")
    end,
    getUseMagicCarpets = function() return settings.useMagicCarpets end,
    onMagicCarpetsChanged = function(enabled)
        setBooleanSetting(
            "useMagicCarpets", enabled, "magic-carpet setting changed")
    end,
    getMinimumTeleportDistance = function()
        return minimumTeleportDistance
    end,
    onMinimumTeleportDistanceChanged = function(value)
        minimumTeleportDistance = math.max(0, math.min(
            MAXIMUM_TELEPORT_DISTANCE_SETTING,
            math.tointeger(tonumber(value) or 0) or 0
        ))
        PersistentDB:SetInt(TELEPORT_DISTANCE_STORAGE_KEY, minimumTeleportDistance)
        if destination then beginRouteSearch(false, "minimum teleport distance changed") end
    end,
    getPlayerEntity = playerEntity,
})

worldMap = WorldMap.new(findRoute)
worldMapMenu = WorldMapMenu.new(clearRoute, function() return destination ~= nil end)

menuInspector = WorldMapInspector.new(function(index)
    ui:SetMenuInspectionStatus(string.format(
        "Captured map state #%d. Keep the map open; Ctrl+Shift+F8 captures again. Copy the console log.", index))
end, function()
    ui:SetMenuInspectionStatus("Map inspection stopped. Click Inspect world map to start another session.")
end, function()
    return worldMap:GetDiagnostic()
end)

local ShortestPath = {}

local publicEventClearers = {}

local function newPublicEvent(name)
    local listeners = {}
    local event = {}

    function event.Subscribe(callback)
        if type(callback) ~= "function" then
            return nil, "A callback function is required."
        end
        for _, subscribed in ipairs(listeners) do
            if subscribed == callback then return true end
        end
        listeners[#listeners + 1] = callback
        return true
    end

    function event.Unsubscribe(callback)
        for index, subscribed in ipairs(listeners) do
            if subscribed == callback then
                table.remove(listeners, index)
                return true
            end
        end
        return false
    end

    local function emit(payload)
        local snapshot = {}
        for index, callback in ipairs(listeners) do snapshot[index] = callback end
        for _, callback in ipairs(snapshot) do
            local succeeded, callbackError = pcall(callback, payload)
            if not succeeded then
                pcall(log, string.format(
                    "[shortestpath] %s subscriber failed: %s",
                    name,
                    tostring(callbackError)
                ))
            end
        end
    end

    publicEventClearers[#publicEventClearers + 1] = function()
        listeners = {}
    end
    return event, emit
end

ShortestPath.Events = {}
local emitRouteStarted
local emitRouteReady
local emitRouteFailed
local emitRouteCleared
local emitDestinationReached
ShortestPath.Events.RouteStarted, emitRouteStarted =
    newPublicEvent("RouteStarted")
ShortestPath.Events.RouteReady, emitRouteReady =
    newPublicEvent("RouteReady")
ShortestPath.Events.RouteFailed, emitRouteFailed =
    newPublicEvent("RouteFailed")
ShortestPath.Events.RouteCleared, emitRouteCleared =
    newPublicEvent("RouteCleared")
ShortestPath.Events.DestinationReached, emitDestinationReached =
    newPublicEvent("DestinationReached")

local function copyCoordinate(coordinate)
    if not coordinate then return nil end
    return {
        x = coordinate.x,
        z = coordinate.z,
        level = coordinate.level,
    }
end

local function apiEventPayload()
    if not apiRequest then return nil end
    return {
        routeID = apiRequest.routeID,
        start = copyCoordinate(apiRequest.start),
        destination = copyCoordinate(apiRequest.destination),
        resolvedDestination = copyCoordinate(apiRequest.resolvedDestination),
    }
end

local function deactivateApiRoute(clearReason)
    local clearedPayload = clearReason and apiEventPayload() or nil
    apiSearchJob = nil
    apiPathRoute = nil
    apiHintRoute = nil
    apiVisualOptions = nil
    apiDrawPath = true
    apiRequest = nil
    updateCalculationIndicator()
    if not destination then ui:ClearLodestoneInstruction() end
    if clearedPayload then
        clearedPayload.reason = clearReason
        emitRouteCleared(clearedPayload)
    end
end

-- Starts a core-owned path from start to destination. Search scheduling,
-- drawing, transport hints, traversal tracking, and cleanup are all handled by
-- this plugin; options only customise breadcrumb presentation.
function ShortestPath.Start(startCoordinate, targetCoordinate, options)
    if not startCoordinate or not targetCoordinate then
        return nil, "A start and destination coordinate are required."
    end
    options = options or {}
    local startX, startZ = Coordinates.Absolute(startCoordinate)
    local targetX, targetZ = Coordinates.Absolute(targetCoordinate)
    local targetHasCollision = Collision.HasMapSquare(targetX, targetZ)
    if not Collision.HasMapSquare(startX, startZ)
        or not targetHasCollision then
        return nil, "No static collision data is available for this area."
    end
    updateCharacter()
    refreshLodestoneUnlocks()
    refreshOrthenDeviceUnlocks()
    refreshSpellbookTeleports()
    local plannerLinkRequirements = LinkRequirements.Read()
    local collisionOptions = {
        linkRequirements = plannerLinkRequirements,
    }
    local plannerOptions = {
        useLodestones = settings.useLodestones,
        unlockedLodestones = unlockedLodestones or {},
        useSpellbookTeleports = settings.useSpellbookTeleports,
        useBoatTransports = settings.useBoatTransports,
        useCharterShips = settings.useCharterShips,
        useSpiritTrees = settings.useSpiritTrees,
        useFairyRings = settings.useFairyRings,
        useOrthenDevices = settings.useOrthenDevices,
        useMagicCarpets = settings.useMagicCarpets,
        availableOrthenDevices = unlockedOrthenDevices or {},
        availableSpellbookTeleports = castableSpellbookTeleports,
        minimumTeleportDistance = minimumTeleportDistance,
        nearestTargetRadius = TARGET_SNAP_RADIUS,
        linkRequirements = plannerLinkRequirements,
        debugLog = routeDebugEnabled and routeDebug or nil,
    }
    plannerOptions.neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level, collisionOptions)
    end
    plannerOptions.targetBlocked = targetHasCollision
        and Collision.NeighborMask(
            targetX, targetZ, targetCoordinate.level, collisionOptions) == 0
    local function startPlanner()
        return RoutePlanner.Start(
            startX,
            startZ,
            startCoordinate.level,
            targetX,
            targetZ,
            targetCoordinate.level,
            plannerOptions
        )
    end
    local job, routeError
    if RoutePlanner.WarmStep(1) then
        job, routeError = startPlanner()
    else
        job = {
            apiPendingStart = startPlanner,
            visited = 0,
        }
    end
    if not job then return nil, routeError end
    local replacedPayload = apiEventPayload()
    deactivateApiRoute()
    apiSearchGeneration = apiSearchGeneration + 1
    local routeID = apiSearchGeneration
    job.apiSearchGeneration = routeID
    apiSearchJob = job
    updateCalculationIndicator()
    apiDrawPath = options.drawPath ~= false
    apiVisualOptions = {}
    for key, value in pairs(options) do
        if PUBLIC_VISUAL_OPTIONS[key] then apiVisualOptions[key] = value end
    end
    apiRequest = {
        routeID = routeID,
        start = { x = startX, z = startZ, level = startCoordinate.level },
        destination = {
            x = targetX,
            z = targetZ,
            level = targetCoordinate.level,
        },
    }
    if replacedPayload then
        replacedPayload.reason = "replaced"
        emitRouteCleared(replacedPayload)
    end
    if apiRequest and apiRequest.routeID == routeID then
        emitRouteStarted(apiEventPayload())
    end
    return true
end

function ShortestPath.StartFromPlayer(targetCoordinate, options)
    local coordinate = physicalPlayerCoordinate()
    if not coordinate then return nil, "The player position is not available." end
    return ShortestPath.Start(coordinate, targetCoordinate, options)
end

local function advanceApiSearch()
    local job = apiSearchJob
    if not job then return end
    if job.apiPendingStart then
        if not RoutePlanner.WarmStep(ROUTE_DATA_WARMUP_PER_FRAME) then
            return
        end
        local startPlanner = job.apiPendingStart
        job.apiPendingStart = nil
        local plannerJob, routeError = startPlanner()
        if not plannerJob then
            local failedPayload = apiEventPayload()
            deactivateApiRoute()
            if failedPayload then
                failedPayload.error = tostring(routeError)
                emitRouteFailed(failedPayload)
            end
            log("[shortestpath] API route failed: " .. tostring(routeError))
            return
        end
        for key, value in pairs(plannerJob) do job[key] = value end
    end
    local completedRoute, routeError, done = RoutePlanner.Step(
        job, SEARCH_EXPANSIONS_PER_FRAME)
    if not done then return end
    apiSearchJob = nil
    if completedRoute and job.apiSearchGeneration == apiSearchGeneration then
        apiHintRoute = completedRoute
        if apiDrawPath then apiPathRoute = completedRoute end
        if apiRequest and #completedRoute > 0 then
            apiRequest.resolvedDestination = copyCoordinate(
                completedRoute[#completedRoute])
        end
        local readyPayload = apiEventPayload()
        if readyPayload then
            readyPayload.nodeCount = #completedRoute
            emitRouteReady(readyPayload)
        end
    elseif routeError then
        local failedPayload = apiEventPayload()
        deactivateApiRoute()
        if failedPayload then
            failedPayload.error = tostring(routeError)
            emitRouteFailed(failedPayload)
        end
        log("[shortestpath] API route failed: " .. tostring(routeError))
    end
    updateCalculationIndicator()
end

local function drawBreadcrumbRoute(routeNodes, cursor, cursorExact, visualOptions)
    if type(routeNodes) ~= "table" then
        return nil, "A completed route is required."
    end
    if #routeNodes == 0 then return 0 end

    local player = playerEntity()
    if not player then return nil, "The player position is not available." end
    local playerFloor = player.coordGrid.level
    local sourcePlayer, playerMappingReady = sourceWorldCoordinate(player.coordGrid)
    if not playerMappingReady then
        return nil, "The player region mapping is not available."
    end
    local radiusCentre, routeEndMappingReady = sourceWorldCoordinate(
        player.routeEnd or player.coordGrid)
    if not routeEndMappingReady then
        return nil, "The player route-end mapping is not available."
    end
    if radiusCentre.level ~= sourcePlayer.level then radiusCentre = sourcePlayer end

    if cursor == nil then
        local cursorDistance
        cursor, cursorDistance = closestPointOnRoute(routeNodes, radiusCentre)
        if not cursor then return 0 end
        cursorExact = cursorDistance == 0
    end
    local firstVisibleIndex = cursor + (cursorExact and 1 or 0)
    local drawn = 0
    for index = firstVisibleIndex, #routeNodes do
        local node = routeNodes[index]
        local nodeType = type(node)
        if (nodeType ~= "table" and nodeType ~= "userdata")
            or type(node.x) ~= "number"
            or type(node.z) ~= "number"
            or type(node.level) ~= "number" then
            return nil, string.format("Route node %d is invalid.", index)
        end
        if node.level ~= playerFloor
            or math.max(
                math.abs(node.x - radiusCentre.x),
                math.abs(node.z - radiusCentre.z)
            ) > BREADCRUMB_RENDER_RADIUS then
            break
        end
        local sourceCoordinate = Coordinates.FromAbsolute(node.x, node.z, node.level)
        local displayCoordinate = regionCoordinateForSource(
            sourceCoordinate, player.coordGrid, sourcePlayer)
        if displayCoordinate then
            local breadcrumbOptions = { coordGrid = displayCoordinate }
            for key, value in pairs(visualOptions or {}) do
                breadcrumbOptions[key] = value
            end
            Breadcrumb.Draw(breadcrumbOptions)
            drawn = drawn + 1
        end
    end
    return drawn
end

-- Clears only the path created by the public API. The native-map route remains
-- under the control of its Clear Route action.
function ShortestPath.ClearPath()
    apiSearchGeneration = apiSearchGeneration + 1
    deactivateApiRoute("cleared")
end

Event.ContentLayerReady.Subscribe("routefinder_mount_content", function(event)
    local contentPanel = event.component
    ui:Mount(contentPanel)
end)


Event.Logic.Subscribe("routefinder_advance_route", function(logicEvent)
    ui:AdvanceLogicTick(logicEvent)
    updateDestinationLifecycle()
    local characterChanged = updateCharacter()
    spellbookScanTick = spellbookScanTick + 1
    local spellsChanged = false
    if spellbookScanState ~= "live" or spellbookScanTick % 10 == 1 then
        spellsChanged = refreshSpellbookTeleports()
    end
    local unlocksChanged = refreshLodestoneUnlocks()
    local orthenUnlocksChanged = refreshOrthenDeviceUnlocks()
    local detectedLinkRequirements = LinkRequirements.Read()
    local linkRequirementsChanged = not LinkRequirements.Same(
        detectedLinkRequirements, linkRequirements)
    linkRequirements = detectedLinkRequirements
    if destination and (characterChanged or unlocksChanged
        or orthenUnlocksChanged or spellsChanged
        or linkRequirementsChanged) then
        beginRouteSearch(false, string.format(
            "live transport state changed: character=%s lodestones=%s orthen=%s spells=%s linkRequirements=%s",
            tostring(characterChanged),
            tostring(unlocksChanged),
            tostring(orthenUnlocksChanged),
            tostring(spellsChanged),
            tostring(linkRequirementsChanged)))
    end
    advanceRouteSearch()
    advanceApiSearch()
    if destination then worldMap:SetPath(destination, route, routeTransitions, routeCursor) end
end)

Event.ServerLogic.Subscribe("routefinder_update_route", function()
    local player = playerEntity()
    if not player then
        ui:ClearPlayerPosition()
        DestinationHint.Clear()
        worldMap:SetPath(nil)
        return
    end
    local physicalCoordinate, physicalMappingReady = sourceWorldCoordinate(
        player.coordGrid)
    if not physicalMappingReady then
        DestinationHint.Clear()
        return
    end
    ui:SetPlayerPosition(physicalCoordinate)
    updateDestinationHint(player, physicalCoordinate)
    if apiHintRoute and #apiHintRoute > 0 then
        local apiDestination = apiHintRoute[#apiHintRoute]
        if physicalCoordinate.level == apiDestination.level
            and math.max(
                math.abs(physicalCoordinate.x - apiDestination.x),
                math.abs(physicalCoordinate.z - apiDestination.z)
            ) <= DESTINATION_CLEAR_RADIUS then
            local reachedPayload = apiEventPayload()
            deactivateApiRoute()
            if reachedPayload then
                reachedPayload.position = copyCoordinate(physicalCoordinate)
                emitDestinationReached(reachedPayload)
            end
        end
    end
    if not destination then
        if apiHintRoute then
            local apiCursorCoordinate, routeEndMappingReady = sourceWorldCoordinate(
                player.routeEnd or player.coordGrid)
            if routeEndMappingReady then
                local apiCursor = closestPointOnRoute(
                    apiHintRoute, apiCursorCoordinate)
                if apiCursor then
                    updateTransportInstruction(
                        apiHintRoute, nil, apiCursor, physicalCoordinate)
                end
            end
        end
        return
    end
    if physicalCoordinate.level == destination.level
        and math.max(
            math.abs(physicalCoordinate.x - destination.x),
            math.abs(physicalCoordinate.z - destination.z)
        ) <= DESTINATION_CLEAR_RADIUS then
        clearRoute()
        ui:ShowDestinationReached()
        return
    end
    local trueCoordinate, routeEndMappingReady = sourceWorldCoordinate(
        player.routeEnd or player.coordGrid)
    if not routeEndMappingReady then return end
    local previousCursor = routeCursor
    local previousExact = routeCursorExact
    local previousCursorDistance = routeCursorDistance
    updateRouteCursor(trueCoordinate)
    worldMap:SetPath(destination, route, routeTransitions, routeCursor)
    local _, physicalDistance = closestRoutePoint(physicalCoordinate)
    if routeDebugEnabled
        and RouteDebug
        and type(RouteDebug.Realtime) == "function" then
        RouteDebug:Realtime({
            rawPhysical = player.coordGrid,
            physical = physicalCoordinate,
            rawRouteEnd = player.routeEnd,
            routeEnd = trueCoordinate,
            routeNodes = #route,
            previousCursor = previousCursor,
            cursor = routeCursor,
            previousExact = previousExact,
            exact = routeCursorExact,
            previousCursorDistance = previousCursorDistance,
            cursorDistance = routeCursorDistance,
            physicalDistance = physicalDistance,
        })
    end
    if #route > 0 and physicalDistance >= RECALCULATE_DISTANCE then
        if routeDebugEnabled
            and RouteDebug
            and type(RouteDebug.Recalculation) == "function" then
            RouteDebug:Recalculation({
                physicalDistance = physicalDistance,
                threshold = RECALCULATE_DISTANCE,
                physical = physicalCoordinate,
                cursor = routeCursor,
                routeNodes = #route,
            })
        end
        beginRouteSearch(false, "player is at least 10 tiles from the active route")
        return
    end
    updateRouteStatus(physicalCoordinate)
end)

Event.Draw.Subscribe("routefinder_draw_breadcrumbs", function(drawEvent)
    Breadcrumb.BeginFrame(drawEvent and drawEvent.timeDeltaSecs)
    drawBreadcrumbRoute(route, routeCursor, routeCursorExact)
    if apiPathRoute then
        drawBreadcrumbRoute(apiPathRoute, nil, nil, apiVisualOptions)
    end
end)

function PluginShutdown()
    DestinationHint.Clear()
    Event.ContentLayerReady.Unsubscribe("routefinder_mount_content")
    Event.Logic.Unsubscribe("routefinder_advance_route")
    Event.ServerLogic.Unsubscribe("routefinder_update_route")
    Event.Draw.Unsubscribe("routefinder_draw_breadcrumbs")
    worldMapMenu:Destroy()
    worldMap:Destroy()
    menuInspector:Destroy()
    apiSearchJob = nil
    apiPathRoute = nil
    apiHintRoute = nil
    apiVisualOptions = nil
    apiRequest = nil
    for _, clearListeners in ipairs(publicEventClearers) do clearListeners() end
    Breadcrumb.Reset()
    ui:Destroy()
end

return ShortestPath

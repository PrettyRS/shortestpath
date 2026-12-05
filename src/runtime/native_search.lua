local Coordinates = require("src/coordinates")
local Collision = require("src/collision")
local RoutePlanner = require("src/route_planner")
local PlannerOptions = require("src/runtime/planner_options")
local PlayerSpace = require("src/runtime/player_space")
local Search = {}

local SEARCH_EXPANSIONS_PER_FRAME = 256
local ROUTE_DATA_WARMUP_PER_FRAME = 64
local MAX_ROUTE_SEARCH_ATTEMPTS = 2
local MAX_AUTOMATIC_RETRY_VISITED_TILES = 20000
function Search.Begin(native, isRetry, reason)
    native.debug:Logf(
        "begin route search: retry=%s reason=%s",
        tostring(isRetry == true),
        tostring(reason or "unspecified")
    )
    native.availability:UpdateCharacter()
    native.availability:RefreshLodestones()
    native.availability:RefreshOrthen()
    native.availability:RefreshSpellbook()
    native.availability.items:Refresh(true, native.settings.values.useItemTeleports)
    native.availability.unlocks.linkRequirements = native.availability:ReadLinkRequirements()
    native.debug:DescribeTransportState(native.settings, native.availability.unlocks)
    if not isRetry then
        native.attempt = 0
        native.rejectedFairyRingOrigins = {}
        native.rejectedFairyRingDestinations = {}
    end
    native.waitingForPlayerPosition = false
    native.searchJob = nil
    native.path:Reset()
    native.worldMap:SetPath(native.destination, native.path.nodes, native.path.transitions, native.path.cursor)
    native.ui:ClearLodestoneInstruction()
    if not native.destination then
        return
    end

    if not RoutePlanner.WarmStep(1) then
        native.pendingRouteSearch = { isRetry = isRetry == true }
        native:NotifySearchState()
        return
    end
    native.pendingRouteSearch = nil

    local playerCoord = native.space:PhysicalCoordinate()
    if not playerCoord then
        native.waitingForPlayerPosition = true
        return
    end

    local startX, startZ = Coordinates.Absolute(playerCoord)
    local targetX, targetZ = Coordinates.Absolute(native.destination)
    native.debug:Logf(
        "search attempt %d: (%d,%d,%d) -> (%d,%d,%d)",
        native.attempt + 1,
        startX,
        startZ,
        playerCoord.level,
        targetX,
        targetZ,
        native.destination.level
    )
    local targetHasCollision = Collision.HasMapSquare(targetX, targetZ)
    if not Collision.HasMapSquare(startX, startZ) or not targetHasCollision then
        native:SetFailure("No static collision data is available for this area.")
        return
    end
    local player = PlayerSpace.PlayerEntity()
    local targetInCurrentSourceRegion = player ~= nil
        and type(World) == "table"
        and type(World.IsAvailable) == "function"
        and type(World.IsRegion) == "function"
        and World.IsAvailable()
        and World.IsRegion()
        and native.space:RegionCoordinateForSource(native.destination, player.coordGrid, playerCoord) ~= nil

    local options = PlannerOptions.Common(
        native.settings,
        native.availability,
        native.availability.unlocks.linkRequirements,
        native.debug:Sink()
    )
    options.excludedFairyRingOrigins = native.rejectedFairyRingOrigins
    options.excludedFairyRingDestinations = native.rejectedFairyRingDestinations
    options.minimumTeleportDistance = isRetry and 0 or native.settings.minimumTeleportDistance
    options.preferDirectWalking = not isRetry and targetInCurrentSourceRegion
    PlannerOptions.WithCollision(
        options,
        targetX,
        targetZ,
        native.destination.level,
        targetHasCollision,
        native.availability.unlocks.linkRequirements
    )
    local job, routeError =
        RoutePlanner.Start(startX, startZ, playerCoord.level, targetX, targetZ, native.destination.level, options)
    if not job then
        native:SetFailure(routeError)
        return
    end

    native.attempt = native.attempt + 1
    native.searchJob = {
        pathfinder = job,
        attempt = native.attempt,
    }
    native:NotifySearchState()
end

function Search.Advance(native)
    local routeDataReady = RoutePlanner.WarmStep(ROUTE_DATA_WARMUP_PER_FRAME)
    if native.pendingRouteSearch then
        if routeDataReady then
            local pending = native.pendingRouteSearch
            native.pendingRouteSearch = nil
            Search.Begin(native, pending.isRetry, "map-link data warm-up completed")
        end
        return
    end
    if not native.searchJob then return end
    local nodes, routeError, done = RoutePlanner.Step(native.searchJob.pathfinder, SEARCH_EXPANSIONS_PER_FRAME)
    if not done then return end

    local completedSearch = native.searchJob
    native.searchJob = nil
    if not nodes then
        native.path:Reset()
        local failedTransport = completedSearch.pathfinder.transport
        local retryLimit = MAX_ROUTE_SEARCH_ATTEMPTS
        if failedTransport and failedTransport.id == "fairy_rings" then
            retryLimit = 8
            if
                completedSearch.pathfinder.legIndex == #completedSearch.pathfinder.legs
                and failedTransport.destinationCode
            then
                native.rejectedFairyRingDestinations[failedTransport.destinationCode] = true
            elseif failedTransport.originCode then
                native.rejectedFairyRingOrigins[failedTransport.originCode] = true
            end
        end
        local retryUseful = failedTransport and failedTransport.id == "fairy_rings"
            or (completedSearch.pathfinder.visited or 0) <= MAX_AUTOMATIC_RETRY_VISITED_TILES
        if
            completedSearch.attempt < retryLimit
            and retryUseful
            and (
                routeError == "No walkable route could be found."
                or routeError == "No route found within the search limit."
            )
        then
            Search.Begin(native, true, "automatic retry after pathfinding failure")
            return
        end
        native:SetFailure(routeError)
        return
    end

    local resolvedTargetX = completedSearch.pathfinder.resolvedTargetX
    local resolvedTargetZ = completedSearch.pathfinder.resolvedTargetZ
    if resolvedTargetX and (resolvedTargetX ~= native.destination.x or resolvedTargetZ ~= native.destination.z) then
        native.destination = Coordinates.FromAbsolute(resolvedTargetX, resolvedTargetZ, native.destination.level)
        native:UpdateHint()
    end

    native.path:Load(nodes)

    native.path:UpdateCursor(native.space:PlayerCoordinate())
    native.deps.updateItemProgress(native.space:PhysicalCoordinate())
    native.worldMap:SetPath(native.destination, native.path.nodes, native.path.transitions, native.path.cursor)
    native:UpdateInstruction(native.space:PhysicalCoordinate())
    native:NotifySearchState()
end

return Search

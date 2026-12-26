local DestinationHint = require("src/ui/destination_hint")
local PlayerSpace = require("src/player/space")
local RouteState = require("src/routing/state")
local Presentation = require("src/ui/route_presentation")
local Search = require("src/routing/native_search")
local DESTINATION_CLEAR_RADIUS = 3
local RECALCULATE_DISTANCE = 10
local NativeRoute = {}
NativeRoute.__index = NativeRoute

function NativeRoute.new(deps)
    return setmetatable({
        deps = deps,
        ui = deps.ui,
        worldMap = deps.worldMap,
        space = deps.space,
        settings = deps.settings,
        availability = deps.availability,
        debug = deps.debug,
        destination = nil,
        searchJob = nil,
        pendingRouteSearch = nil,
        attempt = 0,
        waitingForPlayerPosition = false,
        rejectedFairyRingOrigins = {},
        rejectedFairyRingDestinations = {},
        path = RouteState.new(),
    }, NativeRoute)
end

function NativeRoute:NotifySearchState() self.deps.onSearchStateChanged() end
function NativeRoute:SetFailure(message)
    self:NotifySearchState()
    self.ui:ShowFailure(message)
end
function NativeRoute:Begin(isRetry, reason) return Search.Begin(self, isRetry, reason) end
function NativeRoute:Advance() return Search.Advance(self) end
function NativeRoute:IsCalculating() return self.pendingRouteSearch ~= nil or self.searchJob ~= nil end
function NativeRoute:HasDestination() return self.destination ~= nil end
function NativeRoute:DrawState() return self.path.nodes, self.path.cursor, self.path.cursorExact end
function NativeRoute:PushPath()
    self.worldMap:SetPath(self.destination, self.path.nodes, self.path.transitions, self.path.cursor)
end

function NativeRoute:UpdateHint(player, sourcePlayer)
    -- Map targets remain in source space even when the in-world arrow is region-mapped.
    self.worldMap:SetPath(self.destination, self.path.nodes, self.path.transitions, self.path.cursor)
    if not self.destination or not World.IsAvailable() then
        DestinationHint.Clear()
        return
    end
    player = player or PlayerSpace.PlayerEntity()
    if not player then
        DestinationHint.Clear()
        return
    end
    if not sourcePlayer then
        local mappingReady
        sourcePlayer, mappingReady = self.space:ToSource(player.coordGrid)
        if not mappingReady then
            DestinationHint.Clear()
            return
        end
    end
    DestinationHint.Set(self.space:RegionCoordinateForSource(self.destination, player.coordGrid, sourcePlayer))
end
function NativeRoute:UpdateInstruction(coordinate)
    if not self.searchJob and #self.path.nodes > 0 then
        Presentation.UpdateInstruction(
            self.ui,
            self.availability.items.available,
            self.path.nodes,
            self.path.transitions,
            self.path.cursor,
            coordinate,
            self.path.itemProgress
        )
    end
end

function NativeRoute:Find(coordinate)
    self.destination = coordinate
    self:Begin(false, "new native world-map destination selected")
    self:UpdateHint()
end

function NativeRoute:Clear()
    self.destination = nil
    DestinationHint.Clear()
    self.worldMap:SetPath(nil)
    self.waitingForPlayerPosition = false
    self.path:Reset()
    self.searchJob = nil
    self.attempt = 0
    self.pendingRouteSearch = nil
    self.rejectedFairyRingOrigins = {}
    self.rejectedFairyRingDestinations = {}
    self.debug:Reset()
    self.ui:ClearLodestoneInstruction()
    self:NotifySearchState()
end

function NativeRoute:UpdateLifecycle()
    if not self.destination then return end
    if not PlayerSpace.PlayerEntity() then
        self:Clear()
        self.ui:ClearPlayerMessage()
    elseif not World.IsAvailable() then
        DestinationHint.Clear()
    elseif self.waitingForPlayerPosition and self.space:PhysicalCoordinate() then
        self:Begin(false, "player position became available")
        self:UpdateHint()
    end
end

function NativeRoute:UpdateItemProgress(coordinate)
    self.path.itemProgress =
        RouteState.ConsumedItemProgress(self.path.nodes, self.path.transitions, self.path.itemProgress, coordinate)
end

function NativeRoute:ItemsNeedReplan(added, lost)
    return self.destination
        and (
            added
            or self.pendingRouteSearch
            or RouteState.LostJobAccess(self.searchJob and self.searchJob.pathfinder, lost)
            or RouteState.LostRouteAccess(self.path.nodes, self.path.transitions, self.path.itemProgress, lost)
        )
end

function NativeRoute:Restart(reason) self:Begin(false, reason) end

function NativeRoute:OnServerTick(player, physical)
    if
        physical.level == self.destination.level
        and math.max(math.abs(physical.x - self.destination.x), math.abs(physical.z - self.destination.z))
            <= DESTINATION_CLEAR_RADIUS
    then
        self:Clear()
        self.ui:ShowDestinationReached()
        return
    end
    local trueCoordinate, routeEndMappingReady = self.space:ToSource(player.routeEnd or player.coordGrid)
    if not routeEndMappingReady then return end
    local previousCursor = self.path.cursor
    local previousExact = self.path.cursorExact
    local previousCursorDistance = self.path.cursorDistance
    self.path:UpdateCursor(trueCoordinate)
    self.worldMap:SetPath(self.destination, self.path.nodes, self.path.transitions, self.path.cursor)
    local _, physicalDistance = self.path:ClosestPoint(physical)
    self.debug:Realtime({
        rawPhysical = player.coordGrid,
        physical = physical,
        rawRouteEnd = player.routeEnd,
        routeEnd = trueCoordinate,
        routeNodes = #self.path.nodes,
        previousCursor = previousCursor,
        cursor = self.path.cursor,
        previousExact = previousExact,
        exact = self.path.cursorExact,
        previousCursorDistance = previousCursorDistance,
        cursorDistance = self.path.cursorDistance,
        physicalDistance = physicalDistance,
    })
    if #self.path.nodes > 0 and physicalDistance >= RECALCULATE_DISTANCE then
        self.debug:Recalculation({
            physicalDistance = physicalDistance,
            threshold = RECALCULATE_DISTANCE,
            physical = physical,
            cursor = self.path.cursor,
            routeNodes = #self.path.nodes,
        })
        self:Begin(false, "player is at least 10 tiles from the active route")
        return
    end
    self:UpdateInstruction(physical)
end

function NativeRoute:Shutdown()
    self.searchJob = nil
    self.pendingRouteSearch = nil
end

return NativeRoute

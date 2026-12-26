local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")
local LinkRequirements = require("src/map_links/requirements")
local PlannerOptions = require("src/routing/options")
local RouteState = require("src/routing/state")
local Presentation = require("src/ui/route_presentation")
local ApiRoute = {}
ApiRoute.__index = ApiRoute
local PUBLIC_VISUAL_OPTIONS = { colour = true, opacity = true, ignoreDepth = true }
local SEARCH_EXPANSIONS_PER_FRAME = 256
local ROUTE_DATA_WARMUP_PER_FRAME = 64

function ApiRoute.new(deps)
    return setmetatable({
        deps = deps,
        ui = deps.ui,
        space = deps.space,
        settings = deps.settings,
        availability = deps.availability,
        debug = deps.debug,
        events = deps.events,
        searchJob = nil,
        pathRoute = nil,
        hintRoute = nil,
        visualOptions = nil,
        drawPath = true,
        request = nil,
        generation = 0,
        itemProgress = 0,
        refreshPending = false,
    }, ApiRoute)
end

function ApiRoute:IsCalculating() return self.searchJob ~= nil end
function ApiRoute:IsActive() return self.request ~= nil end
function ApiRoute:PathState() return self.pathRoute, self.visualOptions end

local function integerInRange(value, minimum, maximum)
    return type(value) == "number" and value % 1 == 0 and value >= minimum and value <= maximum
end

local function readCoordinateFields(value)
    return value.x, value.z, value.level
end

local function validateCoordinate(value)
    local kind = type(value)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    local ok, x, z, level = pcall(readCoordinateFields, value)
    if
        not ok
        or not integerInRange(x, 0, 8191)
        or not integerInRange(z, 0, 16383)
        or not integerInRange(level, 0, 3)
    then
        return nil
    end
    return x, z, level
end

local function copyCoordinate(coordinate)
    if not coordinate then return nil end
    return {
        x = coordinate.x,
        z = coordinate.z,
        level = coordinate.level,
    }
end

function ApiRoute:EventPayload()
    if not self.request then return nil end
    return {
        routeID = self.request.routeID,
        start = copyCoordinate(self.request.start),
        destination = copyCoordinate(self.request.destination),
        resolvedDestination = copyCoordinate(self.request.resolvedDestination),
    }
end

function ApiRoute:Deactivate(clearReason)
    local clearedPayload = clearReason and self:EventPayload() or nil
    self.searchJob = nil
    self.pathRoute = nil
    self.hintRoute = nil
    self.visualOptions = nil
    self.drawPath = true
    self.request = nil
    self.itemProgress = 0
    self.refreshPending = false
    self.deps.onSearchStateChanged()
    if not self.deps.hasNativeDestination() then self.ui:ClearLodestoneInstruction() end
    if clearedPayload then
        clearedPayload.reason = clearReason
        self.events.emit.RouteCleared(clearedPayload)
    end
end

-- Starts a core-owned path from start to destination. Search scheduling,
-- drawing, transport hints, traversal tracking, and cleanup are all handled by
-- this plugin; options only customise breadcrumb presentation.
function ApiRoute:Start(startCoordinate, targetCoordinate, options, fromPlayer, internalRefresh)
    if not startCoordinate or not targetCoordinate then
        return nil, "A start and destination coordinate are required."
    end
    if options ~= nil and type(options) ~= "table" then
        return nil, "Route options must be a table."
    end
    options = options or {}
    local startX, startZ, startLevel = validateCoordinate(startCoordinate)
    local targetX, targetZ, targetLevel = validateCoordinate(targetCoordinate)
    if startX == nil or targetX == nil then
        return nil, "Invalid start or destination coordinate."
    end
    local targetHasCollision = Collision.HasMapSquare(targetX, targetZ)
    if not Collision.HasMapSquare(startX, startZ) or not targetHasCollision then
        return nil, "No static collision data is available for this area."
    end
    self.availability:UpdateCharacter()
    self.availability:RefreshLodestones()
    self.availability:RefreshOrthen()
    self.availability:RefreshSpellbook()
    self.availability.items:Refresh(true, self.settings.values.useItemTeleports)
    local plannerLinkRequirements = LinkRequirements.Read()
    local plannerOptions =
        PlannerOptions.Common(self.settings, self.availability, plannerLinkRequirements, self.debug:Sink())
    PlannerOptions.WithCollision(
        plannerOptions,
        targetX,
        targetZ,
        targetLevel,
        targetHasCollision,
        plannerLinkRequirements
    )
    local function startPlanner()
        return RoutePlanner.Start(
            startX,
            startZ,
            startLevel,
            targetX,
            targetZ,
            targetLevel,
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
    local replacedPayload = not internalRefresh and self:EventPayload() or nil
    local retainedRequest = internalRefresh and self.request or nil
    if not internalRefresh then self:Deactivate() end
    self.generation = self.generation + 1
    local routeID = retainedRequest and retainedRequest.routeID or self.generation
    job.apiSearchGeneration = self.generation
    self.searchJob = job
    self.itemProgress = 0
    self.refreshPending = false
    self.deps.onSearchStateChanged()
    if not internalRefresh then
        self.drawPath = options.drawPath ~= false
        self.visualOptions = {}
        for key, value in pairs(options) do
            if PUBLIC_VISUAL_OPTIONS[key] then self.visualOptions[key] = value end
        end
        self.request = {
            routeID = routeID,
            start = { x = startX, z = startZ, level = startLevel },
            destination = {
                x = targetX,
                z = targetZ,
                level = targetLevel,
            },
        }
        self.request.fromPlayer = fromPlayer == true
    end
    if replacedPayload then
        replacedPayload.reason = "replaced"
        self.events.emit.RouteCleared(replacedPayload)
    end
    if not internalRefresh and self.request and self.request.routeID == routeID then
        self.events.emit.RouteStarted(self:EventPayload())
    end
    return true
end

function ApiRoute:Refresh()
    if not self.request then return end
    self.generation = self.generation + 1
    self.searchJob, self.hintRoute, self.pathRoute = nil, nil, nil
    self.itemProgress = 0
    self.refreshPending = true
    self.ui:ClearLodestoneInstruction()
    local physical = self.request.fromPlayer and self.space:PhysicalCoordinate() or nil
    local start = physical or self.request.start
    if self.request.fromPlayer and not physical then
        self.deps.onSearchStateChanged()
        return
    end
    local ok, routeError = self:Start(start, self.request.destination, nil, self.request.fromPlayer, true)
    if not ok then
        local payload = self:EventPayload()
        self:Deactivate()
        payload.error = tostring(routeError)
        self.events.emit.RouteFailed(payload)
    end
end

function ApiRoute:Advance()
    if self.refreshPending then
        if not self.request or not self.request.fromPlayer or self.space:PhysicalCoordinate() then
            self:Refresh()
        end
    end
    local job = self.searchJob
    if not job then return end
    if job.apiPendingStart then
        if not RoutePlanner.WarmStep(ROUTE_DATA_WARMUP_PER_FRAME) then
            return
        end
        local startPlanner = job.apiPendingStart
        job.apiPendingStart = nil
        local plannerJob, routeError = startPlanner()
        if not plannerJob then
            local failedPayload = self:EventPayload()
            self:Deactivate()
            if failedPayload then
                failedPayload.error = tostring(routeError)
                self.events.emit.RouteFailed(failedPayload)
            end
            log("[shortestpath] API route failed: " .. tostring(routeError))
            return
        end
        for key, value in pairs(plannerJob) do
            job[key] = value
        end
    end
    local completedRoute, routeError, done = RoutePlanner.Step(job, SEARCH_EXPANSIONS_PER_FRAME)
    if not done then return end
    if job.apiSearchGeneration ~= self.generation or self.searchJob ~= job then return end
    self.searchJob = nil
    if completedRoute and job.apiSearchGeneration == self.generation then
        self.hintRoute = completedRoute
        self.deps.updateItemProgress(self.space:PhysicalCoordinate())
        if self.drawPath then self.pathRoute = completedRoute end
        if self.request and #completedRoute > 0 then
            self.request.resolvedDestination = copyCoordinate(completedRoute[#completedRoute])
        end
        local readyPayload = self:EventPayload()
        if readyPayload then
            readyPayload.nodeCount = #completedRoute
            self.events.emit.RouteReady(readyPayload)
        end
    elseif routeError then
        local failedPayload = self:EventPayload()
        self:Deactivate()
        if failedPayload then
            failedPayload.error = tostring(routeError)
            self.events.emit.RouteFailed(failedPayload)
        end
        log("[shortestpath] API route failed: " .. tostring(routeError))
    end
    self.deps.onSearchStateChanged()
end

function ApiRoute:StartFromPlayer(target, options)
    local coordinate = self.space:PhysicalCoordinate()
    if not coordinate then return nil, "The player position is not available." end
    return self:Start(coordinate, target, options, true)
end

function ApiRoute:Clear()
    self.generation = self.generation + 1
    self:Deactivate("cleared")
end

function ApiRoute:CheckArrival(physical)
    local nodes = self.hintRoute
    if not nodes or #nodes == 0 then return end
    local target = nodes[#nodes]
    if not RouteState.NearTile(physical, target.x, target.z, target.level) then return end
    local payload = self:EventPayload()
    self:Deactivate()
    if payload then
        payload.position = copyCoordinate(physical)
        self.events.emit.DestinationReached(payload)
    end
end

function ApiRoute:UpdateInstruction(player, physical)
    if not self.hintRoute then return end
    local coordinate, mappingReady = self.space:ToSource(player.routeEnd or player.coordGrid)
    if not mappingReady then return end
    local cursor = RouteState.ClosestPointOnRoute(self.hintRoute, coordinate)
    if cursor then
        Presentation.UpdateInstruction(
            self.ui,
            self.availability.items.available,
            self.hintRoute,
            nil,
            cursor,
            physical,
            self.itemProgress
        )
    end
end

function ApiRoute:UpdateItemProgress(coordinate)
    self.itemProgress = RouteState.ConsumedItemProgress(self.hintRoute or {}, nil, self.itemProgress, coordinate)
end

function ApiRoute:ItemsNeedRefresh(added, lost, physicalReady)
    if not self.request then return false end
    if not physicalReady and self.request.fromPlayer then
        return added
            or RouteState.LostJobAccess(self.searchJob, lost)
            or RouteState.LostRouteAccess(self.hintRoute or {}, nil, self.itemProgress, lost)
    end
    return added
        or self.refreshPending
        or (self.searchJob and self.searchJob.apiPendingStart)
        or RouteState.LostJobAccess(self.searchJob, lost)
        or RouteState.LostRouteAccess(self.hintRoute or {}, nil, self.itemProgress, lost)
end

function ApiRoute:Shutdown()
    self.searchJob = nil
    self.pathRoute = nil
    self.hintRoute = nil
    self.visualOptions = nil
    self.request = nil
    self.generation = self.generation + 1
end

return ApiRoute

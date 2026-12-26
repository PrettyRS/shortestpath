local Collision = require("src/collision/grid")
local Pathfinder = require("src/routing/pathfinder")
local RoutePlanner = require("src/routing/planner")
local Availability = require("src/player/availability")
local PlayerSpace = require("src/player/space")
local PlannerOptions = require("src/routing/options")
local LinkRequirements = require("src/map_links/requirements")
local ReachableArea = require("src/routing/reachable_area")
local Navigation = {}

local INVALID_COORDINATE = "Invalid coordinate."
local UNAVAILABLE = "Collision data is unavailable."
local SHUT_DOWN = "Navigation API is shut down."
local STATIC = { movementMode = "static" }
local WORLD_BOUNDS = { minX = 0, maxX = 8191, minZ = 0, maxZ = 16383 }
local INVALID_OPTIONS = "Invalid navigation options."
local NO_ROUTE = "No route found within the search bounds and available collision data."
local SEARCH_LIMIT = "Navigation search limit reached."
local TRANSPORT_SETTINGS = {
    useLodestones = true,
    useSpellbookTeleports = true,
    useItemTeleports = true,
    useBoatTransports = true,
    useCharterShips = true,
    useSpiritTrees = true,
    useFairyRings = true,
    useOrthenDevices = true,
    useMagicCarpets = true,
}

local function integer(value, minimum, maximum)
    return type(value) == "number" and value % 1 == 0 and value >= minimum and value <= maximum
end

local function coordinateFields(value)
    return value.x, value.z, value.level
end

local function coordinate(value)
    local kind = type(value)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    local ok, x, z, level = pcall(coordinateFields, value)
    if not ok or not integer(x, 0, 8191) or not integer(z, 0, 16383) or not integer(level, 0, 3) then
        return nil
    end
    return x, z, level
end

local function readable(x, z, level)
    return Collision.TileData(x, z, level) ~= nil
end

local function staticStep(x, z, toX, toZ, level)
    if not readable(x, z, level) or not readable(toX, toZ, level) then return nil, UNAVAILABLE end
    if x ~= toX and z ~= toZ then
        if not readable(x, toZ, level) or not readable(toX, z, level) then return nil, UNAVAILABLE end
    end
    return Collision.CanStep(x, z, toX, toZ, level, STATIC)
end

local function copyScalars(source)
    local copy = {}
    for key, value in pairs(source) do
        local kind = type(value)
        if kind == "string" or kind == "number" or kind == "boolean" then copy[key] = value end
    end
    return copy
end

local function routeOptions(options)
    if options == nil then options = {} end
    if type(options) ~= "table" then return nil end
    for key in pairs(options) do
        if key ~= "mode" and key ~= "maxVisitedTiles" and key ~= "searchPadding" and key ~= "transports" then
            return nil
        end
    end
    local mode = options.mode
    if mode == nil then mode = "walk" end
    local limit = options.maxVisitedTiles
    local padding = options.searchPadding
    if limit == nil then limit = 16384 end
    if padding == nil then padding = 64 end
    if (mode ~= "walk" and mode ~= "player") or not integer(limit, 1, 65536) or not integer(padding, 0, 256) then
        return nil
    end
    local transports = options.transports
    if transports ~= nil then
        if mode ~= "player" or type(transports) ~= "table" then return nil end
        for key, enabled in pairs(transports) do
            if not TRANSPORT_SETTINGS[key] or type(enabled) ~= "boolean" then return nil end
        end
    end
    return { mode = mode, maxVisitedTiles = limit, searchPadding = padding, transports = transports }
end

-- A handle retains only the public outcome after completion; dropping or
-- cancelling it releases all engine queues and per-search collision caches.
local function newHandle(isActive, state, worker)
    local terminal, result, failure = false, nil, nil
    local handle = {}
    local function finish(value, err)
        terminal, result, failure, state = true, value, err, nil
        return result, failure, true
    end
    function handle.Step(budget)
        if terminal then return result, failure, true end
        if not isActive() then return finish(nil, SHUT_DOWN) end
        if budget == nil then budget = 64 end
        if not integer(budget, 1, 4096) then return nil, "Invalid expansion budget.", false end
        local value, err, done = worker(state, budget)
        if done then return finish(value, err) end
        return nil, nil, false
    end
    function handle.Cancel()
        if terminal then return false end
        finish(nil, "Search cancelled.")
        return true
    end
    return handle
end

local function publishRoute(state, nodes)
    for index, node in ipairs(nodes) do
        if state.mode == "walk" then node.level = state.start.level end
        if not readable(node.x, node.z, node.level) then return nil, UNAVAILABLE end
        if state.mode == "player" then
            if node.transition then
                local transition = copyScalars(node.transition)
                if type(transition.instruction) ~= "string" or transition.instruction == "" then
                    transition.instruction = transition.name
                    if type(transition.instruction) ~= "string" or transition.instruction == "" then
                        transition.instruction = transition.kind
                    end
                end
                node.transition = transition
            elseif index > 1 then
                local previous = nodes[index - 1]
                local allowed, err
                if previous.level == node.level then
                    allowed, err = staticStep(previous.x, previous.z, node.x, node.z, node.level)
                end
                if err then return nil, err end
                if not allowed then
                    if previous.level == node.level then
                        node.transition =
                            Collision.StepTransition(previous.x, previous.z, node.x, node.z, node.level, state.context)
                    end
                    if not node.transition then return nil, NO_ROUTE end
                end
            end
        end
    end
    local last = nodes[#nodes]
    return {
        mode = state.mode,
        nodes = nodes,
        destination = state.destination,
        resolvedDestination = { x = last.x, z = last.z, level = last.level },
        visited = state.engine.visited or 0,
    }
end

local function stepRoute(state, budget)
    if state.mode == "player" and not state.engine then
        if not state.warmed then
            state.warmed = RoutePlanner.WarmStep(math.min(budget, 64))
            return nil, nil, false
        end
        if not PlayerSpace.PlayerEntity() then return nil, "Player capabilities are unavailable.", true end
        local availability = Availability.new()
        availability:RefreshForPlanning(state.settings.values)
        local requirements = LinkRequirements.Read()
        state.context = Collision.NewContext("player", requirements)
        local options = PlannerOptions.Common(state.settings, availability, requirements)
        options.neighborMask = function(x, z, level)
            return Collision.NeighborMask(x, z, level, state.context)
        end
        options.nearestTargetRadius = nil
        options.targetBlocked = false
        options.worldBounds = WORLD_BOUNDS
        options.searchPadding = state.searchPadding
        local from, to = state.start, state.destination
        local engine, err = RoutePlanner.Start(from.x, from.z, from.level, to.x, to.z, to.level, options)
        if not engine then return nil, err, true end
        state.engine = engine
        state.settings = nil
    end
    local remaining = state.maxVisitedTiles - (state.engine.visited or 0)
    if remaining <= 0 then return nil, SEARCH_LIMIT, true end
    local nodes, _, done
    if state.mode == "walk" then
        nodes, _, done = Pathfinder.Step(state.engine, math.min(budget, remaining))
    else
        nodes, _, done = RoutePlanner.Step(state.engine, math.min(budget, remaining))
    end
    if nodes then
        local result, publishError = publishRoute(state, nodes)
        return result, publishError, true
    end
    if done then return nil, NO_ROUTE, true end
    if (state.engine.visited or 0) >= state.maxVisitedTiles then return nil, SEARCH_LIMIT, true end
    return nil, nil, false
end

function Navigation.new(settings)
    local active = true
    local queries, searches = {}, {}
    local service = { Collision = queries, Search = searches }
    local function isActive() return active end
    queries.Flags = {}
    for key, value in pairs(Collision.Flags) do
        queries.Flags[key] = value
    end
    queries.Directions = {
        WEST = 1,
        EAST = 2,
        SOUTH = 4,
        NORTH = 8,
        SOUTH_WEST = 16,
        SOUTH_EAST = 32,
        NORTH_WEST = 64,
        NORTH_EAST = 128,
    }

    function queries.GetTile(value)
        if not active then return nil, SHUT_DOWN end
        local x, z, level = coordinate(value)
        if x == nil then return nil, INVALID_COORDINATE end
        local nomove, flags = Collision.TileData(x, z, level)
        if nomove == nil then return nil, UNAVAILABLE end
        return { nomove = nomove, flags = flags }
    end

    function queries.CanStep(from, to)
        if not active then return nil, SHUT_DOWN end
        local x, z, level = coordinate(from)
        local toX, toZ, toLevel = coordinate(to)
        if x == nil or toX == nil then return nil, INVALID_COORDINATE end
        if level ~= toLevel or math.abs(toX - x) > 1 or math.abs(toZ - z) > 1 or (x == toX and z == toZ) then
            return false
        end
        return staticStep(x, z, toX, toZ, level)
    end

    function queries.GetNeighborMask(value)
        if not active then return nil, SHUT_DOWN end
        local x, z, level = coordinate(value)
        if x == nil then return nil, INVALID_COORDINATE end
        if not readable(x, z, level) then return nil, UNAVAILABLE end
        return Collision.NeighborMask(x, z, level, STATIC)
    end

    function queries.CanWalkStraight(from, to)
        if not active then return nil, SHUT_DOWN end
        local x, z, level = coordinate(from)
        local toX, toZ, toLevel = coordinate(to)
        if x == nil or toX == nil then return nil, INVALID_COORDINATE end
        if not readable(x, z, level) or not readable(toX, toZ, toLevel) then return nil, UNAVAILABLE end
        if level ~= toLevel then return nil, "Straight walking requires coordinates on the same level." end
        local dx, dz = toX - x, toZ - z
        local steps = math.max(math.abs(dx), math.abs(dz))
        if steps > 256 then return nil, "Straight walk exceeds 256 tiles." end
        local previousX, previousZ = x, z
        for index = 1, steps do
            local nextX = math.floor(x + dx * index / steps + 0.5)
            local nextZ = math.floor(z + dz * index / steps + 0.5)
            local allowed, err = staticStep(previousX, previousZ, nextX, nextZ, level)
            if not allowed then return allowed, err end
            previousX, previousZ = nextX, nextZ
        end
        return true
    end

    function service.Shutdown(_)
        active = false
    end
    function searches.Start(from, to, options)
        if not active then return nil, SHUT_DOWN end
        local parsed = routeOptions(options)
        if not parsed then return nil, INVALID_OPTIONS end
        local x, z, level = coordinate(from)
        local toX, toZ, toLevel = coordinate(to)
        if x == nil or toX == nil then return nil, INVALID_COORDINATE end
        if not readable(x, z, level) or not readable(toX, toZ, toLevel) then return nil, UNAVAILABLE end
        if parsed.mode == "walk" and level ~= toLevel then
            return nil, "Walking searches require coordinates on the same level."
        end
        parsed.start = { x = x, z = z, level = level }
        parsed.destination = { x = toX, z = toZ, level = toLevel }
        if parsed.mode == "walk" then
            parsed.context = Collision.NewContext("static")
            parsed.engine = Pathfinder.Start(x, z, toX, toZ, {
                worldBounds = WORLD_BOUNDS,
                searchPadding = parsed.searchPadding,
                neighborMask = function(tileX, tileZ)
                    return Collision.NeighborMask(tileX, tileZ, level, parsed.context)
                end,
            })
        else
            local values = copyScalars(settings.values)
            for key, enabled in pairs(parsed.transports or {}) do
                values[key] = enabled
            end
            parsed.transports = nil
            parsed.settings = {
                values = values,
                minimumTeleportDistance = settings.minimumTeleportDistance,
            }
        end
        return newHandle(isActive, parsed, stepRoute)
    end
    function searches.Reachable(value, options)
        if not active then return nil, SHUT_DOWN end
        if options == nil then options = {} end
        if type(options) ~= "table" then return nil, INVALID_OPTIONS end
        for key in pairs(options) do
            if key ~= "maxSteps" and key ~= "maxTiles" then return nil, INVALID_OPTIONS end
        end
        local maxSteps, maxTiles = options.maxSteps, options.maxTiles
        if maxSteps == nil then maxSteps = 16 end
        if maxTiles == nil then maxTiles = 4096 end
        if not integer(maxSteps, 0, 128) or not integer(maxTiles, 1, 65536) then
            return nil, INVALID_OPTIONS
        end
        local x, z, level = coordinate(value)
        if x == nil then return nil, INVALID_COORDINATE end
        if not readable(x, z, level) then return nil, UNAVAILABLE end
        return newHandle(
            isActive,
            ReachableArea.Start(x, z, level, {
                maxSteps = maxSteps,
                maxTiles = maxTiles,
            }),
            ReachableArea.Step
        )
    end

    return service
end

return Navigation

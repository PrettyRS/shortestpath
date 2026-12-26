local DESTINATION_CLEAR_RADIUS = 3
local RouteState = {}
RouteState.__index = RouteState

function RouteState.new()
    local self = setmetatable({}, RouteState)
    self:Reset()
    return self
end

function RouteState:Reset()
    self.nodes = {}
    self.indexByPacked = {}
    self.transitions = {}
    self.cursor = 1
    self.cursorExact = true
    self.cursorDistance = 0
    self.itemProgress = 0
end

function RouteState:Load(nodes)
    local Coordinates = require("src/coordinates")
    self:Reset()
    for index, node in ipairs(nodes) do
        self.nodes[index] = Coordinates.FromAbsolute(node.x, node.z, node.level)
        local packed = self.nodes[index]:ToPacked()
        local existing = self.indexByPacked[packed]
        if existing == nil then
            self.indexByPacked[packed] = index
        elseif type(existing) == "number" then
            self.indexByPacked[packed] = { existing, index }
        else
            existing[#existing + 1] = index
        end
        self.transitions[index] = node.transition
    end
end

local function selectIndexedMatch(exact, referenceCursor)
    if type(exact) == "number" then return exact end
    if referenceCursor == nil then return exact[#exact] end
    local bestIndex = exact[1]
    local bestDelta = math.abs(bestIndex - referenceCursor)
    for i = 2, #exact do
        local candidate = exact[i]
        local delta = math.abs(candidate - referenceCursor)
        if delta < bestDelta or (delta == bestDelta and candidate > bestIndex) then
            bestIndex = candidate
            bestDelta = delta
        end
    end
    return bestIndex
end

function RouteState.ClosestPointOnRoute(routeCoordinates, coordinate, indexByPacked, referenceCursor)
    if not coordinate or #routeCoordinates == 0 then return nil, math.huge end
    local exact = indexByPacked and indexByPacked[coordinate:ToPacked()]
    if exact then return selectIndexedMatch(exact, referenceCursor), 0 end

    local bestIndex = 1
    local bestDistance = math.huge
    for index, routeCoordinate in ipairs(routeCoordinates) do
        if coordinate.level == routeCoordinate.level then
            local distance =
                math.max(math.abs(coordinate.x - routeCoordinate.x), math.abs(coordinate.z - routeCoordinate.z))
            -- Several trail tiles can be the same number of walking steps
            -- from the player (especially alongside a diagonal or straight
            -- section). Prefer the later one so an equally short correction
            -- rejoins closer to the destination instead of backtracking.
            if distance < bestDistance or (distance == bestDistance and index > bestIndex) then
                bestIndex = index
                bestDistance = distance
            end
        end
    end
    return bestIndex, bestDistance
end
function RouteState:ClosestPoint(coordinate, referenceCursor)
    return RouteState.ClosestPointOnRoute(self.nodes, coordinate, self.indexByPacked, referenceCursor)
end

function RouteState:UpdateCursor(coordinate)
    local index, distance = self:ClosestPoint(coordinate, self.cursor)
    if not index then return end
    self.cursor = index
    self.cursorDistance = distance
    self.cursorExact = distance == 0
end

function RouteState.NearTile(coordinate, x, z, level)
    return coordinate
        and coordinate.level == level
        and math.max(math.abs(coordinate.x - x), math.abs(coordinate.z - z)) <= DESTINATION_CLEAR_RADIUS
end

-- Only observed physical suffix nodes consume item access. Server routeEnd is
-- deliberately excluded: it may already point beyond a teleport not yet used.
function RouteState.ConsumedItemProgress(nodes, transitions, progress, coordinate)
    if not coordinate then return progress end
    local nearest, distance = RouteState.ClosestPointOnRoute(nodes, coordinate)
    if not nearest or distance > DESTINATION_CLEAR_RADIUS then return progress end
    for index = progress + 1, nearest do
        local transition = transitions and transitions[index] or nodes[index].transition
        if
            transition
            and transition.itemTeleportKey
            and not RouteState.NearTile(coordinate, transition.originX, transition.originZ, transition.originLevel)
        then
            progress = index
        end
    end
    return progress
end

function RouteState.LostRouteAccess(nodes, transitions, progress, lost)
    for index = progress + 1, #nodes do
        local transition = transitions and transitions[index] or nodes[index].transition
        if transition and lost[transition.itemTeleportKey] then return true end
    end
    return false
end

function RouteState.LostJobAccess(job, lost)
    if not job then return false end
    for _, leg in ipairs(job.legs or {}) do
        if leg.transition and lost[leg.transition.itemTeleportKey] then return true end
    end
    return false
end

return RouteState

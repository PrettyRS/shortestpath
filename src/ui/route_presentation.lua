local Coordinates = require("src/coordinates")
local Breadcrumb = require("src/ui/breadcrumb")
local PlayerSpace = require("src/player/space")
local RouteState = require("src/routing/state")
local Presentation = {}
Presentation.__index = Presentation

function Presentation.UpdateInstruction(
    ui,
    availableItems,
    routeCoordinates,
    transitions,
    cursor,
    coordinate,
    itemProgress
)
    for index = 2, #routeCoordinates do
        local transition = transitions and transitions[index] or routeCoordinates[index].transition
        if transition and transition.itemTeleportKey then
            if index <= (itemProgress or 0) then
                transition = nil
            elseif not coordinate or not availableItems[transition.itemTeleportKey] then
                ui:ClearLodestoneInstruction()
                return false
            end
        elseif index <= cursor then
            transition = nil
        end
        if transition and (transition.transportID or transition.instruction) then
            if transition.kind == "Lodestone teleport" then
                ui:SetLodestoneInstruction(transition.name, transition.iconSpriteID)
            elseif
                (transition.instructionRadius or transition.interactionRadius)
                and (
                    not coordinate
                    or coordinate.level ~= transition.originLevel
                    or math.max(
                            math.abs(coordinate.x - transition.originX),
                            math.abs(coordinate.z - transition.originZ)
                        )
                        > (transition.instructionRadius or transition.interactionRadius)
                )
            then
                ui:ClearLodestoneInstruction()
            else
                ui:SetTransportInstruction(
                    transition.instruction or transition.name,
                    transition.iconObjectID,
                    transition.iconSpriteID
                )
            end
            return true
        end
    end
    ui:ClearLodestoneInstruction()
    return false
end

function Presentation.new(space)
    return setmetatable({
        space = space,
        breadcrumbOptions = {},
    }, Presentation)
end

function Presentation:Draw(routeNodes, cursor, cursorExact, visualOptions)
    if type(routeNodes) ~= "table" then
        return nil, "A completed route is required."
    end
    if #routeNodes == 0 then return 0 end

    local player = PlayerSpace.PlayerEntity()
    if not player then return nil, "The player position is not available." end
    local sourcePlayer, playerMappingReady = self.space:ToSource(player.coordGrid)
    if not playerMappingReady then
        return nil, "The player region mapping is not available."
    end
    local sourceFloor = sourcePlayer.level
    local radiusCentre, routeEndMappingReady = self.space:ToSource(player.routeEnd or player.coordGrid)
    if not routeEndMappingReady then
        return nil, "The player route-end mapping is not available."
    end
    if radiusCentre.level ~= sourceFloor then radiusCentre = sourcePlayer end

    if cursor == nil then
        local centrePacked = radiusCentre:ToPacked()
        if
            self.cachedApiRoute == routeNodes
            and self.cachedApiRouteLen == #routeNodes
            and self.cachedApiCentrePacked == centrePacked
        then
            cursor = self.cachedApiCursor
            cursorExact = self.cachedApiCursorExact
        else
            local cursorDistance
            cursor, cursorDistance = RouteState.ClosestPointOnRoute(routeNodes, radiusCentre)
            self.cachedApiRoute = routeNodes
            self.cachedApiRouteLen = #routeNodes
            self.cachedApiCentrePacked = centrePacked
            self.cachedApiCursor = cursor
            self.cachedApiCursorExact = cursorDistance == 0
            cursorExact = self.cachedApiCursorExact
        end
        if not cursor then return 0 end
    end
    local firstVisibleIndex = cursor + (cursorExact and 1 or 0)
    local drawn = 0
    local breadcrumbOptions = self.breadcrumbOptions
    for key in pairs(breadcrumbOptions) do
        breadcrumbOptions[key] = nil
    end
    for key, value in pairs(visualOptions or {}) do
        breadcrumbOptions[key] = value
    end
    local sameSpace = player.coordGrid.x == sourcePlayer.x
        and player.coordGrid.z == sourcePlayer.z
        and player.coordGrid.level == sourceFloor
    for index = firstVisibleIndex, #routeNodes do
        local node = routeNodes[index]
        local nodeType = type(node)
        if
            (nodeType ~= "table" and nodeType ~= "userdata")
            or type(node.x) ~= "number"
            or type(node.z) ~= "number"
            or type(node.level) ~= "number"
        then
            return nil, string.format("Route node %d is invalid.", index)
        end
        if
            node.level ~= sourceFloor
            or math.max(math.abs(node.x - radiusCentre.x), math.abs(node.z - radiusCentre.z)) > 104
        then
            break
        end
        local displayCoordinate
        if sameSpace and (nodeType == "userdata" or type(node.ToCoordFine) == "function") then
            displayCoordinate = node
        else
            local sourceCoordinate = (nodeType == "userdata" or type(node.ToCoordFine) == "function") and node
                or Coordinates.FromAbsolute(node.x, node.z, node.level)
            displayCoordinate = self.space:RegionCoordinateForSource(sourceCoordinate, player.coordGrid, sourcePlayer)
        end
        if displayCoordinate then
            breadcrumbOptions.coordGrid = displayCoordinate
            Breadcrumb.Draw(breadcrumbOptions)
            drawn = drawn + 1
        end
    end
    breadcrumbOptions.coordGrid = nil
    return drawn
end

return Presentation

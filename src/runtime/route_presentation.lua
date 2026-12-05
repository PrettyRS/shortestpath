local Coordinates = require("src/coordinates")
local Breadcrumb = require("src/breadcrumb")
local PlayerSpace = require("src/runtime/player_space")
local RouteState = require("src/runtime/route_state")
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
    return setmetatable({ space = space }, Presentation)
end

function Presentation:Draw(routeNodes, cursor, cursorExact, visualOptions)
    if type(routeNodes) ~= "table" then
        return nil, "A completed route is required."
    end
    if #routeNodes == 0 then return 0 end

    local player = PlayerSpace.PlayerEntity()
    if not player then return nil, "The player position is not available." end
    local playerFloor = player.coordGrid.level
    local sourcePlayer, playerMappingReady = self.space:ToSource(player.coordGrid)
    if not playerMappingReady then
        return nil, "The player region mapping is not available."
    end
    local radiusCentre, routeEndMappingReady = self.space:ToSource(player.routeEnd or player.coordGrid)
    if not routeEndMappingReady then
        return nil, "The player route-end mapping is not available."
    end
    if radiusCentre.level ~= sourcePlayer.level then radiusCentre = sourcePlayer end

    if cursor == nil then
        local cursorDistance
        cursor, cursorDistance = RouteState.ClosestPointOnRoute(routeNodes, radiusCentre)
        if not cursor then return 0 end
        cursorExact = cursorDistance == 0
    end
    local firstVisibleIndex = cursor + (cursorExact and 1 or 0)
    local drawn = 0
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
            node.level ~= playerFloor
            or math.max(math.abs(node.x - radiusCentre.x), math.abs(node.z - radiusCentre.z)) > 104
        then
            break
        end
        local sourceCoordinate = Coordinates.FromAbsolute(node.x, node.z, node.level)
        local displayCoordinate = self.space:RegionCoordinateForSource(sourceCoordinate, player.coordGrid, sourcePlayer)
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

return Presentation

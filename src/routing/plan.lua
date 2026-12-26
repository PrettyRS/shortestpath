local RoutePlan = {}
local MapLinks = require("src/map_links/links")

local function newLeg(from, to, transition)
    return {
        fromX = from.x,
        fromZ = from.z,
        level = from.level,
        targetX = to.x,
        targetZ = to.z,
        transition = transition,
    }
end

function RoutePlan.AppendTransportTransitions(plan, source, start)
    local transport = source.transport
    if not transport then return end
    local transitions = source.transportTransitions
    if not transitions then
        transitions = {
            {
                kind = transport.kind,
                name = transport.name,
                instruction = transport.instruction,
                itemTeleportKey = transport.itemTeleportKey,
                iconObjectID = transport.iconObjectID,
                iconSpriteID = transport.iconSpriteID,
                originX = source.originX or start.x,
                originZ = source.originZ or start.z,
                originLevel = source.originLevel or start.level,
                destinationX = source.x,
                destinationZ = source.z,
                destinationLevel = source.level,
                interactionRadius = source.interactionRadius,
                interactionTargetBlocked = source.interactionTargetBlocked,
                instructionRadius = source.instructionRadius,
                landingX = source.landingX,
                landingZ = source.landingZ,
            },
        }
    end
    for _, transition in ipairs(transitions) do
        local destinationFeature =
            MapLinks.FeatureAt(transition.destinationX, transition.destinationZ, transition.destinationLevel)
        local landingX = transition.landingX or transition.destinationX
        local landingZ = transition.landingZ or transition.destinationZ
        if not transition.landingX and destinationFeature then
            landingX, landingZ = MapLinks.ResolveEndpoint(
                transition.destinationX,
                transition.destinationZ,
                transition.destinationLevel,
                destinationFeature
            )
        end
        plan[#plan + 1] = {
            transportID = transport.id,
            kind = transition.kind or transport.kind,
            name = transition.name or transport.name,
            instruction = transition.instruction or transport.instruction,
            itemTeleportKey = transition.itemTeleportKey or transport.itemTeleportKey,
            iconObjectID = transition.iconObjectID or transport.iconObjectID,
            iconSpriteID = transition.iconSpriteID or transport.iconSpriteID,
            originX = transition.originX,
            originZ = transition.originZ,
            originLevel = transition.originLevel,
            walkOriginX = transition.originX,
            walkOriginZ = transition.originZ,
            destinationX = transition.destinationX,
            destinationZ = transition.destinationZ,
            destinationLevel = transition.destinationLevel,
            walkDestinationX = landingX,
            walkDestinationZ = landingZ,
            interactionRadius = transition.interactionRadius or source.interactionRadius,
            interactionTargetBlocked = transition.interactionTargetBlocked,
            instructionRadius = transition.instructionRadius or source.instructionRadius,
        }
    end
end

function RoutePlan.BuildLegs(plan, startX, startZ, startLevel, targetX, targetZ, targetLevel, options)
    local legs = {}
    local current = { x = startX, z = startZ, level = startLevel }
    for _, link in ipairs(plan) do
        local origin = {
            x = link.walkOriginX,
            z = link.walkOriginZ,
            level = link.originLevel,
        }
        local leg = newLeg(current, origin, link)
        if link.interactionRadius then
            leg.nearestTargetRadius = link.interactionRadius
            -- Interactive transports are not necessarily collision-blocked.
            -- Open gates and similar entries can be walked onto directly;
            -- object tiles such as fairy rings still need the nearby fallback.
            if link.interactionTargetBlocked ~= nil then
                leg.targetBlocked = link.interactionTargetBlocked
            else
                leg.targetBlocked = options.neighborMask(origin.x, origin.z, origin.level) == 0
            end
        end
        legs[#legs + 1] = leg
        current = {
            x = link.walkDestinationX,
            z = link.walkDestinationZ,
            level = link.destinationLevel,
        }
    end
    -- Feature data is only needed to compare map-link regions. Its absence at
    -- the clicked tile must not suppress the ordinary walking leg after a
    -- transport; collision pathfinding can still reach that exact tile (or
    -- apply the configured nearest-target fallback).
    local finalLeg = newLeg(current, {
        x = targetX,
        z = targetZ,
        level = targetLevel,
    })
    finalLeg.nearestTargetRadius = options.nearestTargetRadius
    finalLeg.targetBlocked = options.targetBlocked
    legs[#legs + 1] = finalLeg
    return legs
end

return RoutePlan

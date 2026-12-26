local Collision = require("src/collision/grid")
local LinkRequirements = require("src/map_links/requirements")
local PlannerOptions = {}

function PlannerOptions.Common(settings, availability, linkRequirements, debugSink)
    local unlocks = availability.unlocks
    local items = availability.items
    return {
        useLodestones = settings.values.useLodestones,
        unlockedLodestones = unlocks.unlockedLodestones or {},
        useSpellbookTeleports = settings.values.useSpellbookTeleports,
        useItemTeleports = settings.values.useItemTeleports,
        availableItemTeleports = items.available,
        useBoatTransports = settings.values.useBoatTransports,
        useCharterShips = settings.values.useCharterShips,
        useSpiritTrees = settings.values.useSpiritTrees,
        useFairyRings = settings.values.useFairyRings,
        useOrthenDevices = settings.values.useOrthenDevices,
        useMagicCarpets = settings.values.useMagicCarpets,
        availableOrthenDevices = unlocks.unlockedOrthenDevices or {},
        availableSpellbookTeleports = unlocks.castableSpellbookTeleports,
        spellbookSprites = unlocks.spellbookSprites,
        minimumTeleportDistance = settings.minimumTeleportDistance,
        nearestTargetRadius = 8,
        linkRequirements = linkRequirements,
        debugLog = debugSink,
    }
end

function PlannerOptions.WithCollision(options, targetX, targetZ, targetLevel, targetHasCollision, linkRequirements)
    local collisionOptions = { linkRequirements = linkRequirements }
    collisionOptions.requirementKey = LinkRequirements.CacheKey(collisionOptions)
    options.neighborMask = function(x, z, level)
        return Collision.NeighborMask(x, z, level, collisionOptions)
    end
    options.targetBlocked = targetHasCollision
        and Collision.NeighborMask(targetX, targetZ, targetLevel, collisionOptions) == 0
    return options
end

return PlannerOptions

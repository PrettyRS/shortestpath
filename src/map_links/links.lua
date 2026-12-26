local MapLinks = {}
local Features = require("src/map_links/features")
local Graph = require("src/map_links/graph")
local Batch = require("src/map_links/batch")
local Best = require("src/map_links/best")

MapLinks.FeatureAt = Features.At
MapLinks.ResolveEndpoint = Features.ResolveEndpoint
MapLinks.WarmStep = Graph.WarmStep
MapLinks.FindPlansToTargets = Batch.Find
MapLinks.FindBestPlan = Best.Find

function MapLinks.FindPlan(startX, startZ, startLevel, targetX, targetZ, targetLevel, options)
    local plan, planError, estimatedCost = MapLinks.FindBestPlan(
        { {
            x = startX,
            z = startZ,
            level = startLevel,
        } },
        targetX,
        targetZ,
        targetLevel,
        options
    )
    return plan, planError, estimatedCost
end

return MapLinks

package.path = "./?.lua;./?/init.lua;" .. package.path

local MapLinks = require("src/map_links/links")
local FairyRings = require("src/transports/fairy_rings")

assert(MapLinks.FeatureAt(2925, 3259, 0) == "0_15884")
assert(MapLinks.FeatureAt(2926, 3258, 1) == "1_9099")
assert(
    MapLinks.FeatureAt(3305, 3503, 0) == MapLinks.FeatureAt(3305, 3492, 0),
    "Fort Forinthry should share the surrounding walkable feature"
)
assert(
    MapLinks.FeatureAt(3303, 3118, 0) == MapLinks.FeatureAt(3303, 3114, 0),
    "Shantay Pass should unify Al Kharid and the Kharidian Desert feature"
)
assert(
    MapLinks.FeatureAt(5519, 2207, 0) == "0_27537"
        and MapLinks.FeatureAt(1119, 206, 1) ~= nil
        and MapLinks.FeatureAt(1119, 206, 1) == MapLinks.FeatureAt(1119, 203, 1)
        and MapLinks.FeatureAt(1119, 206, 1) == MapLinks.FeatureAt(1126, 204, 1)
        and MapLinks.FeatureAt(1119, 206, 0) == nil
        and MapLinks.FeatureAt(1119, 206, 2) == nil
        and MapLinks.FeatureAt(1119, 206, 3) == nil,
    "the level-1 Moksha landing, exit object, and device need one stable graph feature"
)

assert(
    MapLinks.FeatureAt(2129, 3369, 1) == MapLinks.FeatureAt(2131, 3369, 1),
    "both walkable sides of the Prifddinas fairy ring must share the city feature"
)

local isolatedFairyRingRegions = {
    BJQ = true, -- Ancient Cavern has no collision or feature raster.
    BJS = true, -- The Lost Grove ring is outside its collision footprint.
    AIS = true, -- Naragi is an isolated destination-only instance.
    BLQ = true, -- Yu'biusk is an isolated destination-only instance.
}
local adjacentFeaturelessRings = 0
for _, ring in ipairs(FairyRings.destinations) do
    if not isolatedFairyRingRegions[ring.code] and not MapLinks.FeatureAt(ring.x, ring.z, ring.level) then
        local adjacentFeature
        for dx = -2, 2 do
            for dz = -2, 2 do
                adjacentFeature = adjacentFeature or MapLinks.FeatureAt(ring.x + dx, ring.z + dz, ring.level)
            end
        end
        assert(adjacentFeature, ring.code .. " should resolve from its object tile to the surrounding surface")
        adjacentFeaturelessRings = adjacentFeaturelessRings + 1
    end
end
assert(
    adjacentFeaturelessRings >= 40,
    "the shared featureless-endpoint rule should cover the ordinary fairy-ring network"
)

local warmSteps = 0
local mapLinksReady
repeat
    warmSteps = warmSteps + 1
    mapLinksReady = MapLinks.WarmStep(64)
until mapLinksReady
assert(warmSteps > 1, "the map-link graph should support incremental warm-up across logic frames")

print("map link feature tests passed")

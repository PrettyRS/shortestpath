local MapFeatureOverrides = {}

local TILE_KEY_STRIDE = 16384
local DIRECTION_X = { -1, 1, 0, 0, -1, 1, -1, 1 }
local DIRECTION_Z = { 0, 0, -1, 1, -1, -1, 1, 1 }

local regions
local caches = {}

local function tileKey(x, z)
    return x * TILE_KEY_STRIDE + z
end

local function featureID(region, level, suffix)
    return string.format("%d_override_%s_%s", level, region.id, suffix)
end

local function loadRegions()
    if regions then return regions end
    local loaded, configured = pcall(require, "data/curated/features")
    regions = loaded and type(configured) == "table"
        and type(configured.regions) == "table" and configured.regions or {}
    for index, region in ipairs(regions) do
        assert(type(region.id) == "string" and region.id ~= "",
            "a map feature override region requires an id")
        assert(type(region.minX) == "number" and type(region.maxX) == "number"
            and type(region.minZ) == "number" and type(region.maxZ) == "number",
            "map feature override region '" .. region.id
                .. "' requires numeric bounds")
        region.minLevel = region.minLevel or 0
        region.maxLevel = region.maxLevel or 3
        region.pointFeatures = {}
        for _, point in ipairs(region.points or {}) do
            local levelPoints = region.pointFeatures[point.level] or {}
            region.pointFeatures[point.level] = levelPoints
            levelPoints[tileKey(point.x, point.z)] = featureID(
                region, point.level, point.id)
        end
        caches[index] = {}
    end
    return regions
end

local function contains(region, x, z, level)
    return x >= region.minX and x <= region.maxX
        and z >= region.minZ and z <= region.maxZ
        and level >= region.minLevel and level <= region.maxLevel
end

local function resolveRegion(region, regionCache, x, z, level, rawFeatureAt)
    local key = tileKey(x, z)
    local pointFeature = region.pointFeatures[level]
        and region.pointFeatures[level][key]
    if pointFeature then return pointFeature end

    local levelCache = regionCache[level]
    if not levelCache then
        levelCache = {}
        regionCache[level] = levelCache
    end
    if levelCache[key] ~= nil then
        return levelCache[key] ~= false and levelCache[key] or nil
    end

    local Collision = require("src/collision")
    if Collision.NeighborMask(x, z, level) == 0 then
        levelCache[key] = false
        return nil
    end

    local queue = { { x = x, z = z } }
    local queueHead = 1
    local visited = { [key] = true }
    local visitedKeys = { key }
    local adjacentFeatures = {}
    local minimumKey = key

    while queueHead <= #queue do
        local current = queue[queueHead]
        queueHead = queueHead + 1
        local mask = Collision.NeighborMask(current.x, current.z, level)
        for direction = 1, 8 do
            if mask & (1 << (direction - 1)) ~= 0 then
                local nextX = current.x + DIRECTION_X[direction]
                local nextZ = current.z + DIRECTION_Z[direction]
                if contains(region, nextX, nextZ, level) then
                    local rawFeature = rawFeatureAt(nextX, nextZ, level)
                    if rawFeature then
                        adjacentFeatures[rawFeature] = true
                    else
                        local nextKey = tileKey(nextX, nextZ)
                        local nextPointFeature = region.pointFeatures[level]
                            and region.pointFeatures[level][nextKey]
                        if nextPointFeature then
                            adjacentFeatures[nextPointFeature] = true
                        elseif not visited[nextKey] then
                            visited[nextKey] = true
                            visitedKeys[#visitedKeys + 1] = nextKey
                            queue[#queue + 1] = { x = nextX, z = nextZ }
                            if nextKey < minimumKey then minimumKey = nextKey end
                        end
                    end
                end
            end
        end
    end

    local inferredFeature
    local ambiguousFeature = false
    for feature in pairs(adjacentFeatures) do
        if inferredFeature and inferredFeature ~= feature then
            ambiguousFeature = true
            break
        end
        inferredFeature = feature
    end
    inferredFeature = not ambiguousFeature and inferredFeature
        or featureID(region, level, minimumKey)
    for _, visitedKey in ipairs(visitedKeys) do
        levelCache[visitedKey] = inferredFeature
    end
    return inferredFeature
end

function MapFeatureOverrides.Resolve(x, z, level, rawFeatureAt)
    assert(type(rawFeatureAt) == "function",
        "map feature override resolution requires a raw feature lookup")
    for index, region in ipairs(loadRegions()) do
        if contains(region, x, z, level) then
            return resolveRegion(
                region, caches[index], x, z, level, rawFeatureAt)
        end
    end

    return nil
end

return MapFeatureOverrides

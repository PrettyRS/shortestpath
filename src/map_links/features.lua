local MapFeatures = {}
local MapFeatureOverrides = require("src/map_links/feature_overrides")
local BASE64_VALUES = {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for index = 1, #alphabet do
    BASE64_VALUES[alphabet:sub(index, index)] = index - 1
end

local decodedSquares = {}
local missingSquares = {}
local featureParents = {}
local featureAliasesReady = false

local function decodeBase64(encoded)
    local bytes = {}
    local accumulator = 0
    local bits = 0
    for index = 1, #encoded do
        local value = BASE64_VALUES[encoded:sub(index, index)]
        if value ~= nil then
            accumulator = (accumulator << 6) | value
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                bytes[#bytes + 1] = (accumulator >> bits) & 0xff
                accumulator = accumulator & ((1 << bits) - 1)
            end
        end
    end
    return bytes
end

local function readVarint(bytes, offset)
    local value = 0
    local shift = 0
    while offset <= #bytes do
        local byte = bytes[offset]
        offset = offset + 1
        value = value | ((byte & 0x7f) << shift)
        if byte & 0x80 == 0 then return value, offset end
        shift = shift + 7
    end
    return nil, offset
end

local function decodeFeatures(encoded)
    local bytes = decodeBase64(encoded)
    local features = {}
    local offset = 1
    local tile = 1
    while offset <= #bytes and tile <= 4096 do
        local length, feature
        length, offset = readVarint(bytes, offset)
        feature, offset = readVarint(bytes, offset)
        if not length or not feature then break end
        for index = tile, math.min(4096, tile + length - 1) do
            features[index] = feature
        end
        tile = tile + length
    end
    return features
end

local function squareKey(squareX, squareZ)
    return squareX .. ":" .. squareZ
end

local function loadSquare(squareX, squareZ)
    local key = squareKey(squareX, squareZ)
    if decodedSquares[key] then return decodedSquares[key] end
    if missingSquares[key] then return nil end

    local loaded, shard = pcall(require, string.format("data/generated/features/%d", squareX))
    local encoded = loaded and type(shard) == "table" and shard[squareZ] or nil
    if type(encoded) ~= "table" then
        missingSquares[key] = true
        return nil
    end
    decodedSquares[key] = encoded
    return encoded
end

local function rawFeatureAt(x, z, level)
    local square = loadSquare(x // 64, z // 64)
    if not square or not square[level] then return nil end
    if type(square[level]) == "string" then
        square[level] = decodeFeatures(square[level])
    end
    local feature = square[level][(x % 64) * 64 + (z % 64) + 1]
    if not feature or feature == 0 then return nil end
    return level .. "_" .. feature
end

local function featureRoot(feature)
    local parent = featureParents[feature]
    if not parent or parent == feature then return feature end
    featureParents[feature] = featureRoot(parent)
    return featureParents[feature]
end

local function mergeFeatures(fromFeature, toFeature)
    local fromRoot = featureRoot(fromFeature)
    local toRoot = featureRoot(toFeature)
    if fromRoot ~= toRoot then featureParents[toRoot] = fromRoot end
end

local function featureOrder(feature)
    local level, id = feature:match("^(%d+)_(%d+)$")
    if level and id then return tonumber(level), tonumber(id) end
    return nil, nil
end

local function mergeSymmetricFeatures(first, second)
    local firstRoot = featureRoot(first)
    local secondRoot = featureRoot(second)
    if firstRoot == secondRoot then return end
    local firstLevel, firstId = featureOrder(firstRoot)
    local secondLevel, secondId = featureOrder(secondRoot)
    local firstSmaller
    if firstLevel and secondLevel then
        firstSmaller = firstLevel < secondLevel or (firstLevel == secondLevel and firstId < secondId)
    else
        firstSmaller = firstRoot < secondRoot
    end
    if firstSmaller then
        featureParents[secondRoot] = firstRoot
    else
        featureParents[firstRoot] = secondRoot
    end
end

local function ensureFeatureAliases()
    if featureAliasesReady then return end
    featureAliasesReady = true

    local featuresLoaded, configuredFeatures = pcall(require, "data/curated/features")
    local aliases = featuresLoaded and type(configuredFeatures) == "table" and configuredFeatures.aliases or nil
    if type(aliases) == "table" then
        for _, alias in ipairs(aliases) do
            if type(alias[1]) == "string" and type(alias[2]) == "string" then
                mergeFeatures(alias[2], alias[1])
            end
        end
    end

    local loaded, configuredCollision = pcall(require, "data/curated/collision")
    local overrides = loaded and type(configuredCollision) == "table" and configuredCollision.always or nil
    if type(overrides) == "table" then
        for _, row in ipairs(overrides) do
            if row[3] == row[6] then
                local fromFeature = rawFeatureAt(row[1], row[2], row[3])
                local toFeature = rawFeatureAt(row[4], row[5], row[6])
                if fromFeature and toFeature then
                    mergeSymmetricFeatures(fromFeature, toFeature)
                end
            end
        end
    end

    local generatedLoaded, generatedLocs = pcall(require, "data/generated/traversable_locs")
    local generatedAliases = generatedLoaded and type(generatedLocs) == "table" and generatedLocs.featureAliases or nil
    if type(generatedAliases) == "table" then
        for _, alias in ipairs(generatedAliases) do
            if type(alias[1]) == "string" and type(alias[2]) == "string" then
                mergeSymmetricFeatures(alias[1], alias[2])
            end
        end
    end
end

local function canonicalFeature(feature)
    if not feature then return nil end
    ensureFeatureAliases()
    return featureRoot(feature)
end

function MapFeatures.At(x, z, level)
    return canonicalFeature(rawFeatureAt(x, z, level) or MapFeatureOverrides.Resolve(x, z, level, rawFeatureAt))
end

function MapFeatures.ResolveEndpoint(x, z, level, feature)
    if MapFeatures.At(x, z, level) == feature then return x, z end
    for radius = 1, 2 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if
                    math.max(math.abs(dx), math.abs(dz)) == radius
                    and MapFeatures.At(x + dx, z + dz, level) == feature
                then
                    return x + dx, z + dz
                end
            end
        end
    end
    return x, z
end

function MapFeatures.ResolveNearby(x, z, level)
    local feature = MapFeatures.At(x, z, level)
    if feature then return feature, x, z end
    -- Interactive objects commonly occupy an unlabelled/blocked tile inside a
    -- labelled walkable surface. Fairy rings are the most common case, but the
    -- same endpoint resolution is intentionally shared by every transport.
    for radius = 1, 2 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    feature = MapFeatures.At(x + dx, z + dz, level)
                    if feature then return feature, x + dx, z + dz end
                end
            end
        end
    end
    return nil, x, z
end

MapFeatures.Canonical = canonicalFeature
return MapFeatures

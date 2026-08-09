local MapLinks = {}
local MapFeatureOverrides = require("src/map_feature_overrides")
local MapTransportData = require("src/map_transport_data")
local LinkRequirements = require("src/link_requirements")

local BASE64_VALUES = {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for index = 1, #alphabet do
    BASE64_VALUES[alphabet:sub(index, index)] = index - 1
end

local decodedSquares = {}
local missingSquares = {}
local linksByFeature
local linkBuildCoroutine
local moduleLoader = require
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

    local loaded, shard = pcall(
        moduleLoader, string.format("data/generated/features/%d", squareX))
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

local function ensureFeatureAliases()
    if featureAliasesReady then return end
    featureAliasesReady = true

    local featuresLoaded, configuredFeatures = pcall(
        moduleLoader, "data/curated/features")
    local aliases = featuresLoaded and type(configuredFeatures) == "table"
        and configuredFeatures.aliases or nil
    if type(aliases) == "table" then
        for _, alias in ipairs(aliases) do
            if type(alias[1]) == "string" and type(alias[2]) == "string" then
                mergeFeatures(alias[2], alias[1])
            end
        end
    end

    local loaded, configuredCollision = pcall(
        moduleLoader, "data/curated/collision")
    local overrides = loaded and type(configuredCollision) == "table"
        and configuredCollision.always or nil
    if type(overrides) ~= "table" then return end
    for _, row in ipairs(overrides) do
        if row[3] == row[6] then
            local fromFeature = rawFeatureAt(row[1], row[2], row[3])
            local toFeature = rawFeatureAt(row[4], row[5], row[6])
            if fromFeature and toFeature then
                mergeFeatures(fromFeature, toFeature)
            end
        end
    end
end

local function canonicalFeature(feature)
    if not feature then return nil end
    ensureFeatureAliases()
    return featureRoot(feature)
end

function MapLinks.FeatureAt(x, z, level)
    return canonicalFeature(rawFeatureAt(x, z, level)
        or MapFeatureOverrides.Resolve(x, z, level, rawFeatureAt))
end

function MapLinks.ResolveEndpoint(x, z, level, feature)
    if MapLinks.FeatureAt(x, z, level) == feature then return x, z end
    for radius = 1, 2 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius
                    and MapLinks.FeatureAt(x + dx, z + dz, level) == feature then
                    return x + dx, z + dz
                end
            end
        end
    end
    return x, z
end

local function resolveNearbyFeature(x, z, level)
    local feature = MapLinks.FeatureAt(x, z, level)
    if feature then return feature, x, z end
    -- Interactive objects commonly occupy an unlabelled/blocked tile inside a
    -- labelled walkable surface. Fairy rings are the most common case, but the
    -- same endpoint resolution is intentionally shared by every transport.
    for radius = 1, 2 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    feature = MapLinks.FeatureAt(x + dx, z + dz, level)
                    if feature then return feature, x + dx, z + dz end
                end
            end
        end
    end
    return nil, x, z
end

local function startLinkBuild()
    if linksByFeature or linkBuildCoroutine then return end
    linkBuildCoroutine = coroutine.create(function()
        local buildingLinks = {}
        local nextID = 0
        local seen = {}
        local linksLoaded, configuredLinks = pcall(
            moduleLoader, "data/curated/links")
        if not linksLoaded or type(configuredLinks) ~= "table" then
            configuredLinks = {}
        end
        local suppressedCoordinates = {}
        local suppressionRows = configuredLinks.suppressions
        if type(suppressionRows) == "table" then
            for _, row in ipairs(suppressionRows) do
                suppressedCoordinates[table.concat(row, ":")] = true
            end
        end
        local metadataByCoordinates = {}
        local metadataRows = configuredLinks.metadata
        if type(metadataRows) == "table" then
            for _, row in ipairs(metadataRows) do
                metadataByCoordinates[table.concat({
                    row.originX,
                    row.originZ,
                    row.originLevel,
                    row.destinationX,
                    row.destinationZ,
                    row.destinationLevel,
                }, ":")] = row
            end
        end

        local function addLink(link)
            if not link.originFeature or not link.destinationFeature then return end
            local coordinateKey = table.concat({
                link.originX,
                link.originZ,
                link.originLevel,
                link.destinationX,
                link.destinationZ,
                link.destinationLevel,
            }, ":")
            if suppressedCoordinates[coordinateKey] then return end
            local metadata = metadataByCoordinates[coordinateKey]
            if metadata then
                link.requirement = metadata.requirement
                link.instruction = metadata.instruction
                link.interactionRadius = metadata.interactionRadius
                link.instructionRadius = metadata.instructionRadius
            end
            link.originFeature = canonicalFeature(link.originFeature)
            link.destinationFeature = canonicalFeature(link.destinationFeature)
            local key = table.concat({
                link.originFeature,
                link.originX,
                link.originZ,
                link.destinationFeature,
                link.destinationX,
                link.destinationZ,
                link.requirement or "",
            }, ":")
            if seen[key] then return end
            seen[key] = true
            nextID = nextID + 1
            link.id = nextID
            local outgoing = buildingLinks[link.originFeature] or {}
            outgoing[#outgoing + 1] = link
            buildingLinks[link.originFeature] = outgoing
        end

        for _, row in ipairs(moduleLoader("data/generated/map_links")) do
            addLink({
                originFeature = row[1],
                originX = row[2],
                originZ = row[3],
                originLevel = row[4],
                destinationFeature = row[5],
                destinationX = row[6],
                destinationZ = row[7],
                destinationLevel = row[8],
                kind = row[9],
            })
            coroutine.yield()
        end

        for _, row in ipairs(configuredLinks.additions or {}) do
            addLink({
                originFeature = row[1],
                originX = row[2],
                originZ = row[3],
                originLevel = row[4],
                destinationFeature = row[5],
                destinationX = row[6],
                destinationZ = row[7],
                destinationLevel = row[8],
                kind = row[9],
            })
            coroutine.yield()
        end

        -- Door and other object transports do not carry feature IDs in their
        -- source table. Resolve them lazily during the same sliced warm-up
        for _, row in ipairs(MapTransportData.Load(moduleLoader)) do
            addLink({
                originFeature = MapLinks.FeatureAt(row[1], row[2], row[3]),
                originX = row[1],
                originZ = row[2],
                originLevel = row[3],
                destinationFeature = MapLinks.FeatureAt(row[4], row[5], row[6]),
                destinationX = row[4],
                destinationZ = row[5],
                destinationLevel = row[6],
                kind = row[7],
                requirement = row.requirement,
                instruction = row.instruction,
                interactionRadius = row.interactionRadius,
                instructionRadius = row.instructionRadius,
            })
            coroutine.yield()
        end
        linksByFeature = buildingLinks
    end)
end

function MapLinks.WarmStep(linkBudget)
    if linksByFeature then return true end
    startLinkBuild()
    for _ = 1, math.max(
        1,
        math.tointeger(tonumber(linkBudget) or 1) or 1
    ) do
        local succeeded, message = coroutine.resume(linkBuildCoroutine)
        if not succeeded then error(message, 0) end
        if coroutine.status(linkBuildCoroutine) == "dead" then
            linkBuildCoroutine = nil
            return true
        end
    end
    return false
end

local function ensureLinks()
    while not MapLinks.WarmStep(4096) do end
end

local function distance(x1, z1, x2, z2)
    return math.max(math.abs(x2 - x1), math.abs(z2 - z1))
end

local function heapPush(heap, state)
    local index = #heap + 1
    while index > 1 do
        local parent = index // 2
        if heap[parent].cost <= state.cost then break end
        heap[index] = heap[parent]
        index = parent
    end
    heap[index] = state
end

local function heapPop(heap)
    local root = heap[1]
    local tail = table.remove(heap)
    if #heap == 0 then return root end
    local index = 1
    while index * 2 <= #heap do
        local child = index * 2
        if child + 1 <= #heap and heap[child + 1].cost < heap[child].cost then
            child = child + 1
        end
        if tail.cost <= heap[child].cost then break end
        heap[index] = heap[child]
        index = child
    end
    heap[index] = tail
    return root
end

local function planFromState(state)
    local plan = {}
    while state and state.link do
        plan[#plan + 1] = state.link
        state = state.parent
    end
    local first, last = 1, #plan
    while first < last do
        plan[first], plan[last] = plan[last], plan[first]
        first = first + 1
        last = last - 1
    end
    for _, link in ipairs(plan) do
        link.walkOriginX, link.walkOriginZ = MapLinks.ResolveEndpoint(
            link.originX,
            link.originZ,
            link.originLevel,
            link.originFeature
        )
        link.walkDestinationX, link.walkDestinationZ = MapLinks.ResolveEndpoint(
            link.destinationX,
            link.destinationZ,
            link.destinationLevel,
            link.destinationFeature
        )
    end
    return plan
end

-- Resolve multiple destinations in one graph traversal to stay within the UI callback budget.
function MapLinks.FindPlansToTargets(sources, targets, options)
    ensureLinks()
    options = options or {}
    local results = {}
    if sources.x ~= nil then sources = { sources } end

    local targetsByFeature = {}
    local featurelessTargetsByLevel = {}
    for index, target in ipairs(targets) do
        local targetFeature = MapLinks.FeatureAt(
            target.x, target.z, target.level)
        local bucket
        if targetFeature then
            bucket = targetsByFeature[targetFeature]
            if not bucket then
                bucket = {}
                targetsByFeature[targetFeature] = bucket
            end
        else
            bucket = featurelessTargetsByLevel[target.level]
            if not bucket then
                bucket = {}
                featurelessTargetsByLevel[target.level] = bucket
            end
        end
        bucket[#bucket + 1] = {
            index = index,
            target = target,
            bestCost = math.huge,
        }
    end

    local open = {}
    local scores = {}
    for index, source in ipairs(sources) do
        local sourceFeature, resolvedSourceX, resolvedSourceZ =
            resolveNearbyFeature(source.x, source.z, source.level)
        if sourceFeature then
            local sourceID = -index
            local sourceCost = (source.cost or 0) + distance(
                source.x, source.z, resolvedSourceX, resolvedSourceZ)
            scores[sourceID] = sourceCost
            heapPush(open, {
                id = sourceID,
                feature = sourceFeature,
                x = resolvedSourceX,
                z = resolvedSourceZ,
                level = source.level,
                cost = sourceCost,
                source = source,
            })
        else
            local matching = featurelessTargetsByLevel[source.level]
            for _, candidate in ipairs(matching or {}) do
                local sourceCost = (source.cost or 0)
                    + distance(source.x, source.z,
                        candidate.target.x, candidate.target.z)
                if sourceCost < candidate.bestCost then
                    candidate.bestCost = sourceCost
                    candidate.best = {
                        x = source.x,
                        z = source.z,
                        level = source.level,
                        cost = sourceCost,
                        source = source,
                    }
                end
            end
        end
    end
    if #open == 0 then
        for level, bucket in pairs(featurelessTargetsByLevel) do
            for _, candidate in ipairs(bucket) do
                results[candidate.index] = candidate.best and {
                    plan = {},
                    cost = candidate.bestCost,
                    source = candidate.best.source,
                } or {
                    error = "No map-link region data is available for one of these tiles.",
                }
            end
            featurelessTargetsByLevel[level] = nil
        end
        for _, bucket in pairs(targetsByFeature) do
            for _, candidate in ipairs(bucket) do
                results[candidate.index] = {
                    error = "No map-link region data is available for one of these tiles.",
                }
            end
        end
        return results
    end
    while #open > 0 do
        local state = heapPop(open)
        if scores[state.id] == state.cost then
            local matching = targetsByFeature[state.feature]
            if matching then
                for _, candidate in ipairs(matching) do
                    local target = candidate.target
                    local targetCost = state.cost
                        + distance(state.x, state.z, target.x, target.z)
                    if targetCost < candidate.bestCost then
                        candidate.best = state
                        candidate.bestCost = targetCost
                    end
                end
            end
            matching = featurelessTargetsByLevel[state.level]
            if matching then
                for _, candidate in ipairs(matching) do
                    local target = candidate.target
                    local targetCost = state.cost
                        + distance(state.x, state.z, target.x, target.z)
                    if targetCost < candidate.bestCost then
                        candidate.best = state
                        candidate.bestCost = targetCost
                    end
                end
            end
            for _, link in ipairs(linksByFeature[state.feature] or {}) do
                if not link.requirement
                    or LinkRequirements.IsAvailable(options, link.requirement) then
                    local cost = state.cost
                        + distance(state.x, state.z, link.originX, link.originZ)
                        + 1
                    if scores[link.id] == nil or cost < scores[link.id] then
                        scores[link.id] = cost
                        heapPush(open, {
                            id = link.id,
                            feature = link.destinationFeature,
                            x = link.destinationX,
                            z = link.destinationZ,
                            level = link.destinationLevel,
                            cost = cost,
                            link = link,
                            parent = state,
                            source = state.source,
                        })
                    end
                end
            end
        end
    end

    local function collectCandidates(buckets)
        for _, bucket in pairs(buckets) do
            for _, candidate in ipairs(bucket) do
                if candidate.best then
                    results[candidate.index] = {
                        plan = planFromState(candidate.best),
                        cost = candidate.bestCost,
                        source = candidate.best.source,
                    }
                else
                    results[candidate.index] = {
                        error = "No ladder, stair, entrance, or other physical map link connects these areas.",
                    }
                end
            end
        end
    end
    collectCandidates(targetsByFeature)
    collectCandidates(featurelessTargetsByLevel)
    return results
end

function MapLinks.FindBestPlan(sources, targetX, targetZ, targetLevel, options)
    local targetFeature = MapLinks.FeatureAt(targetX, targetZ, targetLevel)
    options = options or {}

    ensureLinks()
    local open = {}
    local scores = {}
    local best
    local bestCost = math.huge
    for index, source in ipairs(sources) do
        local feature, resolvedSourceX, resolvedSourceZ =
            resolveNearbyFeature(source.x, source.z, source.level)
        if feature then
            local id = -index
            local cost = (source.cost or 0) + distance(
                source.x, source.z, resolvedSourceX, resolvedSourceZ)
            scores[id] = cost
            heapPush(open, {
                id = id,
                feature = feature,
                x = resolvedSourceX,
                z = resolvedSourceZ,
                level = source.level,
                cost = cost,
                source = source,
            })
        -- Featureless transport landings may opt into a small walking radius
        -- when their exact interaction-object tile is absent from the feature
        -- raster. Distant featureless landings are never assumed connected.
        elseif source.level == targetLevel
            and distance(source.x, source.z, targetX, targetZ)
                <= math.max(0, tonumber(
                    source.featurelessWalkingRadius) or 0) then
            local targetCost = (source.cost or 0)
                + distance(source.x, source.z, targetX, targetZ)
            if targetCost < bestCost then
                best = {
                    x = source.x,
                    z = source.z,
                    level = source.level,
                    cost = source.cost or 0,
                    source = source,
                }
                bestCost = targetCost
            end
        end
    end
    if #open == 0 then
        if best then return {}, nil, bestCost, best.source end
        return nil, "No map-link region data is available for one of these tiles."
    end

    while #open > 0 do
        local state = heapPop(open)
        if scores[state.id] == state.cost then
            if state.cost >= bestCost then break end
            if (targetFeature and state.feature == targetFeature)
                or (not targetFeature and state.level == targetLevel) then
                local targetCost = state.cost + distance(state.x, state.z, targetX, targetZ)
                if targetCost < bestCost then
                    best = state
                    bestCost = targetCost
                end
            end
            for _, link in ipairs(linksByFeature[state.feature] or {}) do
                if not link.requirement
                    or LinkRequirements.IsAvailable(options, link.requirement) then
                    local cost = state.cost
                        + distance(state.x, state.z, link.originX, link.originZ)
                        + 1
                    if scores[link.id] == nil or cost < scores[link.id] then
                        scores[link.id] = cost
                        heapPush(open, {
                            id = link.id,
                            feature = link.destinationFeature,
                            x = link.destinationX,
                            z = link.destinationZ,
                            level = link.destinationLevel,
                            cost = cost,
                            link = link,
                            parent = state,
                            source = state.source,
                        })
                    end
                end
            end
        end
    end
    if not best then
        return nil, "No ladder, stair, entrance, or other physical map link connects these areas."
    end

    return planFromState(best), nil, bestCost, best.source
end

function MapLinks.FindPlan(startX, startZ, startLevel, targetX, targetZ, targetLevel, options)
    local plan, planError, estimatedCost = MapLinks.FindBestPlan({ {
        x = startX,
        z = startZ,
        level = startLevel,
    } }, targetX, targetZ, targetLevel, options)
    return plan, planError, estimatedCost
end

return MapLinks

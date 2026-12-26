local Graph = {}
local MapFeatures = require("src/map_links/features")
local MapTransportData = require("src/map_links/transport_data")
local LinkRequirements = require("src/map_links/requirements")
local linksByFeature
local incomingByFeature
local linkBuildCoroutine

local function startLinkBuild()
    if linksByFeature or linkBuildCoroutine then return end
    linkBuildCoroutine = coroutine.create(function()
        local buildingLinks = {}
        local buildingIncoming = {}
        local seenIncoming = {}
        local nextID = 0
        local seen = {}
        local linksLoaded, configuredLinks = pcall(require, "data/curated/links")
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
                }, ":")] =
                    row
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
            link.originFeature = MapFeatures.Canonical(link.originFeature)
            link.destinationFeature = MapFeatures.Canonical(link.destinationFeature)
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
            if link.originFeature ~= link.destinationFeature then
                local incomingSeen = seenIncoming[link.destinationFeature]
                if not incomingSeen then
                    incomingSeen = {}
                    seenIncoming[link.destinationFeature] = incomingSeen
                end
                if not incomingSeen[link.originFeature] then
                    incomingSeen[link.originFeature] = true
                    local incoming = buildingIncoming[link.destinationFeature] or {}
                    incoming[#incoming + 1] = link.originFeature
                    buildingIncoming[link.destinationFeature] = incoming
                end
            end
        end

        for _, row in ipairs(require("data/generated/map_links")) do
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
        for _, row in ipairs(MapTransportData.Load(require)) do
            addLink({
                originFeature = MapFeatures.At(row[1], row[2], row[3]),
                originX = row[1],
                originZ = row[2],
                originLevel = row[3],
                destinationFeature = MapFeatures.At(row[4], row[5], row[6]),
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
        incomingByFeature = buildingIncoming
    end)
end

function Graph.WarmStep(linkBudget)
    if linksByFeature then return true end
    startLinkBuild()
    for _ = 1, math.max(1, math.tointeger(tonumber(linkBudget) or 1) or 1) do
        local succeeded, message = coroutine.resume(linkBuildCoroutine)
        if not succeeded then
            linkBuildCoroutine = nil
            error(message, 0)
        end
        if coroutine.status(linkBuildCoroutine) == "dead" then
            linkBuildCoroutine = nil
            return true
        end
    end
    return false
end

local function ensureLinks()
    while not Graph.WarmStep(4096) do
    end
end

function Graph.Links()
    ensureLinks()
    return linksByFeature
end

function Graph.ReachableFromTargets(targetFeatures)
    ensureLinks()
    local reachable = {}
    local queue = {}
    local head = 1
    for feature in pairs(targetFeatures) do
        if not reachable[feature] then
            reachable[feature] = true
            queue[#queue + 1] = feature
        end
    end
    while head <= #queue do
        local feature = queue[head]
        head = head + 1
        local incoming = incomingByFeature[feature]
        if incoming then
            for _, originFeature in ipairs(incoming) do
                if not reachable[originFeature] then
                    reachable[originFeature] = true
                    queue[#queue + 1] = originFeature
                end
            end
        end
    end
    return reachable
end

function Graph.ReachableFromSources(sourceFeatures, options)
    ensureLinks()
    local reachable = {}
    local queue = {}
    local head = 1
    for feature in pairs(sourceFeatures) do
        if not reachable[feature] then
            reachable[feature] = true
            queue[#queue + 1] = feature
        end
    end
    while head <= #queue do
        local feature = queue[head]
        head = head + 1
        local outgoing = linksByFeature[feature]
        if outgoing then
            for index = 1, #outgoing do
                local link = outgoing[index]
                local dest = link.destinationFeature
                if
                    not reachable[dest]
                    and (not link.requirement or LinkRequirements.IsAvailable(options, link.requirement))
                then
                    reachable[dest] = true
                    queue[#queue + 1] = dest
                end
            end
        end
    end
    return reachable
end

return Graph

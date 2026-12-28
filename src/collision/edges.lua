local Edges = {}
local MapTransportData = require("src/map_links/transport_data")
local LinkRequirements = require("src/map_links/requirements")
local moduleLoader = require
local openDoorEdges
local stileEdges
local railingEdges
local traversableOverrideEdges
local conditionalOverrideEdges
local doorDescriptions, stileDescriptions, railingDescriptions, overrideDescriptions, conditionalDescriptions

local function doorDirectionBit(dx, dz)
    -- Shared direction encoding for boolean and metadata indexes.
    if dx == -1 then return 1 end
    if dx == 1 then return 2 end
    if dz == -1 then return 4 end
    if dz == 1 then return 8 end
    return 0
end
local function describeEdge(index, x, z, toX, toZ, level, row)
    local byLevel = index[level] or {}
    index[level] = byLevel
    local key = x * 16384 + z
    local byTile = byLevel[key] or {}
    byLevel[key] = byTile
    local bit = doorDirectionBit(toX - x, toZ - z)
    local rows = byTile[bit] or {}
    byTile[bit] = rows
    rows[#rows + 1] = row
end

local function isOrdinaryOpenBarrier(kind)
    local name = string.lower(tostring(kind or ""))
    local ordinaryBarrier = name:match("^door %(") or name:match("^large door %(") or name:match("^gate %(")
    if not ordinaryBarrier or not name:find("open", 1, true) then return false end
    local genericBarrier = name:match(": door$") or name:match(": large door$") or name:match(": gate$")
    return genericBarrier ~= nil
        and not name:find("require", 1, true)
        and not name:find("key", 1, true)
        and not name:find("locked", 1, true)
end

local function loadGatedDoorKeys()
    local gated = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/links")
    local metadataRows = loaded and type(configured) == "table" and configured.metadata or nil
    if type(metadataRows) ~= "table" then return gated end
    for _, row in ipairs(metadataRows) do
        if type(row.requirement) == "string" and row.requirement ~= "" then
            gated[table.concat({
                row.originX,
                row.originZ,
                row.originLevel,
                row.destinationX,
                row.destinationZ,
                row.destinationLevel,
            }, ":")] =
                true
        end
    end
    return gated
end

local function ensureOpenDoorEdges()
    if openDoorEdges then return end
    openDoorEdges = {}
    doorDescriptions = {}
    local gatedDoors = loadGatedDoorKeys()
    for _, row in ipairs(MapTransportData.Load(moduleLoader)) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        local edgeKey = table.concat({ fromX, fromZ, fromLevel, toX, toZ, toLevel }, ":")
        if
            fromLevel == toLevel
            and math.abs(toX - fromX) + math.abs(toZ - fromZ) == 1
            and not row.requirement
            and not gatedDoors[edgeKey]
            and isOrdinaryOpenBarrier(row[7])
        then
            local levelEdges = openDoorEdges[fromLevel]
            if not levelEdges then
                levelEdges = {}
                openDoorEdges[fromLevel] = levelEdges
            end
            local tileKey = fromX * 16384 + fromZ
            levelEdges[tileKey] = (levelEdges[tileKey] or 0) | doorDirectionBit(toX - fromX, toZ - fromZ)
            describeEdge(doorDescriptions, fromX, fromZ, toX, toZ, fromLevel, row)
        end
    end
    local loaded, generated = pcall(moduleLoader, "data/generated/traversable_locs")
    local doors = loaded and type(generated) == "table" and generated.doors or nil
    if type(doors) == "table" then
        for _, row in ipairs(doors) do
            local fromX, fromZ, fromLevel = row[1], row[2], row[3]
            local toX, toZ, toLevel = row[4], row[5], row[6]
            if fromLevel == toLevel and math.abs(toX - fromX) + math.abs(toZ - fromZ) == 1 then
                local levelEdges = openDoorEdges[fromLevel]
                if not levelEdges then
                    levelEdges = {}
                    openDoorEdges[fromLevel] = levelEdges
                end
                local forwardBit = doorDirectionBit(toX - fromX, toZ - fromZ)
                local reverseBit = doorDirectionBit(fromX - toX, fromZ - toZ)
                local fromKey = fromX * 16384 + fromZ
                local toKey = toX * 16384 + toZ
                levelEdges[fromKey] = (levelEdges[fromKey] or 0) | forwardBit
                levelEdges[toKey] = (levelEdges[toKey] or 0) | reverseBit
                describeEdge(doorDescriptions, fromX, fromZ, toX, toZ, fromLevel, row)
                describeEdge(doorDescriptions, toX, toZ, fromX, fromZ, fromLevel, row)
            end
        end
    end
end

local function isOpenDoorEdge(fromX, fromZ, toX, toZ, level)
    ensureOpenDoorEdges()
    local levelEdges = openDoorEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function walkCorridor(edges, fromX, fromZ, toX, toZ, level, requirement, descriptions, row)
    local dx = toX == fromX and 0 or (toX > fromX and 1 or -1)
    local dz = toZ == fromZ and 0 or (toZ > fromZ and 1 or -1)
    local x, z = fromX, fromZ
    local levelEdges = edges[level] or {}
    edges[level] = levelEdges
    while x ~= toX or z ~= toZ do
        local nextX, nextZ = x + dx, z + dz
        describeEdge(descriptions, x, z, nextX, nextZ, level, row)
        describeEdge(descriptions, nextX, nextZ, x, z, level, row)
        local key = x * 16384 + z
        local reverseKey = nextX * 16384 + nextZ
        local bit = doorDirectionBit(dx, dz)
        local reverseBit = doorDirectionBit(-dx, -dz)
        if requirement then
            levelEdges[key] = levelEdges[key] or {}
            levelEdges[reverseKey] = levelEdges[reverseKey] or {}
            local forward = levelEdges[key][bit] or {}
            local reverse = levelEdges[reverseKey][reverseBit] or {}
            forward[requirement] = true
            reverse[requirement] = true
            levelEdges[key][bit] = forward
            levelEdges[reverseKey][reverseBit] = reverse
        else
            levelEdges[key] = (levelEdges[key] or 0) | bit
            levelEdges[reverseKey] = (levelEdges[reverseKey] or 0) | reverseBit
        end
        x, z = nextX, nextZ
    end
end

local function ensureStileEdges()
    if stileEdges then return end
    stileEdges = {}
    stileDescriptions = {}
    local loaded, generated = pcall(moduleLoader, "data/generated/traversable_locs")
    local corridors = loaded and type(generated) == "table" and generated.stiles or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel and (fromX == toX or fromZ == toZ) then
            walkCorridor(stileEdges, fromX, fromZ, toX, toZ, fromLevel, nil, stileDescriptions, row)
        end
    end
end

local function isStileEdge(fromX, fromZ, toX, toZ, level)
    ensureStileEdges()
    local levelEdges = stileEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function ensureRailingEdges()
    if railingEdges then return end
    railingEdges = {}
    railingDescriptions = {}
    local loaded, generated = pcall(moduleLoader, "data/generated/traversable_locs")
    local corridors = loaded and type(generated) == "table" and generated.railings or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel and (fromX == toX or fromZ == toZ) then
            walkCorridor(railingEdges, fromX, fromZ, toX, toZ, fromLevel, nil, railingDescriptions, row)
        end
    end
end

local function isRailingEdge(fromX, fromZ, toX, toZ, level)
    ensureRailingEdges()
    local levelEdges = railingEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function ensureTraversableOverrideEdges()
    if traversableOverrideEdges then return end
    traversableOverrideEdges = {}
    overrideDescriptions = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table" and configured.always or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel and (fromX == toX or fromZ == toZ) then
            walkCorridor(traversableOverrideEdges, fromX, fromZ, toX, toZ, fromLevel, nil, overrideDescriptions, row)
        end
    end
end

local function isTraversableOverrideEdge(fromX, fromZ, toX, toZ, level)
    ensureTraversableOverrideEdges()
    local levelEdges = traversableOverrideEdges[level]
    if not levelEdges then return false end
    local directions = levelEdges[fromX * 16384 + fromZ] or 0
    return directions & doorDirectionBit(toX - fromX, toZ - fromZ) ~= 0
end

local function ensureConditionalOverrideEdges()
    if conditionalOverrideEdges then return end
    conditionalOverrideEdges = {}
    conditionalDescriptions = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table" and configured.conditional or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        local requirement = row.requirement or row[8]
        if fromLevel == toLevel and type(requirement) == "string" and (fromX == toX or fromZ == toZ) then
            walkCorridor(
                conditionalOverrideEdges,
                fromX,
                fromZ,
                toX,
                toZ,
                fromLevel,
                requirement,
                conditionalDescriptions,
                row
            )
        end
    end
end

local function isConditionalOverrideEdge(fromX, fromZ, toX, toZ, level, options)
    ensureConditionalOverrideEdges()
    local levelEdges = conditionalOverrideEdges[level]
    local byDirection = levelEdges and levelEdges[fromX * 16384 + fromZ]
    local requirements = byDirection and byDirection[doorDirectionBit(toX - fromX, toZ - fromZ)]
    if not requirements then return false end
    for requirement in pairs(requirements) do
        if LinkRequirements.IsAvailable(options, requirement) then return true end
    end
    return false
end

function Edges.DescribeTraversal(fromX, fromZ, toX, toZ, level, options)
    if math.abs(toX - fromX) + math.abs(toZ - fromZ) ~= 1 then return nil end
    ensureTraversableOverrideEdges()
    ensureConditionalOverrideEdges()
    ensureStileEdges()
    ensureRailingEdges()
    ensureOpenDoorEdges()
    local bit = doorDirectionBit(toX - fromX, toZ - fromZ)
    local function rows(index)
        local byLevel = index[level]
        local byTile = byLevel and byLevel[fromX * 16384 + fromZ]
        return byTile and byTile[bit]
    end
    local unconditional = rows(overrideDescriptions)
    local row = unconditional and unconditional[1]
    if not row then
        for _, candidate in ipairs(rows(conditionalDescriptions) or {}) do
            if LinkRequirements.IsAvailable(options, candidate.requirement or candidate[8]) then
                row = candidate
                break
            end
        end
    end
    local kind = "collision_override"
    if not row then
        local stiles = rows(stileDescriptions)
        row = stiles and stiles[1]
        kind = "stile"
    end
    if not row then
        local railings = rows(railingDescriptions)
        row = railings and railings[1]
        kind = "railing"
    end
    if not row then
        local doors = rows(doorDescriptions)
        row = doors and doors[1]
        kind = "door"
    end
    if not row then return nil end
    local description = row[7]
    local named = type(description) == "string" and description ~= ""
    return {
        kind = kind,
        name = named and description or "Collision override",
        instruction = named and description or "Cross collision override",
        originX = fromX,
        originZ = fromZ,
        originLevel = level,
        destinationX = toX,
        destinationZ = toZ,
        destinationLevel = level,
    }
end

function Edges.SetLoader(loader)
    moduleLoader = loader or require
    openDoorEdges = nil
    stileEdges = nil
    railingEdges = nil
    traversableOverrideEdges = nil
    conditionalOverrideEdges = nil
    doorDescriptions, stileDescriptions, railingDescriptions, overrideDescriptions, conditionalDescriptions =
        nil, nil, nil, nil, nil
end

Edges.IsOpenDoor = isOpenDoorEdge
Edges.IsStile = isStileEdge
Edges.IsRailing = isRailingEdge
Edges.IsTraversable = isTraversableOverrideEdge
Edges.IsConditional = isConditionalOverrideEdge
return Edges

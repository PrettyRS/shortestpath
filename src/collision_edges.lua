local Edges = {}
local MapTransportData = require("src/map_transport_data")
local LinkRequirements = require("src/link_requirements")
local moduleLoader = require
local openDoorEdges
local traversableOverrideEdges
local conditionalOverrideEdges

local function doorDirectionBit(dx, dz)
    if dx == -1 then return 1 end
    if dx == 1 then return 2 end
    if dz == -1 then return 4 end
    if dz == 1 then return 8 end
    return 0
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

local function ensureOpenDoorEdges()
    if openDoorEdges then return end
    openDoorEdges = {}
    for _, row in ipairs(MapTransportData.Load(moduleLoader)) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if
            fromLevel == toLevel
            and math.abs(toX - fromX) + math.abs(toZ - fromZ) == 1
            and isOrdinaryOpenBarrier(row[7])
        then
            local levelEdges = openDoorEdges[fromLevel]
            if not levelEdges then
                levelEdges = {}
                openDoorEdges[fromLevel] = levelEdges
            end
            local tileKey = fromX * 16384 + fromZ
            levelEdges[tileKey] = (levelEdges[tileKey] or 0) | doorDirectionBit(toX - fromX, toZ - fromZ)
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

local function walkCorridor(edges, fromX, fromZ, toX, toZ, level, requirement)
    local dx = toX == fromX and 0 or (toX > fromX and 1 or -1)
    local dz = toZ == fromZ and 0 or (toZ > fromZ and 1 or -1)
    local x, z = fromX, fromZ
    local levelEdges = edges[level] or {}
    edges[level] = levelEdges
    while x ~= toX or z ~= toZ do
        local nextX, nextZ = x + dx, z + dz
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

local function ensureTraversableOverrideEdges()
    if traversableOverrideEdges then return end
    traversableOverrideEdges = {}
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table" and configured.always or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        if fromLevel == toLevel and (fromX == toX or fromZ == toZ) then
            walkCorridor(traversableOverrideEdges, fromX, fromZ, toX, toZ, fromLevel)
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
    local loaded, configured = pcall(moduleLoader, "data/curated/collision")
    local corridors = loaded and type(configured) == "table" and configured.conditional or nil
    if type(corridors) ~= "table" then return end
    for _, row in ipairs(corridors) do
        local fromX, fromZ, fromLevel = row[1], row[2], row[3]
        local toX, toZ, toLevel = row[4], row[5], row[6]
        local requirement = row.requirement or row[8]
        if fromLevel == toLevel and type(requirement) == "string" and (fromX == toX or fromZ == toZ) then
            walkCorridor(conditionalOverrideEdges, fromX, fromZ, toX, toZ, fromLevel, requirement)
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

function Edges.SetLoader(loader)
    moduleLoader = loader or require
    openDoorEdges = nil
    traversableOverrideEdges = nil
    conditionalOverrideEdges = nil
end

Edges.IsOpenDoor = isOpenDoorEdge
Edges.IsTraversable = isTraversableOverrideEdge
Edges.IsConditional = isConditionalOverrideEdge
return Edges

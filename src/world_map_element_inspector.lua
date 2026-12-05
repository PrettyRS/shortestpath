local Inspector = {}

local SPRITES = require("src/world_map_poi_sprites")
local Probe = require("src/world_map_probe")
local MAX_DEFINITIONS, MAX_REPORTED = 8192, 64
local MAX_TEXT_BYTES = 80
local KNOWN_IDS = { 526, 536 }
local KNOWN = {}
for _, elementID in ipairs(KNOWN_IDS) do
    KNOWN[elementID] = true
end

local function quoted(value)
    if value == nil then return "nil" end
    local truncated = #value > MAX_TEXT_BYTES
    local last = truncated and utf8.offset(value, 0, MAX_TEXT_BYTES + 1) - 1 or #value
    local safe = value:sub(1, last):gsub("[%c]", " ")
    return string.format("%q", safe .. (truncated and "<truncated>" or ""))
end

local function number(value)
    return value == nil and "nil" or tostring(value)
end

local function summaryLine(result)
    Probe.Emit(
        "poi-definition-summary visited=%d matchedScanned=%d matches=%s reported=%d limit=%s outputLimit=%s coordinates=not-exposed source=config-definitions-only knownLookups=%d knownFound=%d knownMissing=%s criteria=known-id,bank-shop-store-name,supplied-sprite visibility=unclassified pairsFound=%d pairsReported=%d counterparts=%d pairing=exact-name-_RS3",
        result.visited,
        result.matchedScanned,
        result.matches == nil and "unavailable" or tostring(result.matches),
        result.reported,
        result.limit,
        result.outputLimit,
        result.knownLookups,
        result.knownFound,
        result.knownMissing,
        result.pairsFound,
        result.pairsReported,
        result.counterparts
    )
end

local function excluded(folded)
    return folded and (folded:find("workshop", 1, true) or folded:find("%f[%w]quest%f[%W]"))
end

local function selection(elementID, folded, sprite, hover)
    if KNOWN[elementID] then return "known-id" end
    if excluded(folded) then return nil end
    if folded then
        if folded:find("bank", 1, true) then return "name:bank" end
        if folded:find("shop", 1, true) then return "name:shop" end
        if folded:find("store", 1, true) then return "name:store" end
    end
    if SPRITES[sprite] or SPRITES[hover] then return "sprite" end
end

local function variant(folded)
    if not folded or folded == "" then return "unknown" end
    local base = folded:match("^(.*)_rs3$")
    if base then
        if base == "" or base:match("_rs3$") then return "unknown" end
        return "rs3", base
    end
    return "base", folded
end

local function indexName(names, elementID, folded)
    if not folded or folded == "" then return end
    local previous = names[folded]
    if previous == nil then
        names[folded] = elementID
    elseif previous ~= elementID then
        names[folded] = false
    end
end

local function candidate(elementID, element)
    local name, sprite, hover = element.configName, element.spriteID, element.spriteMouseOverID
    local folded = name and name:lower()
    local reason = selection(elementID, folded, sprite, hover)
    if not reason then return nil, folded end
    return {
        id = elementID,
        name = name,
        folded = folded,
        sprite = sprite,
        hover = hover,
        reason = reason,
    },
        folded
end

local function family(record, names, partial)
    local kind, baseName = variant(record.folded)
    local baseID, rs3ID = kind == "base" and record.id or nil, kind == "rs3" and record.id or nil
    if kind == "unknown" then return baseID, rs3ID, kind, "unpaired" end
    local ownName = record.folded
    local otherName = kind == "base" and ownName .. "_rs3" or baseName
    if names[ownName] == false or names[otherName] == false then
        return baseID, rs3ID, kind, "ambiguous-name"
    end
    local otherID = names[otherName]
    if otherID and otherID ~= record.id and not excluded(otherName) then
        if kind == "base" then
            rs3ID = otherID
        else
            baseID = otherID
        end
        return baseID, rs3ID, kind, "complete"
    end
    return baseID, rs3ID, kind, partial and "unobserved" or "unpaired"
end

local function priority(group, candidates)
    if KNOWN[group.base] or KNOWN[group.rs3] then return 0 end
    if group.state == "complete" then return 1 end
    if group.kind == "rs3" then return 2 end
    local record = candidates[group.id]
    return record.reason == "sprite" and 4 or 3
end

local function report(namespace, record, baseID, rs3ID, kind, state)
    local element = namespace.FromID(record.id)
    local name = record.name or element.configName
    local sprite = record.sprite
    if sprite == nil then sprite = element.spriteID end
    local hover = record.hover
    if hover == nil then hover = element.spriteMouseOverID end
    local spriteName, hoverName = SPRITES[sprite], SPRITES[hover]
    local fields = "none"
    if spriteName then
        fields = hoverName and "both" or "sprite"
    elseif hoverName then
        fields = "hover"
    end
    Probe.Emit(
        "poi-definition-match element=%d name=%s category=%s sprite=%s spriteName=%s hover=%s hoverName=%s matched=%s text=%s subject=%s multi=%s listable=%s selection=%s apiID=%s showOnMiniMap=%s minimapIconScale=%s pair=%s:%s variant=%s pairState=%s",
        record.id,
        quoted(name),
        number(element.category),
        number(sprite),
        quoted(spriteName),
        number(hover),
        quoted(hoverName),
        fields,
        quoted(element.text),
        quoted(element.subjectText),
        tostring(element.isMultiMapElement),
        tostring(element.listable),
        record.reason,
        number(element.id),
        tostring(element.showOnMiniMap),
        number(element.minimapIconScale),
        number(baseID),
        number(rs3ID),
        kind,
        state
    )
end

local function emit(namespace, candidates, elementID, group, kind)
    local record = candidates[elementID] or { id = elementID, reason = "counterpart" }
    report(namespace, record, group.base, group.rs3, kind, group.state)
end

-- A one-shot definition query, independent of the world-map interface's lifetime.
-- Definitions identify sprite artwork but expose no marker placement or world coordinates.
function Inspector.Run()
    local namespace = config and config.MapElement
    if namespace == nil then
        local result = {
            visited = 0,
            matchedScanned = 0,
            reported = 0,
            limit = "unavailable",
            outputLimit = "none",
            knownLookups = 0,
            knownFound = 0,
            knownMissing = "unavailable",
            pairsFound = 0,
            pairsReported = 0,
            counterparts = 0,
        }
        summaryLine(result)
        return result
    end

    -- Index names once, including definitions that do not pass the artwork/name predicate.
    -- Retain only the discovery fields of candidates; retrieve reported proxies by ID.
    local names, candidates, knownPresent, missing = {}, {}, {}, {}
    local knownFound, knownSeen = 0, 0
    for _, elementID in ipairs(KNOWN_IDS) do
        local element = namespace.FromID(elementID)
        if element then
            knownPresent[elementID] = true
            knownFound = knownFound + 1
            local record, name = candidate(elementID, element)
            candidates[elementID] = record
            indexName(names, elementID, name)
        else
            missing[#missing + 1] = tostring(elementID)
        end
    end

    local visited, matchedScanned = 0, 0
    local limit = "none"
    for elementID, element in pairs(namespace) do
        if visited == MAX_DEFINITIONS then
            limit = "definitions"
            break
        end
        visited = visited + 1
        if knownPresent[elementID] then
            knownSeen = knownSeen + 1
            matchedScanned = matchedScanned + 1
        else
            local record, name = candidate(elementID, element)
            indexName(names, elementID, name)
            if record then
                candidates[elementID] = record
                matchedScanned = matchedScanned + 1
            end
        end
    end

    local groupsByID, groups = {}, {}
    local additional, pairsFound = 0, 0
    for _, record in pairs(candidates) do
        local baseID, rs3ID, kind, state = family(record, names, limit ~= "none")
        local groupID = state == "complete" and baseID or record.id
        if not groupsByID[groupID] then
            local group = {
                id = groupID,
                base = baseID,
                rs3 = rs3ID,
                kind = kind,
                state = state,
            }
            group.priority = priority(group, candidates)
            groupsByID[groupID] = group
            groups[#groups + 1] = group
            if state == "complete" then pairsFound = pairsFound + 1 end
            if state == "complete" and not candidates[baseID] then
                additional = additional + 1
            elseif state == "complete" and not candidates[rs3ID] then
                additional = additional + 1
            end
        end
    end
    table.sort(
        groups,
        function(a, b)
            return a.priority < b.priority or (a.priority == b.priority and a.id < b.id)
        end
    )

    local reported, pairsReported = 0, 0
    for _, group in ipairs(groups) do
        if reported == MAX_REPORTED then break end
        local size = group.state == "complete" and 2 or 1
        if reported + size <= MAX_REPORTED then
            if size == 2 then pairsReported = pairsReported + 1 end
            if size == 2 then
                emit(namespace, candidates, group.base, group, "base")
                emit(namespace, candidates, group.rs3, group, "rs3")
            else
                emit(namespace, candidates, group.id, group, group.kind)
            end
            reported = reported + size
        end
    end

    local observed = matchedScanned + knownFound - knownSeen + additional
    local result = {
        visited = visited,
        matchedScanned = matchedScanned,
        reported = reported,
        limit = limit,
        outputLimit = observed > reported and "definitions" or "none",
        knownLookups = #KNOWN_IDS,
        knownFound = knownFound,
        knownMissing = #missing > 0 and table.concat(missing, ",") or "none",
        pairsFound = pairsFound,
        pairsReported = pairsReported,
        counterparts = additional,
    }
    if limit == "none" then result.matches = observed end
    summaryLine(result)
    return result
end

return Inspector

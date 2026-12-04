local Tracker = {}
Tracker.__index = Tracker

local PREFIX = "[ShortestPath map inspect] "
local SPRITES = require("src/world_map_poi_sprites")
local ROOT_NAMES = {
    "WORLDMAP_V2__GAME_WORLD",
    "WORLDMAP_V2_UI__WORLDMAP_OVERLAY",
    "WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER",
    "WORLDMAP_V2_UI__MAINWIN",
}
local COLLECTION_TYPES = {
    "LAYER", "PANEL", "GRID", "PAGED_LAYER", "PAGED_CAROUSEL", "GROUP_BOX",
}
local COLLECTIONS = {}
for _, name in ipairs(COLLECTION_TYPES) do
    local kind = ui.ComponentType[name]
    if kind ~= nil then COLLECTIONS[kind] = true end
end
local MAX_VISITS, MAX_CHANGES = 2048, 64
local MAX_MAP_MATCHES, MAX_OUTSIDE_MATCHES = 64, 8
local FIELDS = {
    "parent", "type", "scope", "visible", "visibleGlobal", "alpha", "rgba",
    "spriteID", "content", "x", "y", "width", "height",
}

local function inPlayerFamily(nodeKey, prefix)
    return prefix ~= nil and nodeKey ~= nil and nodeKey:find(prefix, 1, true) == 1
end

local function markPlayerPins(nodes)
    local seen = {}
    for nodeKey in pairs(nodes) do
        if not seen[nodeKey] then
            local path, cursor = {}, nodeKey
            while cursor and nodes[cursor] and not seen[cursor] do
                seen[cursor] = true
                path[#path + 1] = cursor
                if nodes[cursor].playerPin then break end
                cursor = nodes[cursor].parent
            end
            local belongs = cursor and nodes[cursor] and nodes[cursor].playerPin or false
            for _, member in ipairs(path) do nodes[member].playerPin = belongs end
        end
    end
end

local function key(component)
    return string.format("%d:%d:%d:%d", component.interfaceID, component.staticID,
        component.categoryID, component.dynamicID)
end

local function value(item)
    if item == nil then return "nil" end
    return tostring(item)
end

local function text(item)
    if item == nil then return "nil" end
    item = item:gsub("\r", "\\r"):gsub("\n", "\\n")
    if #item > 80 then item = item:sub(1, 80) .. "<truncated>" end
    return string.format("%q", item)
end

local function state(node)
    if not node then return "absent" end
    return string.format("parent=%s type=%s scope=%s xy=(%s,%s) size=(%s,%s) visible=%s visibleGlobal=%s alpha=%s rgba=%s sprite=%s text=%s",
        value(node.parent), value(node.type), node.scope, value(node.x), value(node.y),
        value(node.width), value(node.height), value(node.visible), value(node.visibleGlobal),
        value(node.alpha), value(node.rgba), value(node.spriteID), text(node.content))
end

local function scan()
    local roots, queue, nodes = 0, {}, {}
    local pinID = id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE
    local pinPrefix = pinID and string.format("%d:%d:", pinID >> 16, pinID & 0xFFFF)
    local viewport
    for _, name in ipairs(ROOT_NAMES) do
        local combinedID = id.Component[name]
        if combinedID ~= nil then
            local component = ui.Interfaces:GetComponent(combinedID)
            if component then
                local componentKey = key(component)
                if nodes[componentKey] == nil then
                    roots = roots + 1
                    queue[#queue + 1] = { component = component }
                    -- A marker prevents overlapping native roots from entering the queue twice.
                    nodes[componentKey] = false
                end
                if name == ROOT_NAMES[1] then viewport = component end
                if name == ROOT_NAMES[3] and component.width > 0 and component.height > 0 then
                    viewport = component
                end
            end
        end
    end
    local left, top, right, bottom
    if viewport then
        local xy = viewport.xyGlobal
        left, top = xy.x, xy.y
        right, bottom = left + viewport.width, top + viewport.height
    end
    local visits, head = 0, 1
    while head <= #queue do
        local entry = queue[head]
        local component = entry.component
        head = head + 1
        local componentKey = key(component)
        local parent = component.parent
        local parentKey = parent and key(parent) or entry.parent
        local xy = component.xyGlobal
        local width, height = component.width, component.height
        local kind = component.type
        local node = {
            parent = parentKey,
            type = kind,
            visible = component.visible,
            visibleGlobal = component.visibleGlobal,
            alpha = component.alpha,
            rgba = component.rgba,
            x = xy.x, y = xy.y, width = width, height = height,
            scope = left and width > 0 and height > 0 and xy.x < right and xy.y < bottom
                and xy.x + width > left and xy.y + height > top and "map" or "outside-map",
            playerPin = inPlayerFamily(componentKey, pinPrefix) or inPlayerFamily(parentKey, pinPrefix),
        }
        if kind == ui.ComponentType.SPRITE then node.spriteID = component.spriteID end
        if kind == ui.ComponentType.LABEL then node.content = component.content end
        nodes[componentKey] = node
        if COLLECTIONS[kind] then
            local function visit(child)
                visits = visits + 1
                if visits >= MAX_VISITS then return true end
                if child then
                    local childKey = key(child)
                    if nodes[childKey] == nil then
                        nodes[childKey] = false
                        queue[#queue + 1] = { component = child, parent = componentKey }
                    end
                end
                return false
            end
            component:IterateStaticComponents(visit)
            if visits >= MAX_VISITS then return nil, roots, visits end
            component:IterateDynamicComponents(visit)
            if visits >= MAX_VISITS then return nil, roots, visits end
        end
    end
    if pinPrefix then markPlayerPins(nodes) end
    return nodes, roots, visits
end

-- Independent query returning roots, visits, mapMatches, outsideMapMatches,
-- reportedMap, reportedOutsideMap, limit, and outputLimit; incomplete counts are nil.
function Tracker.FindSprites()
    local nodes, roots, visits = scan()
    if not nodes then
        local summary = {
            roots = roots, visits = visits, reportedMap = 0, reportedOutsideMap = 0,
            limit = "visits", outputLimit = "none",
        }
        log(PREFIX .. string.format("poi-sprite-summary roots=%d visits=%d matches=unavailable mapMatches=unavailable outsideMapMatches=unavailable reportedMap=0 reportedOutsideMap=0 limit=visits outputLimit=none units=ui",
            roots, visits))
        return summary
    end

    local mapVisible, mapHidden, outsideVisible, outsideHidden = {}, {}, {}, {}
    for nodeKey, node in pairs(nodes) do
        if node.type == ui.ComponentType.SPRITE then
            local name = SPRITES[node.spriteID]
            if name then
                local records = node.scope == "map"
                    and (node.visibleGlobal and mapVisible or mapHidden)
                    or (node.visibleGlobal and outsideVisible or outsideHidden)
                records[#records + 1] = { key = nodeKey, node = node, name = name }
            end
        end
    end
    local mapMatches = #mapVisible + #mapHidden
    local outsideMapMatches = #outsideVisible + #outsideHidden
    local reportedMap = math.min(mapMatches, MAX_MAP_MATCHES)
    local reportedOutsideMap = math.min(outsideMapMatches, MAX_OUTSIDE_MATCHES)
    local function report(records, remaining)
        if remaining == 0 then return 0 end
        table.sort(records, function(a, b) return a.key < b.key end)
        for index = 1, math.min(#records, remaining) do
            local record = records[index]
            log(PREFIX .. string.format("poi-sprite-match id=%s name=%s %s playerPin=%s",
                record.key, record.name, state(record.node), value(record.node.playerPin)))
        end
        return remaining - math.min(#records, remaining)
    end
    local remainingMap = report(mapVisible, MAX_MAP_MATCHES)
    report(mapHidden, remainingMap)
    local remainingOutside = report(outsideVisible, MAX_OUTSIDE_MATCHES)
    report(outsideHidden, remainingOutside)

    local outputLimits = {}
    if mapMatches > MAX_MAP_MATCHES then outputLimits[#outputLimits + 1] = "map" end
    if outsideMapMatches > MAX_OUTSIDE_MATCHES then outputLimits[#outputLimits + 1] = "outside-map" end
    local summary = {
        roots = roots, visits = visits, mapMatches = mapMatches,
        outsideMapMatches = outsideMapMatches, reportedMap = reportedMap,
        reportedOutsideMap = reportedOutsideMap, limit = "none",
        outputLimit = #outputLimits > 0 and table.concat(outputLimits, ",") or "none",
    }
    log(PREFIX .. string.format("poi-sprite-summary roots=%d visits=%d matches=%d mapMatches=%d outsideMapMatches=%d reportedMap=%d reportedOutsideMap=%d limit=none outputLimit=%s units=ui",
        roots, visits, mapMatches + outsideMapMatches, mapMatches, outsideMapMatches,
        reportedMap, reportedOutsideMap, summary.outputLimit))
    return summary
end

local function differences(before, after)
    if not before or not after then return { presence = true } end
    local fields
    for _, name in ipairs(FIELDS) do
        if before[name] ~= after[name] then
            if not fields then fields = {} end
            fields[name] = true
        end
    end
    return fields
end

function Tracker.new()
    return setmetatable({
        samples = 0, maxVisited = 0, changes = {}, changed = 0,
        outsideMapChanges = 0, playerPinChanges = 0,
    }, Tracker)
end

function Tracker:Sample()
    if self.finished or self.limit then return false end
    local nodes, roots, visits = scan()
    self.maxVisited = math.max(self.maxVisited, visits)
    if not nodes then
        self.limit = "visits"
        return false
    end
    if not self.previous then
        self.previous = nodes
        self.samples = 1
        local count = 0
        for _ in pairs(nodes) do count = count + 1 end
        log(PREFIX .. string.format("poi-baseline roots=%d nodes=%d visits=%d", roots, count, visits))
        return true
    end

    local deltas = {}
    local previous = self.previous
    local outsideMapChanges, playerPinChanges = 0, 0
    local function classify(nodeKey, before, after, fields)
        if (before and before.playerPin) or (after and after.playerPin) then
            playerPinChanges = playerPinChanges + 1
        elseif self.changes[nodeKey] or (before and before.scope == "map")
                or (after and after.scope == "map") then
            deltas[nodeKey] = { before, after, fields }
        else
            outsideMapChanges = outsideMapChanges + 1
        end
    end
    for nodeKey, node in pairs(nodes) do
        local old = previous[nodeKey]
        if old then
            local fields = differences(old, node)
            if fields then
                classify(nodeKey, old, node, fields)
            elseif old.playerPin == node.playerPin then
                nodes[nodeKey] = old
            end
        else
            classify(nodeKey, nil, node, { presence = true })
        end
    end
    for nodeKey, old in pairs(previous) do
        if not nodes[nodeKey] then
            classify(nodeKey, old, nil, { presence = true })
        end
    end
    self.outsideMapChanges = self.outsideMapChanges + outsideMapChanges
    self.playerPinChanges = self.playerPinChanges + playerPinChanges
    local changedKeys = {}
    for nodeKey in pairs(deltas) do changedKeys[#changedKeys + 1] = nodeKey end
    table.sort(changedKeys)
    for _, nodeKey in ipairs(changedKeys) do
        local delta = deltas[nodeKey]
        local change = self.changes[nodeKey]
        if not change and self.changed == MAX_CHANGES then
            self.limit = "changes"
        else
            if not change then
                change = { first = delta[1], counts = {}, transitions = 0 }
                self.changes[nodeKey] = change
                self.changed = self.changed + 1
            end
            change.last = delta[2]
            change.transitions = change.transitions + 1
            for field in pairs(delta[3]) do
                change.counts[field] = (change.counts[field] or 0) + 1
            end
        end
    end
    self.previous = nodes
    self.samples = self.samples + 1
    return self.limit == nil
end

function Tracker:Finish(reason)
    if self.finished then return end
    self.finished = true
    local keys = {}
    for nodeKey in pairs(self.changes) do keys[#keys + 1] = nodeKey end
    table.sort(keys)
    for _, nodeKey in ipairs(keys) do
        local change = self.changes[nodeKey]
        local counts = {}
        if change.counts.presence then
            counts[#counts + 1] = "presence=" .. change.counts.presence
        end
        for _, field in ipairs(FIELDS) do
            if change.counts[field] then counts[#counts + 1] = field .. "=" .. change.counts[field] end
        end
        log(PREFIX .. string.format("poi-change id=%s transitions=%d fields=%s before={%s} after={%s}",
            nodeKey, change.transitions, table.concat(counts, ","), state(change.first), state(change.last)))
    end
    log(PREFIX .. string.format("poi-summary reason=%s samples=%d changed=%d maxVisited=%d limit=%s outsideMapChanges=%d playerPinChanges=%d",
        value(reason):gsub("[\r\n]", " "), self.samples, self.changed, self.maxVisited,
        self.limit or "none", self.outsideMapChanges, self.playerPinChanges))
    self.previous, self.changes = nil, nil
end

return Tracker

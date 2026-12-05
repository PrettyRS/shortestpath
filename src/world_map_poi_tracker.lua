local Probe = require("src/world_map_probe")
local Scan = require("src/world_map_poi_scan")

local Tracker = {}
Tracker.__index = Tracker
local MAX_CHANGES = 64
local FIELDS = {
    "parent",
    "type",
    "scope",
    "visible",
    "visibleGlobal",
    "alpha",
    "rgba",
    "spriteID",
    "content",
    "x",
    "y",
    "width",
    "height",
}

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
        samples = 0,
        maxVisited = 0,
        changes = {},
        changed = 0,
        outsideMapChanges = 0,
        playerPinChanges = 0,
    }, Tracker)
end

function Tracker:Sample()
    if self.finished or self.limit then return false end
    local nodes, roots, visits = Scan.Run()
    self.maxVisited = math.max(self.maxVisited, visits)
    if not nodes then
        self.limit = "visits"
        return false
    end
    if not self.previous then
        self.previous = nodes
        self.samples = 1
        local count = 0
        for _ in pairs(nodes) do
            count = count + 1
        end
        log(Probe.PREFIX .. string.format("poi-baseline roots=%d nodes=%d visits=%d", roots, count, visits))
        return true
    end

    local deltas = {}
    local previous = self.previous
    local outsideMapChanges, playerPinChanges = 0, 0
    local function classify(nodeKey, before, after, fields)
        if (before and before.playerPin) or (after and after.playerPin) then
            playerPinChanges = playerPinChanges + 1
        elseif self.changes[nodeKey] or (before and before.scope == "map") or (after and after.scope == "map") then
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
    for nodeKey in pairs(deltas) do
        changedKeys[#changedKeys + 1] = nodeKey
    end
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
    for nodeKey in pairs(self.changes) do
        keys[#keys + 1] = nodeKey
    end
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
        log(
            Probe.PREFIX
                .. string.format(
                    "poi-change id=%s transitions=%d fields=%s before={%s} after={%s}",
                    nodeKey,
                    change.transitions,
                    table.concat(counts, ","),
                    Scan.Describe(change.first),
                    Scan.Describe(change.last)
                )
        )
    end
    log(
        Probe.PREFIX
            .. string.format(
                "poi-summary reason=%s samples=%d changed=%d maxVisited=%d limit=%s outsideMapChanges=%d playerPinChanges=%d",
                Scan.Value(reason):gsub("[\r\n]", " "),
                self.samples,
                self.changed,
                self.maxVisited,
                self.limit or "none",
                self.outsideMapChanges,
                self.playerPinChanges
            )
    )
    self.previous, self.changes = nil, nil
end

return Tracker

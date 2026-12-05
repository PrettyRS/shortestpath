local Probe = require("src/world_map_probe")
local SPRITES = require("src/world_map_poi_sprites")

local Scan = {}
local ROOT_NAMES = {
    "WORLDMAP_V2__GAME_WORLD",
    "WORLDMAP_V2_UI__WORLDMAP_OVERLAY",
    "WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER",
    "WORLDMAP_V2_UI__MAINWIN",
}
local MAX_VISITS = 2048
local MAX_MAP_MATCHES, MAX_OUTSIDE_MATCHES = 64, 8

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
            for _, member in ipairs(path) do
                nodes[member].playerPin = belongs
            end
        end
    end
end
function Scan.Value(item)
    if item == nil then return "nil" end
    return tostring(item)
end

local function text(item)
    if item == nil then return "nil" end
    item = item:gsub("\r", "\\r"):gsub("\n", "\\n")
    if #item > 80 then item = item:sub(1, 80) .. "<truncated>" end
    return string.format("%q", item)
end

function Scan.Describe(node)
    if not node then return "absent" end
    return string.format(
        "parent=%s type=%s scope=%s xy=(%s,%s) size=(%s,%s) visible=%s visibleGlobal=%s alpha=%s rgba=%s sprite=%s text=%s",
        Scan.Value(node.parent),
        Scan.Value(node.type),
        node.scope,
        Scan.Value(node.x),
        Scan.Value(node.y),
        Scan.Value(node.width),
        Scan.Value(node.height),
        Scan.Value(node.visible),
        Scan.Value(node.visibleGlobal),
        Scan.Value(node.alpha),
        Scan.Value(node.rgba),
        Scan.Value(node.spriteID),
        text(node.content)
    )
end

function Scan.Run()
    local roots, queue, nodes = 0, {}, {}
    local pinID = id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE
    local pinPrefix = pinID and string.format("%d:%d:", pinID >> 16, pinID & 0xFFFF)
    local viewport
    for _, name in ipairs(ROOT_NAMES) do
        local combinedID = id.Component[name]
        if combinedID ~= nil then
            local component = ui.Interfaces:GetComponent(combinedID)
            if component then
                local componentKey = Probe.ComponentKey(component)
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
        local componentKey = Probe.ComponentKey(component)
        local parent = component.parent
        local parentKey = parent and Probe.ComponentKey(parent) or entry.parent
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
            x = xy.x,
            y = xy.y,
            width = width,
            height = height,
            scope = left
                    and width > 0
                    and height > 0
                    and xy.x < right
                    and xy.y < bottom
                    and xy.x + width > left
                    and xy.y + height > top
                    and "map"
                or "outside-map",
            playerPin = inPlayerFamily(componentKey, pinPrefix) or inPlayerFamily(parentKey, pinPrefix),
        }
        if kind == ui.ComponentType.SPRITE then node.spriteID = component.spriteID end
        if kind == ui.ComponentType.LABEL then node.content = component.content end
        nodes[componentKey] = node
        if Probe.IsCollection(kind) then
            local function visit(child)
                visits = visits + 1
                if visits >= MAX_VISITS then return true end
                if child then
                    local childKey = Probe.ComponentKey(child)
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
function Scan.FindSprites()
    local nodes, roots, visits = Scan.Run()
    if not nodes then
        local summary = {
            roots = roots,
            visits = visits,
            reportedMap = 0,
            reportedOutsideMap = 0,
            limit = "visits",
            outputLimit = "none",
        }
        log(
            Probe.PREFIX
                .. string.format(
                    "poi-sprite-summary roots=%d visits=%d matches=unavailable mapMatches=unavailable outsideMapMatches=unavailable reportedMap=0 reportedOutsideMap=0 limit=visits outputLimit=none units=ui",
                    roots,
                    visits
                )
        )
        return summary
    end

    local mapVisible, mapHidden, outsideVisible, outsideHidden = {}, {}, {}, {}
    for nodeKey, node in pairs(nodes) do
        if node.type == ui.ComponentType.SPRITE then
            local name = SPRITES[node.spriteID]
            if name then
                local records = node.scope == "map" and (node.visibleGlobal and mapVisible or mapHidden)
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
            log(
                Probe.PREFIX
                    .. string.format(
                        "poi-sprite-match id=%s name=%s %s playerPin=%s",
                        record.key,
                        record.name,
                        Scan.Describe(record.node),
                        Scan.Value(record.node.playerPin)
                    )
            )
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
        roots = roots,
        visits = visits,
        mapMatches = mapMatches,
        outsideMapMatches = outsideMapMatches,
        reportedMap = reportedMap,
        reportedOutsideMap = reportedOutsideMap,
        limit = "none",
        outputLimit = #outputLimits > 0 and table.concat(outputLimits, ",") or "none",
    }
    log(
        Probe.PREFIX
            .. string.format(
                "poi-sprite-summary roots=%d visits=%d matches=%d mapMatches=%d outsideMapMatches=%d reportedMap=%d reportedOutsideMap=%d limit=none outputLimit=%s units=ui",
                roots,
                visits,
                mapMatches + outsideMapMatches,
                mapMatches,
                outsideMapMatches,
                reportedMap,
                reportedOutsideMap,
                summary.outputLimit
            )
    )
    return summary
end

return Scan

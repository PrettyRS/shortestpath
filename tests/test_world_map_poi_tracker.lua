package.path = "./?.lua;./?/init.lua;" .. package.path

local logs = {}
log = function(line)
    assert(not line:find("\n", 1, true) and not line:find("\r", 1, true), "one observation per log line")
    logs[#logs + 1] = line
end

ui = { ComponentType = {
    LAYER = 1, PANEL = 2, GRID = 3, PAGED_LAYER = 4, PAGED_CAROUSEL = 5, GROUP_BOX = 6,
    SPRITE = 7, LABEL = 8, RECTANGLE = 9,
} }
local names = {
    "WORLDMAP_V2__GAME_WORLD",
    "WORLDMAP_V2_UI__WORLDMAP_OVERLAY",
    "WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER",
    "WORLDMAP_V2_UI__MAINWIN",
}
id = { Component = {} }
for index, name in ipairs(names) do id.Component[name] = (1465 << 16) | index end

local generation, loaded, lookups = 0, {}, {}
local function element(kind, staticID, x, y, width, height)
    return {
        type = kind, interfaceID = 1465, staticID = staticID, categoryID = -1, dynamicID = -1,
        x = x, y = y, width = width, height = height, visible = true, alpha = 1,
        rgba = 0xFFFFFFFF, static = {}, dynamic = {},
    }
end
local function attach(parent, child, dynamic)
    child.parent = parent
    local list = dynamic and parent.dynamic or parent.static
    list[#list + 1] = child
    return child
end
local function wrapper(node)
    local born = generation
    return setmetatable({}, { __index = function(_, property)
        assert(born == generation, "native wrapper retained across samples")
        if property == "parent" then return node.parent and wrapper(node.parent) end
        if property == "xyGlobal" then return { x = node.x, y = node.y } end
        if property == "visibleGlobal" then
            local cursor = node
            while cursor do
                if not cursor.visible then return false end
                cursor = cursor.parent
            end
            return true
        end
        if property == "IterateStaticComponents" or property == "IterateDynamicComponents" then
            local list = property == "IterateStaticComponents" and node.static or node.dynamic
            return function(_, callback)
                for _, child in ipairs(list) do
                    if callback(wrapper(child), child.visible) then return end
                end
            end
        end
        if property == "spriteID" then
            assert(node.type == ui.ComponentType.SPRITE, "sprite only on sprites")
        elseif property == "content" then
            assert(node.type == ui.ComponentType.LABEL, "text only on labels")
        end
        return node[property]
    end })
end
ui.Interfaces = { GetComponent = function(_, combinedID)
    lookups[#lookups + 1] = combinedID
    return loaded[combinedID] and wrapper(loaded[combinedID])
end }
local Tracker = require("src/world_map_poi_tracker")
local function scene()
    logs, lookups, loaded = {}, {}, {}
    local world = element(ui.ComponentType.LAYER, 1, 0, 0, 400, 400)
    local overlay = element(ui.ComponentType.LAYER, 2, 0, 0, 0, 0)
    local hover = element(ui.ComponentType.LAYER, 3, 0, 0, 0, 0)
    local mainwin = element(ui.ComponentType.LAYER, 4, 500, 0, 180, 400)
    loaded[id.Component[names[1]]] = world
    loaded[id.Component[names[2]]] = overlay
    loaded[id.Component[names[3]]] = hover
    loaded[id.Component[names[4]]] = mainwin
    return world, overlay, hover, mainwin
end
local function sample(tracker)
    generation = generation + 1
    return tracker:Sample()
end
local function query()
    generation = generation + 1
    return Tracker.FindSprites()
end
local function match(fragment)
    for _, line in ipairs(logs) do
        if line:find(fragment, 1, true) then return line end
    end
end
local function count(fragment)
    local found = 0
    for _, line in ipairs(logs) do
        if line:find(fragment, 1, true) then found = found + 1 end
    end
    return found
end
local function nodeLine(staticID)
    return match("poi-change id=1465:" .. staticID .. ":-1:-1 ")
end
local function assertPrimitiveSnapshot(tracker)
    for _, node in pairs(tracker.previous) do
        for field, value in pairs(node) do
            assert(type(value) ~= "table" and type(value) ~= "userdata" and type(value) ~= "function",
                "native handle retained in snapshot: " .. field)
        end
    end
end

-- A hidden zero-size parent must still expose its hidden descendants, then their flashes.
do
    local world, overlay, _, mainwin = scene()
    local shell = attach(overlay, element(ui.ComponentType.PANEL, 11, 0, 0, 0, 0))
    shell.visible = false
    local pin = attach(shell, element(ui.ComponentType.SPRITE, 12, 100, 110, 16, 16), true)
    pin.spriteID = 71
    local label = attach(shell, element(ui.ComponentType.LABEL, 13, 118, 110, 36, 16), true)
    label.content = "old\r\ntext"
    local unknown = attach(world, element(987, 14, 150, 150, 9, 9))
    local legend = attach(mainwin, element(ui.ComponentType.SPRITE, 15, 560, 80, 12, 12))
    legend.spriteID = 72
    local tracker = Tracker.new()
    assert(#lookups == 0 and #logs == 0, "constructor must not query native UI")
    assert(sample(tracker) and tracker.samples == 1)
    assert(match("poi-baseline roots=4 nodes=9 visits=5") and #logs == 1, "baseline is counts only")
    assertPrimitiveSnapshot(tracker)
    assert(sample(tracker) and #logs == 1 and tracker.samples == 2, "unchanged scan is silent")
    shell.visible = true
    pin.alpha, pin.spriteID, pin.rgba = 0.25, 73, 0xAABBCCDD
    label.content = string.rep("Q", 120) .. "\nSECOND LINE"
    unknown.x = 170
    assert(sample(tracker))
    shell.visible = false
    pin.alpha, pin.spriteID, pin.rgba = 1, 71, 0xFFFFFFFF
    label.content = "old\r\ntext"
    unknown.x = 150
    assert(sample(tracker))
    assertPrimitiveSnapshot(tracker)
    assert(tracker.changed == 3, "hidden descendants and generic leaf remain relevant")
    assert(tracker.outsideMapChanges == 2, "zero-size shell changes are outside the viewport")
    tracker:Finish("complete")
    assert(count("poi-change ") == 3 and count("poi-summary ") == 1)
    local sprite = nodeLine(12)
    assert(sprite:find("visibleGlobal=2", 1, true) and sprite:find("alpha=2", 1, true)
        and sprite:find("rgba=2", 1, true) and sprite:find("spriteID=2", 1, true)
        and sprite:find("parent=1465:11:-1:-1", 1, true)
        and sprite:find("scope=map", 1, true), "a flash returning to baseline must survive")
    assert(nodeLine(13):find("content=2", 1, true))
    assert(not nodeLine(13):find("SECOND LINE", 1, true), "the diff reports first/last states only")
    assert(not nodeLine(15), "stationary outside-map legend must not appear")
    assert(match("changed=3") and match("outsideMapChanges=2 playerPinChanges=0")
        and tracker.previous == nil and tracker.changes == nil)
    local total = #logs
    tracker:Finish("again")
    assert(#logs == total and not sample(tracker), "finish must be idempotent and terminal")
end

-- A pan moves map icons without moving the stationary legend. Scope can itself change.
do
    local world, _, _, mainwin = scene()
    local icon = attach(world, element(ui.ComponentType.SPRITE, 20, 200, 200, 20, 20))
    local edge = attach(world, element(ui.ComponentType.RECTANGLE, 21, 390, 40, 12, 12))
    attach(mainwin, element(ui.ComponentType.LABEL, 22, 530, 80, 100, 20)).content = "Legend"
    local tracker = Tracker.new()
    assert(sample(tracker))
    icon.x, icon.y = 150, 230
    edge.x = 410
    assert(sample(tracker))
    tracker:Finish("pan")
    assert(nodeLine(20):find("scope=map", 1, true)
        and nodeLine(20):find("xy=(200,200)", 1, true)
        and nodeLine(20):find("xy=(150,230)", 1, true))
    assert(nodeLine(21):find("scope=1", 1, true)
        and nodeLine(21):find("scope=outside-map", 1, true))
    assert(not nodeLine(22) and match("outsideMapChanges=0 playerPinChanges=0"))
end

-- The map's full-width canvas includes its legend; prefer the actual map-content rectangle.
do
    local _, _, hover, mainwin = scene()
    hover.x, hover.y, hover.width, hover.height = 100, 0, 300, 400
    local legend = attach(mainwin, element(ui.ComponentType.LABEL, 23, 10, 80, 60, 16))
    legend.content = "Banks"
    local tracker = Tracker.new()
    assert(sample(tracker))
    legend.alpha = 0.5
    assert(sample(tracker))
    tracker:Finish("legend")
    assert(not nodeLine(23) and match("changed=0")
        and match("outsideMapChanges=1 playerPinChanges=0"),
        "the mouseover viewport excludes legend changes inside the full canvas")
end

-- Hidden legend activity and repeated player-pin family pulses cannot consume the map record budget.
do
    local world, overlay, hover, mainwin = scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    hover.x, hover.y, hover.width, hover.height = 100, 0, 300, 400
    local legend = {}
    for index = 1, 70 do
        local label = attach(mainwin, element(ui.ComponentType.LABEL, 200 + index, 520, index, 12, 12))
        label.visible = false
        label.content = "off"
        legend[#legend + 1] = label
    end
    local pin = attach(overlay, element(ui.ComponentType.LAYER, 60, 170, 140, 20, 20))
    local pulse = attach(pin, element(ui.ComponentType.SPRITE, 61, 170, 140, 12, 12))
    pulse.spriteID = 200
    local tooltip = attach(pin, element(ui.ComponentType.LABEL, 62, 174, 143, 45, 14))
    tooltip.content = "off"
    local icon = attach(world, element(ui.ComponentType.SPRITE, 70, 180, 160, 12, 12))
    icon.spriteID = pulse.spriteID -- Equal artwork does not make an unrelated map icon part of the pin family.
    local tracker = Tracker.new()
    assert(sample(tracker) and tracker.changed == 0)
    for _, label in ipairs(legend) do label.content = "on" end
    pin.alpha, pulse.spriteID, tooltip.content, tooltip.parent = 0.5, 201, "on", pulse
    icon.alpha = 0.5
    assert(sample(tracker) and tracker.changed == 1 and not tracker.limit)
    assert(tracker.outsideMapChanges == 70 and tracker.playerPinChanges == 3 and #logs == 1)
    legend[1].content = "off"
    pin.alpha, pulse.spriteID, tooltip.content, tooltip.parent = 1, 200, "off", pin
    assert(sample(tracker) and tracker.changed == 1 and #logs == 1)
    legend[1].content = "on"
    pin.alpha, pulse.spriteID, tooltip.content = 0.5, 201, "on"
    assert(sample(tracker) and tracker.changed == 1 and not tracker.limit)
    assert(tracker.outsideMapChanges == 72 and tracker.playerPinChanges == 9)
    local transient = attach(pin, element(ui.ComponentType.LABEL, 63, 173, 141, 42, 12))
    transient.content = "temporary"
    assert(sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 10)
    pin.static = { pulse, tooltip }
    assert(sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 11)
    tracker:Finish("flashes")
    assert(count("poi-change ") == 1 and nodeLine(70) and not nodeLine(60)
        and not nodeLine(61) and not nodeLine(62) and not nodeLine(63) and not nodeLine(201))
    assert(match("samples=6 changed=1") and match("outsideMapChanges=72 playerPinChanges=11"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Native parent metadata wins even when a leaf is reached through an overlapping root first.
do
    local world, overlay = scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local pin = attach(overlay, element(ui.ComponentType.LAYER, 60, 170, 140, 20, 20))
    local pivot = attach(overlay, element(ui.ComponentType.LAYER, 61, 170, 140, 20, 20))
    local leaf = attach(pivot, element(ui.ComponentType.SPRITE, 62, 170, 140, 12, 12))
    leaf.spriteID = 22360
    world.dynamic = { leaf }
    local tracker = Tracker.new()
    assert(sample(tracker))
    pivot.parent = pin
    assert(sample(tracker) and tracker.changed == 0 and tracker.playerPinChanges == 1)
    world.dynamic, pivot.static = {}, {}
    assert(sample(tracker) and tracker.changed == 0 and tracker.playerPinChanges == 2,
        "unchanged descendants must retain updated pin ancestry before a later removal")
    tracker:Finish("reparented tooltip")
    assert(count("poi-change ") == 0 and match("playerPinChanges=2"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Parent aliases must not create an unbounded native ancestor walk.
do
    local world = scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local first = element(ui.ComponentType.LAYER, 61, 20, 20, 10, 10)
    local second = element(ui.ComponentType.LAYER, 62, 30, 20, 10, 10)
    first.visible, second.visible = false, false
    first.parent, second.parent = second, first
    world.static = { first, second }
    local tracker = Tracker.new()
    assert(sample(tracker))
    first.alpha = 0.5
    assert(sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 0)
    tracker:Finish("parent aliases")
    assert(nodeLine(61) and match("limit=none"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Transient presence is retained across adjacent complete snapshots, even when readded.
do
    local world = scene()
    local tracker = Tracker.new()
    assert(sample(tracker))
    local icon = attach(world, element(ui.ComponentType.SPRITE, 30, 20, 30, 12, 12))
    icon.spriteID = 301
    assert(sample(tracker))
    world.static = {}
    assert(sample(tracker))
    attach(world, icon)
    assert(sample(tracker))
    tracker:Finish("manual")
    assert(count("poi-change ") == 1 and nodeLine(30):find("presence=3", 1, true)
        and nodeLine(30):find("transitions=3", 1, true)
        and nodeLine(30):find("before={absent}", 1, true)
        and nodeLine(30):find("after={parent=1465:1:-1:-1", 1, true))
end

-- A relevant icon remains tracked after exiting the viewport, including disappearance and re-entry.
do
    local world = scene()
    local icon = attach(world, element(ui.ComponentType.RECTANGLE, 33, 410, 70, 12, 12))
    local unrelated = attach(world, element(ui.ComponentType.RECTANGLE, 34, 430, 100, 5, 5))
    local tracker = Tracker.new()
    assert(sample(tracker))
    icon.x = 395
    assert(sample(tracker) and tracker.changed == 1)
    icon.x = 420
    assert(sample(tracker) and tracker.changed == 1)
    icon.alpha = 0.5
    unrelated.alpha = 0.5
    assert(sample(tracker) and tracker.changed == 1 and tracker.outsideMapChanges == 1)
    world.static = { unrelated }
    assert(sample(tracker) and tracker.changed == 1)
    attach(world, icon)
    assert(sample(tracker) and tracker.changed == 1)
    tracker:Finish("enter exit")
    assert(nodeLine(33):find("transitions=5", 1, true)
        and nodeLine(33):find("presence=2", 1, true)
        and nodeLine(33):find("scope=2", 1, true)
        and not nodeLine(34))
    assert(match("outsideMapChanges=1 playerPinChanges=0"))
end

-- Deduplicate overlapping roots and freshly-created wrappers by native identity; cycles terminate.
do
    local world, overlay = scene()
    loaded[id.Component[names[4]]] = nil
    loaded[id.Component[names[2]]] = world
    local item = attach(world, element(ui.ComponentType.LAYER, 31, 25, 30, 10, 10))
    world.dynamic[#world.dynamic + 1] = item
    item.dynamic[#item.dynamic + 1] = world -- A malformed cyclic wrapper cannot enqueue the root again.
    attach(overlay, element(ui.ComponentType.LABEL, 32, 30, 30, 10, 10)).content = "unused"
    local tracker = Tracker.new()
    assert(sample(tracker))
    assert(match("poi-baseline roots=2 nodes=3 visits=3"), "dedup must use IDs, not wrapper objects")
    assert(#lookups == 4 and lookups[1] == id.Component[names[1]]
        and lookups[2] == id.Component[names[2]] and lookups[3] == id.Component[names[3]]
        and lookups[4] == id.Component[names[4]], "root lookup order is explicit")
    item.x = 60
    assert(sample(tracker))
    tracker:Finish("cycle")
    assert(count("poi-change ") == 1 and nodeLine(31))
end

-- A hit on the raw callback budget cannot publish partial nodes or infer removals.
do
    local world, overlay = scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local surviving = attach(world, element(ui.ComponentType.RECTANGLE, 40, 10, 10, 5, 5))
    local outside = attach(overlay, element(ui.ComponentType.LABEL, 41, 500, 20, 20, 10))
    outside.content = "before"
    local pin = attach(overlay, element(ui.ComponentType.SPRITE, 60, 20, 20, 10, 10))
    pin.spriteID = 42
    local tracker = Tracker.new()
    assert(sample(tracker))
    outside.content, pin.alpha = "after", 0.5
    world.static = {}
    for _ = 1, 2048 do world.dynamic[#world.dynamic + 1] = surviving end
    assert(not sample(tracker) and tracker.limit == "visits" and tracker.samples == 1)
    tracker:Finish("budget")
    assert(count("poi-change ") == 0 and match("samples=1 changed=0 maxVisited=2048 limit=visits")
        and match("outsideMapChanges=0 playerPinChanges=0"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- The record cap retains bounded evidence, including when a whole POI category changes at once.
do
    local world = scene()
    local tracker = Tracker.new()
    assert(sample(tracker))
    for index = 1, 64 do
        attach(world, element(ui.ComponentType.RECTANGLE, 100 + index, index, 10, 3, 3))
    end
    assert(sample(tracker) and tracker.changed == 64 and #logs == 1)
    attach(world, element(ui.ComponentType.RECTANGLE, 165, 70, 10, 3, 3))
    assert(not sample(tracker) and tracker.limit == "changes" and tracker.samples == 3)
    tracker:Finish("budget")
    assert(count("poi-change ") == 64 and match("samples=3 changed=64")
        and not nodeLine(165) and match("limit=changes"),
        "overflow must preserve existing observations and identify the bounded report")
end

do
    local world = scene()
    local tracker = Tracker.new()
    assert(sample(tracker))
    for index = 1, 65 do
        attach(world, element(ui.ComponentType.RECTANGLE, 100 + index, index, 10, 3, 3))
    end
    assert(not sample(tracker) and tracker.limit == "changes")
    tracker:Finish("many flashes")
    assert(count("poi-change ") == 64 and nodeLine(101) and not nodeLine(165)
        and match("changed=64") and match("limit=changes"),
        "a large first toggle must report bounded evidence rather than discard every observed change")
end

-- Unknown root constants are skipped rather than probing unrelated interfaces.
do
    scene()
    local missing = id.Component[names[3]]
    id.Component[names[3]] = nil
    local tracker = Tracker.new()
    assert(sample(tracker) and match("poi-baseline roots=3 nodes=3 visits=0"))
    assert(#lookups == 3)
    tracker:Finish("missing root")
    id.Component[names[3]] = missing
end

-- Payload rendering is bounded and line-safe, without discarding changes to source text.
do
    local world = scene()
    local label = attach(world, element(ui.ComponentType.LABEL, 50, 20, 20, 30, 10))
    label.content = string.rep("a", 100)
    local tracker = Tracker.new()
    assert(sample(tracker))
    label.content = string.rep("b", 100) .. "\r\n"
    assert(sample(tracker))
    tracker:Finish("line\nbreak")
    assert(nodeLine(50):find("content=1", 1, true)
        and nodeLine(50):find("<truncated>", 1, true)
        and not nodeLine(50):find(string.rep("a", 81), 1, true))
    assert(match("reason=line break"))
end

-- Direct ID queries include unchanged, hidden, and outside-map sprites without diff state.
do
    local world, _, _, mainwin = scene()
    local visible = attach(world, element(ui.ComponentType.SPRITE, 90, 30, 30, 12, 12))
    visible.spriteID = 22360
    world.dynamic[#world.dynamic + 1] = visible -- Overlapping references report one native ID.
    local hiddenParent = attach(world, element(ui.ComponentType.LAYER, 11, 0, 0, 0, 0))
    hiddenParent.visible = false
    local hidden = attach(hiddenParent, element(ui.ComponentType.SPRITE, 12, 40, 40, 8, 8))
    hidden.spriteID, hidden.alpha = 22360, 0.25
    attach(mainwin, element(ui.ComponentType.SPRITE, 13, 520, 20, 10, 10)).spriteID = 22360
    attach(world, element(ui.ComponentType.RECTANGLE, 14, 50, 50, 5, 5)).spriteID = 22360
    for index, spriteID in ipairs({ 22343, 22382, 22446 }) do
        attach(world, element(ui.ComponentType.SPRITE, 14 + index, 60, 60, 5, 5)).spriteID = spriteID
    end
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 12
    local tracker = Tracker.new()
    assert(sample(tracker))
    logs = {}
    local first = query()
    assert(first.roots == 4 and first.visits > 0 and first.mapMatches == 2
        and first.outsideMapMatches == 1 and first.reportedMap == 2
        and first.reportedOutsideMap == 1 and first.limit == "none"
        and first.outputLimit == "none")
    for _, field in pairs(first) do
        assert(type(field) ~= "table" and type(field) ~= "userdata",
            "direct queries must return primitive summaries, not native handles")
    end
    assert(count("poi-sprite-match ") == 3 and logs[1]:find("id=1465:90:-1:-1 name=GENERAL_STORE", 1, true)
        and logs[1]:find("scope=map xy=(30,30)", 1, true)
        and logs[1]:find("playerPin=false", 1, true)
        and logs[2]:find("id=1465:12:-1:-1 name=GENERAL_STORE", 1, true)
        and logs[2]:find("visibleGlobal=false alpha=0.25", 1, true)
        and logs[2]:find("playerPin=true", 1, true)
        and logs[3]:find("id=1465:13:-1:-1 name=GENERAL_STORE", 1, true)
        and logs[3]:find("scope=outside-map", 1, true)
        and not match("poi-sprite-match id=1465:14:")
        and not match("poi-sprite-match id=1465:15:")
        and not match("poi-sprite-match id=1465:16:")
        and not match("poi-sprite-match id=1465:17:"))
    assert(match("poi-sprite-summary roots=4 visits=")
        and match("matches=3 mapMatches=2 outsideMapMatches=1 reportedMap=2 reportedOutsideMap=1 limit=none outputLimit=none units=ui"))
    local firstLine = logs[1]
    logs = {}
    local second = query()
    assert(second.mapMatches == 2 and second.outsideMapMatches == 1
        and logs[1] == firstLine and count("poi-sprite-match ") == 3,
        "unchanged sprites must match on every direct query")
    visible.x = 65
    logs = {}
    local moved = query()
    assert(moved.mapMatches == 2 and logs[1]:find("xy=(65,30)", 1, true)
        and tracker.samples == 1, "pan refreshes geometry without altering timed diff state")
    logs = {}
    assert(sample(tracker))
    tracker:Finish("pan")
    assert(nodeLine(90) and nodeLine(90):find("x=1", 1, true))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Generate every supplied native ID: two holes excluded, all other IDs count as matches.
do
    local world = scene()
    for spriteID = 22336, 22445 do
        if spriteID ~= 22343 and spriteID ~= 22382 then
            local offset = spriteID - 22336
            local sprite = attach(world, element(ui.ComponentType.SPRITE,
                100 + offset, 10 + (offset % 20) * 15, 10 + (offset // 20) * 15, 6, 6))
            sprite.spriteID = spriteID
        end
    end
    local result = query()
    assert(result.mapMatches == 108 and result.outsideMapMatches == 0
        and result.reportedMap == 64 and result.reportedOutsideMap == 0
        and result.outputLimit == "map" and result.limit == "none")
    assert(count("poi-sprite-match ") == 64 and logs[1]:find("name=GOBLIN_RAID_SITE", 1, true)
        and match("name=GENERAL_STORE ")
        and match("matches=108 mapMatches=108 outsideMapMatches=0 reportedMap=64 reportedOutsideMap=0 limit=none outputLimit=map units=ui"))
end

-- Match caps are independent: hidden map and outside floods cannot displace visible map evidence.
do
    local world, _, _, mainwin = scene()
    local hiddenParent = attach(world, element(ui.ComponentType.LAYER, 50, 0, 0, 0, 0))
    hiddenParent.visible = false
    for index = 1, 75 do
        attach(hiddenParent, element(ui.ComponentType.SPRITE, 99 + index, 20, 20, 6, 6)).spriteID = 22445
    end
    attach(world, element(ui.ComponentType.SPRITE, 900, 20, 20, 6, 6)).spriteID = 22445
    for index = 1, 20 do
        attach(mainwin, element(ui.ComponentType.SPRITE, 999 + index, 530, 20, 6, 6)).spriteID = 22445
    end
    local result = query()
    assert(result.mapMatches == 76 and result.outsideMapMatches == 20
        and result.reportedMap == 64 and result.reportedOutsideMap == 8
        and result.outputLimit == "map,outside-map")
    assert(count("poi-sprite-match ") == 72
        and logs[1]:find("id=1465:900:-1:-1 name=CLANS_VEXILLUM", 1, true)
        and logs[2]:find("id=1465:100:-1:-1", 1, true)
        and logs[64]:find("scope=map", 1, true)
        and logs[65]:find("scope=outside-map", 1, true)
        and logs[72]:find("scope=outside-map", 1, true)
        and match("matches=96 mapMatches=76 outsideMapMatches=20 reportedMap=64 reportedOutsideMap=8 limit=none outputLimit=map,outside-map units=ui"))
end

-- Zero is meaningful only on a complete scan; a budget hit never reports absence.
do
    scene()
    local result = query()
    assert(result.mapMatches == 0 and result.outsideMapMatches == 0
        and result.reportedMap == 0 and result.reportedOutsideMap == 0
        and result.limit == "none" and result.outputLimit == "none"
        and #logs == 1 and match("matches=0 mapMatches=0 outsideMapMatches=0"))
end
do
    local world = scene()
    local sprite = attach(world, element(ui.ComponentType.SPRITE, 100, 20, 20, 8, 8))
    sprite.spriteID = 22360
    for _ = 1, 2048 do world.dynamic[#world.dynamic + 1] = sprite end
    local result = query()
    assert(result.roots == 4 and result.visits == 2048
        and result.mapMatches == nil and result.outsideMapMatches == nil
        and result.reportedMap == 0 and result.reportedOutsideMap == 0
        and result.limit == "visits" and result.outputLimit == "none")
    assert(#logs == 1 and count("poi-sprite-match ") == 0
        and match("poi-sprite-summary roots=4 visits=2048 matches=unavailable mapMatches=unavailable outsideMapMatches=unavailable")
        and match("reportedMap=0 reportedOutsideMap=0 limit=visits outputLimit=none units=ui"))
end

print("world-map POI tracker tests passed")

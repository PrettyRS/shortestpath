package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_poi_fixture").new()
-- A relevant icon remains tracked after exiting the viewport, including disappearance and re-entry.
do
    local world = h.scene()
    local icon = h.attach(world, h.element(ui.ComponentType.RECTANGLE, 33, 410, 70, 12, 12))
    local unrelated = h.attach(world, h.element(ui.ComponentType.RECTANGLE, 34, 430, 100, 5, 5))
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    icon.x = 395
    assert(h.sample(tracker) and tracker.changed == 1)
    icon.x = 420
    assert(h.sample(tracker) and tracker.changed == 1)
    icon.alpha = 0.5
    unrelated.alpha = 0.5
    assert(h.sample(tracker) and tracker.changed == 1 and tracker.outsideMapChanges == 1)
    world.static = { unrelated }
    assert(h.sample(tracker) and tracker.changed == 1)
    h.attach(world, icon)
    assert(h.sample(tracker) and tracker.changed == 1)
    tracker:Finish("enter exit")
    assert(
        h.nodeLine(33):find("transitions=5", 1, true)
            and h.nodeLine(33):find("presence=2", 1, true)
            and h.nodeLine(33):find("scope=2", 1, true)
            and not h.nodeLine(34)
    )
    assert(h.match("outsideMapChanges=1 playerPinChanges=0"))
end

-- Deduplicate overlapping roots and freshly-created wrappers by native identity; cycles terminate.
do
    local world, overlay = h.scene()
    h.loaded[id.Component[h.names[4]]] = nil
    h.loaded[id.Component[h.names[2]]] = world
    local item = h.attach(world, h.element(ui.ComponentType.LAYER, 31, 25, 30, 10, 10))
    world.dynamic[#world.dynamic + 1] = item
    item.dynamic[#item.dynamic + 1] = world -- A malformed cyclic wrapper cannot enqueue the root again.
    h.attach(overlay, h.element(ui.ComponentType.LABEL, 32, 30, 30, 10, 10)).content = "unused"
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    assert(h.match("poi-baseline roots=2 nodes=3 visits=3"), "dedup must use IDs, not wrapper objects")
    assert(
        #h.lookups == 4
            and h.lookups[1] == id.Component[h.names[1]]
            and h.lookups[2] == id.Component[h.names[2]]
            and h.lookups[3] == id.Component[h.names[3]]
            and h.lookups[4] == id.Component[h.names[4]],
        "root lookup order is explicit"
    )
    item.x = 60
    assert(h.sample(tracker))
    tracker:Finish("cycle")
    assert(h.count("poi-change ") == 1 and h.nodeLine(31))
end

-- A hit on the raw callback budget cannot publish partial nodes or infer removals.
do
    local world, overlay = h.scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local surviving = h.attach(world, h.element(ui.ComponentType.RECTANGLE, 40, 10, 10, 5, 5))
    local outside = h.attach(overlay, h.element(ui.ComponentType.LABEL, 41, 500, 20, 20, 10))
    outside.content = "before"
    local pin = h.attach(overlay, h.element(ui.ComponentType.SPRITE, 60, 20, 20, 10, 10))
    pin.spriteID = 42
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    outside.content, pin.alpha = "after", 0.5
    world.static = {}
    for _ = 1, 2048 do
        world.dynamic[#world.dynamic + 1] = surviving
    end
    assert(not h.sample(tracker) and tracker.limit == "visits" and tracker.samples == 1)
    tracker:Finish("budget")
    assert(
        h.count("poi-change ") == 0
            and h.match("samples=1 changed=0 maxVisited=2048 limit=visits")
            and h.match("outsideMapChanges=0 playerPinChanges=0")
    )
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- The record cap retains bounded evidence, including when a whole POI category changes at once.
do
    local world = h.scene()
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    for index = 1, 64 do
        h.attach(world, h.element(ui.ComponentType.RECTANGLE, 100 + index, index, 10, 3, 3))
    end
    assert(h.sample(tracker) and tracker.changed == 64 and #h.logs == 1)
    h.attach(world, h.element(ui.ComponentType.RECTANGLE, 165, 70, 10, 3, 3))
    assert(not h.sample(tracker) and tracker.limit == "changes" and tracker.samples == 3)
    tracker:Finish("budget")
    assert(
        h.count("poi-change ") == 64
            and h.match("samples=3 changed=64")
            and not h.nodeLine(165)
            and h.match("limit=changes"),
        "overflow must preserve existing observations and identify the bounded report"
    )
end

do
    local world = h.scene()
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    for index = 1, 65 do
        h.attach(world, h.element(ui.ComponentType.RECTANGLE, 100 + index, index, 10, 3, 3))
    end
    assert(not h.sample(tracker) and tracker.limit == "changes")
    tracker:Finish("many flashes")
    assert(
        h.count("poi-change ") == 64
            and h.nodeLine(101)
            and not h.nodeLine(165)
            and h.match("changed=64")
            and h.match("limit=changes"),
        "a large first toggle must report bounded evidence rather than discard every observed change"
    )
end

-- Unknown root constants are skipped rather than probing unrelated interfaces.
do
    h.scene()
    local missing = id.Component[h.names[3]]
    id.Component[h.names[3]] = nil
    local tracker = h.Tracker.new()
    assert(h.sample(tracker) and h.match("poi-baseline roots=3 nodes=3 visits=0"))
    assert(#h.lookups == 3)
    tracker:Finish("missing root")
    id.Component[h.names[3]] = missing
end

-- Payload rendering is bounded and line-safe, without discarding changes to source text.
do
    local world = h.scene()
    local label = h.attach(world, h.element(ui.ComponentType.LABEL, 50, 20, 20, 30, 10))
    label.content = string.rep("a", 100)
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    label.content = string.rep("b", 100) .. "\r\n"
    assert(h.sample(tracker))
    tracker:Finish("line\nbreak")
    assert(
        h.nodeLine(50):find("content=1", 1, true)
            and h.nodeLine(50):find("<truncated>", 1, true)
            and not h.nodeLine(50):find(string.rep("a", 81), 1, true)
    )
    assert(h.match("reason=line break"))
end

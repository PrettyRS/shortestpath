package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_poi_fixture").new()
-- A hidden zero-size parent must still expose its hidden descendants, then their flashes.
do
    local world, overlay, _, mainwin = h.scene()
    local shell = h.attach(overlay, h.element(ui.ComponentType.PANEL, 11, 0, 0, 0, 0))
    shell.visible = false
    local pin = h.attach(shell, h.element(ui.ComponentType.SPRITE, 12, 100, 110, 16, 16), true)
    pin.spriteID = 71
    local label = h.attach(shell, h.element(ui.ComponentType.LABEL, 13, 118, 110, 36, 16), true)
    label.content = "old\r\ntext"
    local unknown = h.attach(world, h.element(987, 14, 150, 150, 9, 9))
    local legend = h.attach(mainwin, h.element(ui.ComponentType.SPRITE, 15, 560, 80, 12, 12))
    legend.spriteID = 72
    local tracker = h.Tracker.new()
    assert(#h.lookups == 0 and #h.logs == 0, "constructor must not query native UI")
    assert(h.sample(tracker) and tracker.samples == 1)
    assert(h.match("poi-baseline roots=4 nodes=9 visits=5") and #h.logs == 1, "baseline is counts only")
    h.assertPrimitiveSnapshot(tracker)
    assert(h.sample(tracker) and #h.logs == 1 and tracker.samples == 2, "unchanged scan is silent")
    shell.visible = true
    pin.alpha, pin.spriteID, pin.rgba = 0.25, 73, 0xAABBCCDD
    label.content = string.rep("Q", 120) .. "\nSECOND LINE"
    unknown.x = 170
    assert(h.sample(tracker))
    shell.visible = false
    pin.alpha, pin.spriteID, pin.rgba = 1, 71, 0xFFFFFFFF
    label.content = "old\r\ntext"
    unknown.x = 150
    assert(h.sample(tracker))
    h.assertPrimitiveSnapshot(tracker)
    assert(tracker.changed == 3, "hidden descendants and generic leaf remain relevant")
    assert(tracker.outsideMapChanges == 2, "zero-size shell changes are outside the viewport")
    tracker:Finish("complete")
    assert(h.count("poi-change ") == 3 and h.count("poi-summary ") == 1)
    local sprite = h.nodeLine(12)
    assert(
        sprite:find("visibleGlobal=2", 1, true)
            and sprite:find("alpha=2", 1, true)
            and sprite:find("rgba=2", 1, true)
            and sprite:find("spriteID=2", 1, true)
            and sprite:find("parent=1465:11:-1:-1", 1, true)
            and sprite:find("scope=map", 1, true),
        "a flash returning to baseline must survive"
    )
    assert(h.nodeLine(13):find("content=2", 1, true))
    assert(not h.nodeLine(13):find("SECOND LINE", 1, true), "the diff reports first/last states only")
    assert(not h.nodeLine(15), "stationary outside-map legend must not appear")
    assert(
        h.match("changed=3")
            and h.match("outsideMapChanges=2 playerPinChanges=0")
            and tracker.previous == nil
            and tracker.changes == nil
    )
    local total = #h.logs
    tracker:Finish("again")
    assert(#h.logs == total and not h.sample(tracker), "finish must be idempotent and terminal")
end

-- A pan moves map icons without moving the stationary legend. Scope can itself change.
do
    local world, _, _, mainwin = h.scene()
    local icon = h.attach(world, h.element(ui.ComponentType.SPRITE, 20, 200, 200, 20, 20))
    local edge = h.attach(world, h.element(ui.ComponentType.RECTANGLE, 21, 390, 40, 12, 12))
    h.attach(mainwin, h.element(ui.ComponentType.LABEL, 22, 530, 80, 100, 20)).content = "Legend"
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    icon.x, icon.y = 150, 230
    edge.x = 410
    assert(h.sample(tracker))
    tracker:Finish("pan")
    assert(
        h.nodeLine(20):find("scope=map", 1, true)
            and h.nodeLine(20):find("xy=(200,200)", 1, true)
            and h.nodeLine(20):find("xy=(150,230)", 1, true)
    )
    assert(h.nodeLine(21):find("scope=1", 1, true) and h.nodeLine(21):find("scope=outside-map", 1, true))
    assert(not h.nodeLine(22) and h.match("outsideMapChanges=0 playerPinChanges=0"))
end

-- The map's full-width canvas includes its legend; prefer the actual map-content rectangle.
do
    local _, _, hover, mainwin = h.scene()
    hover.x, hover.y, hover.width, hover.height = 100, 0, 300, 400
    local legend = h.attach(mainwin, h.element(ui.ComponentType.LABEL, 23, 10, 80, 60, 16))
    legend.content = "Banks"
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    legend.alpha = 0.5
    assert(h.sample(tracker))
    tracker:Finish("legend")
    assert(
        not h.nodeLine(23) and h.match("changed=0") and h.match("outsideMapChanges=1 playerPinChanges=0"),
        "the mouseover viewport excludes legend changes inside the full canvas"
    )
end

-- Hidden legend activity and repeated player-pin family pulses cannot consume the map record budget.
do
    local world, overlay, hover, mainwin = h.scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    hover.x, hover.y, hover.width, hover.height = 100, 0, 300, 400
    local legend = {}
    for index = 1, 70 do
        local label = h.attach(mainwin, h.element(ui.ComponentType.LABEL, 200 + index, 520, index, 12, 12))
        label.visible = false
        label.content = "off"
        legend[#legend + 1] = label
    end
    local pin = h.attach(overlay, h.element(ui.ComponentType.LAYER, 60, 170, 140, 20, 20))
    local pulse = h.attach(pin, h.element(ui.ComponentType.SPRITE, 61, 170, 140, 12, 12))
    pulse.spriteID = 200
    local tooltip = h.attach(pin, h.element(ui.ComponentType.LABEL, 62, 174, 143, 45, 14))
    tooltip.content = "off"
    local icon = h.attach(world, h.element(ui.ComponentType.SPRITE, 70, 180, 160, 12, 12))
    icon.spriteID = pulse.spriteID -- Equal artwork does not make an unrelated map icon part of the pin family.
    local tracker = h.Tracker.new()
    assert(h.sample(tracker) and tracker.changed == 0)
    for _, label in ipairs(legend) do
        label.content = "on"
    end
    pin.alpha, pulse.spriteID, tooltip.content, tooltip.parent = 0.5, 201, "on", pulse
    icon.alpha = 0.5
    assert(h.sample(tracker) and tracker.changed == 1 and not tracker.limit)
    assert(tracker.outsideMapChanges == 70 and tracker.playerPinChanges == 3 and #h.logs == 1)
    legend[1].content = "off"
    pin.alpha, pulse.spriteID, tooltip.content, tooltip.parent = 1, 200, "off", pin
    assert(h.sample(tracker) and tracker.changed == 1 and #h.logs == 1)
    legend[1].content = "on"
    pin.alpha, pulse.spriteID, tooltip.content = 0.5, 201, "on"
    assert(h.sample(tracker) and tracker.changed == 1 and not tracker.limit)
    assert(tracker.outsideMapChanges == 72 and tracker.playerPinChanges == 9)
    local transient = h.attach(pin, h.element(ui.ComponentType.LABEL, 63, 173, 141, 42, 12))
    transient.content = "temporary"
    assert(h.sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 10)
    pin.static = { pulse, tooltip }
    assert(h.sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 11)
    tracker:Finish("flashes")
    assert(
        h.count("poi-change ") == 1
            and h.nodeLine(70)
            and not h.nodeLine(60)
            and not h.nodeLine(61)
            and not h.nodeLine(62)
            and not h.nodeLine(63)
            and not h.nodeLine(201)
    )
    assert(h.match("samples=6 changed=1") and h.match("outsideMapChanges=72 playerPinChanges=11"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Native parent metadata wins even when a leaf is reached through an overlapping root first.
do
    local world, overlay = h.scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local pin = h.attach(overlay, h.element(ui.ComponentType.LAYER, 60, 170, 140, 20, 20))
    local pivot = h.attach(overlay, h.element(ui.ComponentType.LAYER, 61, 170, 140, 20, 20))
    local leaf = h.attach(pivot, h.element(ui.ComponentType.SPRITE, 62, 170, 140, 12, 12))
    leaf.spriteID = 22360
    world.dynamic = { leaf }
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    pivot.parent = pin
    assert(h.sample(tracker) and tracker.changed == 0 and tracker.playerPinChanges == 1)
    world.dynamic, pivot.static = {}, {}
    assert(
        h.sample(tracker) and tracker.changed == 0 and tracker.playerPinChanges == 2,
        "unchanged descendants must retain updated pin ancestry before a later removal"
    )
    tracker:Finish("reparented tooltip")
    assert(h.count("poi-change ") == 0 and h.match("playerPinChanges=2"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Parent aliases must not create an unbounded native ancestor walk.
do
    local world = h.scene()
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 60
    local first = h.element(ui.ComponentType.LAYER, 61, 20, 20, 10, 10)
    local second = h.element(ui.ComponentType.LAYER, 62, 30, 20, 10, 10)
    first.visible, second.visible = false, false
    first.parent, second.parent = second, first
    world.static = { first, second }
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    first.alpha = 0.5
    assert(h.sample(tracker) and tracker.changed == 1 and tracker.playerPinChanges == 0)
    tracker:Finish("parent aliases")
    assert(h.nodeLine(61) and h.match("limit=none"))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Transient presence is retained across adjacent complete snapshots, even when readded.
do
    local world = h.scene()
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    local icon = h.attach(world, h.element(ui.ComponentType.SPRITE, 30, 20, 30, 12, 12))
    icon.spriteID = 301
    assert(h.sample(tracker))
    world.static = {}
    assert(h.sample(tracker))
    h.attach(world, icon)
    assert(h.sample(tracker))
    tracker:Finish("manual")
    assert(
        h.count("poi-change ") == 1
            and h.nodeLine(30):find("presence=3", 1, true)
            and h.nodeLine(30):find("transitions=3", 1, true)
            and h.nodeLine(30):find("before={absent}", 1, true)
            and h.nodeLine(30):find("after={parent=1465:1:-1:-1", 1, true)
    )
end

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_poi_fixture").new()
-- Direct ID queries include unchanged, hidden, and outside-map sprites without diff state.
do
    local world, _, _, mainwin = h.scene()
    local visible = h.attach(world, h.element(ui.ComponentType.SPRITE, 90, 30, 30, 12, 12))
    visible.spriteID = 22360
    world.dynamic[#world.dynamic + 1] = visible -- Overlapping references report one native ID.
    local hiddenParent = h.attach(world, h.element(ui.ComponentType.LAYER, 11, 0, 0, 0, 0))
    hiddenParent.visible = false
    local hidden = h.attach(hiddenParent, h.element(ui.ComponentType.SPRITE, 12, 40, 40, 8, 8))
    hidden.spriteID, hidden.alpha = 22360, 0.25
    h.attach(mainwin, h.element(ui.ComponentType.SPRITE, 13, 520, 20, 10, 10)).spriteID = 22360
    h.attach(world, h.element(ui.ComponentType.RECTANGLE, 14, 50, 50, 5, 5)).spriteID = 22360
    for index, spriteID in ipairs({ 22343, 22382, 22446 }) do
        h.attach(world, h.element(ui.ComponentType.SPRITE, 14 + index, 60, 60, 5, 5)).spriteID = spriteID
    end
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = (1465 << 16) | 12
    local tracker = h.Tracker.new()
    assert(h.sample(tracker))
    h.logs = {}
    local first = h.query()
    assert(
        first.roots == 4
            and first.visits > 0
            and first.mapMatches == 2
            and first.outsideMapMatches == 1
            and first.reportedMap == 2
            and first.reportedOutsideMap == 1
            and first.limit == "none"
            and first.outputLimit == "none"
    )
    for _, field in pairs(first) do
        assert(
            type(field) ~= "table" and type(field) ~= "userdata",
            "direct queries must return primitive summaries, not native handles"
        )
    end
    assert(
        h.count("poi-sprite-match ") == 3
            and h.logs[1]:find("id=1465:90:-1:-1 name=GENERAL_STORE", 1, true)
            and h.logs[1]:find("scope=map xy=(30,30)", 1, true)
            and h.logs[1]:find("playerPin=false", 1, true)
            and h.logs[2]:find("id=1465:12:-1:-1 name=GENERAL_STORE", 1, true)
            and h.logs[2]:find("visibleGlobal=false alpha=0.25", 1, true)
            and h.logs[2]:find("playerPin=true", 1, true)
            and h.logs[3]:find("id=1465:13:-1:-1 name=GENERAL_STORE", 1, true)
            and h.logs[3]:find("scope=outside-map", 1, true)
            and not h.match("poi-sprite-match id=1465:14:")
            and not h.match("poi-sprite-match id=1465:15:")
            and not h.match("poi-sprite-match id=1465:16:")
            and not h.match("poi-sprite-match id=1465:17:")
    )
    assert(
        h.match("poi-sprite-summary roots=4 visits=")
            and h.match(
                "matches=3 mapMatches=2 outsideMapMatches=1 reportedMap=2 reportedOutsideMap=1 limit=none outputLimit=none units=ui"
            )
    )
    local firstLine = h.logs[1]
    h.logs = {}
    local second = h.query()
    assert(
        second.mapMatches == 2
            and second.outsideMapMatches == 1
            and h.logs[1] == firstLine
            and h.count("poi-sprite-match ") == 3,
        "unchanged sprites must match on every direct query"
    )
    visible.x = 65
    h.logs = {}
    local moved = h.query()
    assert(
        moved.mapMatches == 2 and h.logs[1]:find("xy=(65,30)", 1, true) and tracker.samples == 1,
        "pan refreshes geometry without altering timed diff state"
    )
    h.logs = {}
    assert(h.sample(tracker))
    tracker:Finish("pan")
    assert(h.nodeLine(90) and h.nodeLine(90):find("x=1", 1, true))
    id.Component.WORLDMAP_V2_UI__YOU_ARE_HERE = nil
end

-- Generate every supplied native ID: two holes excluded, all other IDs count as matches.
do
    local world = h.scene()
    for spriteID = 22336, 22445 do
        if spriteID ~= 22343 and spriteID ~= 22382 then
            local offset = spriteID - 22336
            local sprite = h.attach(
                world,
                h.element(
                    ui.ComponentType.SPRITE,
                    100 + offset,
                    10 + (offset % 20) * 15,
                    10 + (offset // 20) * 15,
                    6,
                    6
                )
            )
            sprite.spriteID = spriteID
        end
    end
    local result = h.query()
    assert(
        result.mapMatches == 108
            and result.outsideMapMatches == 0
            and result.reportedMap == 64
            and result.reportedOutsideMap == 0
            and result.outputLimit == "map"
            and result.limit == "none"
    )
    assert(
        h.count("poi-sprite-match ") == 64
            and h.logs[1]:find("name=GOBLIN_RAID_SITE", 1, true)
            and h.match("name=GENERAL_STORE ")
            and h.match(
                "matches=108 mapMatches=108 outsideMapMatches=0 reportedMap=64 reportedOutsideMap=0 limit=none outputLimit=map units=ui"
            )
    )
end

-- Match caps are independent: hidden map and outside floods cannot displace visible map evidence.
do
    local world, _, _, mainwin = h.scene()
    local hiddenParent = h.attach(world, h.element(ui.ComponentType.LAYER, 50, 0, 0, 0, 0))
    hiddenParent.visible = false
    for index = 1, 75 do
        h.attach(hiddenParent, h.element(ui.ComponentType.SPRITE, 99 + index, 20, 20, 6, 6)).spriteID = 22445
    end
    h.attach(world, h.element(ui.ComponentType.SPRITE, 900, 20, 20, 6, 6)).spriteID = 22445
    for index = 1, 20 do
        h.attach(mainwin, h.element(ui.ComponentType.SPRITE, 999 + index, 530, 20, 6, 6)).spriteID = 22445
    end
    local result = h.query()
    assert(
        result.mapMatches == 76
            and result.outsideMapMatches == 20
            and result.reportedMap == 64
            and result.reportedOutsideMap == 8
            and result.outputLimit == "map,outside-map"
    )
    assert(
        h.count("poi-sprite-match ") == 72
            and h.logs[1]:find("id=1465:900:-1:-1 name=CLANS_VEXILLUM", 1, true)
            and h.logs[2]:find("id=1465:100:-1:-1", 1, true)
            and h.logs[64]:find("scope=map", 1, true)
            and h.logs[65]:find("scope=outside-map", 1, true)
            and h.logs[72]:find("scope=outside-map", 1, true)
            and h.match(
                "matches=96 mapMatches=76 outsideMapMatches=20 reportedMap=64 reportedOutsideMap=8 limit=none outputLimit=map,outside-map units=ui"
            )
    )
end

-- Zero is meaningful only on a complete scan; a budget hit never reports absence.
do
    h.scene()
    local result = h.query()
    assert(
        result.mapMatches == 0
            and result.outsideMapMatches == 0
            and result.reportedMap == 0
            and result.reportedOutsideMap == 0
            and result.limit == "none"
            and result.outputLimit == "none"
            and #h.logs == 1
            and h.match("matches=0 mapMatches=0 outsideMapMatches=0")
    )
end
do
    local world = h.scene()
    local sprite = h.attach(world, h.element(ui.ComponentType.SPRITE, 100, 20, 20, 8, 8))
    sprite.spriteID = 22360
    for _ = 1, 2048 do
        world.dynamic[#world.dynamic + 1] = sprite
    end
    local result = h.query()
    assert(
        result.roots == 4
            and result.visits == 2048
            and result.mapMatches == nil
            and result.outsideMapMatches == nil
            and result.reportedMap == 0
            and result.reportedOutsideMap == 0
            and result.limit == "visits"
            and result.outputLimit == "none"
    )
    assert(
        #h.logs == 1
            and h.count("poi-sprite-match ") == 0
            and h.match(
                "poi-sprite-summary roots=4 visits=2048 matches=unavailable mapMatches=unavailable outsideMapMatches=unavailable"
            )
            and h.match("reportedMap=0 reportedOutsideMap=0 limit=visits outputLimit=none units=ui")
    )
end

print("world-map POI tracker tests passed")

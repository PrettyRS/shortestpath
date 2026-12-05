package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    local treeScans, statuses = 0, {}
    local store = h.component(ui.ComponentType.SPRITE, 41, 0, 260, 250, 16, 16)
    store.spriteID, store.visible, store.alpha, store.rgba = 22360, true, 1, 0xFFFFFFFF
    local pub = h.component(ui.ComponentType.SPRITE, 42, 0, 300, 250, 16, 16)
    pub.spriteID, pub.visible, pub.visibleGlobal = 22395, false, false
    pub.alpha, pub.rgba = 1, 0xFFFFFFFF
    local other = h.component(ui.ComponentType.SPRITE, 43, 0, 320, 250, 16, 16)
    other.spriteID = 22446
    local legendIcon = h.component(ui.ComponentType.SPRITE, 44, 0, 30, 250, 16, 16)
    legendIcon.spriteID = 22360
    local legend = h.component(ui.ComponentType.LAYER, 5, -1, 0, 0, 100, 600)
    legend.IterateStaticComponents = function() end
    legend.IterateDynamicComponents = function(_, callback)
        treeScans = treeScans + 1
        callback(legendIcon)
    end
    h.root.IterateStaticComponents = function() end
    h.root.IterateDynamicComponents = function(_, callback)
        treeScans = treeScans + 1
        for _, child in ipairs({ store, pub, other }) do
            if callback(child) then break end
        end
    end
    ui.Interfaces.GetComponent = function(_, combinedID)
        h.lookups = h.lookups + 1
        if combinedID == h.rootID then return h.root end
        if combinedID == h.windowID then return legend end
    end
    h.root.visibleGlobal = false
    h.logs = {}
    local query = h.Inspector.new(
        function() error("sprite queries must not capture snapshots") end,
        function() error("sprite queries must not stop ordinary inspection") end,
        function() error("sprite queries must not collect selector traces") end,
        function() error("sprite queries must bypass snapshot filters") end
    )
    local function status(message) statuses[#statuses + 1] = message end
    query:FindPOISprites(status)
    h.logicListener({ logicTick = 100 })
    h.keyListener(h.captureKey)
    assert(
        query.mode and treeScans == 0 and #h.logs == 0,
        "sprite queries must wait for an open map and explicit shortcut without traversing while closed"
    )
    h.root.visibleGlobal = true
    h.logicListener({ logicTick = 900 })
    h.keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(
        treeScans == 0 and #h.logs == 0,
        "opening the settled map and key repeats must not automatically query sprites"
    )
    h.keyListener(h.captureKey)
    assert(
        h.contains("poi-sprite-match")
            and h.contains("name=GENERAL_STORE")
            and h.contains("name=PUB")
            and h.contains("xy=(260,250)")
            and h.contains("scope=outside-map")
            and h.contains("visibleGlobal=false")
            and not h.contains("sprite=22446")
            and not h.contains("BEGIN capture=")
            and statuses[#statuses]:find("2 map-area, 1 outside-map", 1, true),
        "direct queries must report unchanged supplied sprites, including hidden and legend matches"
    )
    local firstScans = treeScans
    h.logs = {}
    h.logicListener({ logicTick = 950 })
    h.listener(h.event)
    assert(
        treeScans == firstScans and #h.logs == 0,
        "armed sprite mode must not periodically query or emit normal menu captures"
    )
    h.keyListener(h.captureKey)
    assert(
        h.contains("name=GENERAL_STORE") and h.contains("xy=(260,250)") and treeScans > firstScans,
        "a repeated query must report unchanged matches again rather than only differences"
    )
    h.logs = {}
    store.xyGlobal.x = 330
    h.keyListener(h.captureKey)
    assert(
        h.contains("xy=(330,250)") and not h.contains("xy=(260,250)"),
        "panning and re-querying must obtain current native positions"
    )

    query:TrackPOIs(status)
    assert(query.mode and query.mode.kind == "tracking", "starting timed tracking must leave direct sprite-query mode")
    query:FindPOISprites(status)
    assert(
        query.mode and query.mode.kind == "sprite-query",
        "starting sprite queries must finish and release timed tracking"
    )
    query:Arm()
    assert(
        query.mode and query.mode.kind == "snapshot",
        "starting ordinary inspection must leave direct sprite-query mode"
    )

    query:FindPOISprites(status)
    h.logicListener({ logicTick = 1000 })
    h.root.visibleGlobal = false
    h.logicListener({ logicTick = 1001 })
    assert(not query.mode and statuses[#statuses]:find("map-closed", 1, true))
    local closedLookups, closedScans = h.lookups, treeScans
    h.logicListener({ logicTick = 1010 })
    assert(
        h.lookups == closedLookups and treeScans == closedScans,
        "closing the map must completely stop sprite-query availability polling"
    )
    h.root.visibleGlobal = true
    query:FindPOISprites(status)
    h.logicListener()
    local retainedKey, retainedLogic, retainedMenu = h.keyListener, h.logicListener, h.listener
    query:Destroy()
    h.logs = {}
    local shutdownLookups, statusCount = h.lookups, #statuses
    retainedKey(h.captureKey)
    retainedLogic()
    retainedMenu(h.event)
    assert(
        #h.logs == 0 and h.lookups == shutdownLookups and #statuses == statusCount and not query.mode,
        "shutdown and stale callbacks must discard the query without scans, logs, or status updates"
    )
end

print("world map poi_queries tests passed")

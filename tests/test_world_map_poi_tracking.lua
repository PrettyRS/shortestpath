package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    local scans, timedCaptures, timedStops = 0, 0, 0
    local statuses = {}
    local flash = h.component(ui.ComponentType.SPRITE, 31, 0, 220, 240, 16, 16)
    flash.spriteID, flash.visible, flash.alpha, flash.rgba = 1234, true, 1, 0xFFFFFFFF
    h.root.IterateStaticComponents = function() end
    h.root.IterateDynamicComponents = function(_, callback)
        scans = scans + 1
        callback(flash)
    end
    ui.Interfaces.GetComponent = function(_, combinedID)
        h.lookups = h.lookups + 1
        if combinedID == h.rootID then return h.root end
    end
    h.root.visibleGlobal = false
    h.logs = {}
    local timed = h.Inspector.new(
        function() timedCaptures = timedCaptures + 1 end,
        function() timedStops = timedStops + 1 end,
        function() error("timed tracking must not collect selector traces") end,
        function() error("timed tracking must not collect snapshot sections") end
    )
    local function status(message) statuses[#statuses + 1] = message end
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 100 })
    h.logicListener({ logicTick = 150 })
    h.keyListener(h.captureKey)
    assert(
        scans == 0 and not h.contains("poi-baseline"),
        "arming timed tracking and pressing the shortcut on a closed map must not take its baseline"
    )
    h.root.visibleGlobal = true
    h.logicListener({ logicTick = 200 })
    h.logicListener({ logicTick = 960 })
    h.keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(
        scans == 0 and not h.contains("poi-baseline") and timed.mode.tracker.samples == 0,
        "opening and settling the map for longer than the probe duration must still wait for an explicit baseline"
    )
    h.keyListener(h.captureKey)
    assert(scans == 1 and h.contains("poi-baseline") and statuses[#statuses]:find("baseline", 1, true))
    local baselineLogs, baselineLookups = #h.logs, h.lookups
    h.listener(h.event)
    assert(
        #h.logs == baselineLogs and h.lookups == baselineLookups,
        "POI selection menus must not trigger full snapshots during timed tracking"
    )
    h.logicListener({ logicTick = 969 })
    h.logicListener({ logicTick = 969 })
    assert(scans == 1, "intermediate and repeated ticks must not scan the tree")
    flash.visibleGlobal = false
    h.logicListener({ logicTick = 970 })
    flash.visibleGlobal = true
    h.logicListener({ logicTick = 980 })
    assert(#h.logs == baselineLogs, "flashing observations must be aggregated, not printed every sample")
    h.keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(timed.mode, "key repeats must not end a tracking session")
    h.keyListener(h.captureKey)
    assert(
        not timed.mode
            and h.contains("poi-change")
            and h.contains("poi-summary")
            and h.contains("reason=shortcut")
            and not h.contains("BEGIN capture=")
            and timedCaptures == 0
            and timedStops == 0,
        "the shortcut must finish the timed diff without invoking one-shot capture callbacks"
    )
    local finishedLookups, finishedScans, finishedLogs = h.lookups, scans, #h.logs
    h.logicListener({ logicTick = 990 })
    h.listener(h.event)
    h.keyListener(h.captureKey)
    assert(
        h.lookups == finishedLookups and scans == finishedScans and #h.logs == finishedLogs,
        "finished probes must not poll, capture, or restart silently"
    )

    h.logs = {}
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 1000 })
    h.keyListener(h.captureKey)
    h.logicListener({ logicTick = 1749 })
    assert(timed.mode, "the duration must be measured from the baseline, not the arming time")
    h.logicListener({ logicTick = 1750 })
    assert(
        not timed.mode and h.contains("reason=duration"),
        "a tick reaching the deadline must finish even before the next scheduled sample"
    )

    h.logs = {}
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 2000 })
    h.keyListener(h.captureKey)
    h.root.visibleGlobal = false
    h.logicListener({ logicTick = 2001 })
    assert(
        not timed.mode and h.contains("reason=map-closed") and not h.contains("poi-change"),
        "closing the map must stop without treating its entire tree as removed"
    )
    local closeLogs = #h.logs
    h.root.visibleGlobal = true
    h.logicListener({ logicTick = 2010 })
    assert(#h.logs == closeLogs, "reopening the map must not restart a completed probe")

    h.logs = {}
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 2100 })
    h.root.visibleGlobal = false
    h.logicListener({ logicTick = 2101 })
    assert(
        not timed.mode
            and h.contains("reason=map-closed")
            and h.contains("samples=0")
            and not h.contains("poi-baseline"),
        "closing the settled map while awaiting the baseline must cancel the pending probe"
    )
    h.root.visibleGlobal = true

    h.logs = {}
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 3000 })
    h.keyListener(h.captureKey)
    flash.xyGlobal.x = 280
    h.logicListener({ logicTick = 3010 })
    timed:TrackPOIs(status)
    assert(h.contains("reason=restarted"), "restarting must finish the old session before discarding its changes")
    h.logs = {}
    h.logicListener({ logicTick = 3020 })
    assert(
        timed.mode.tracker.samples == 0 and not h.contains("poi-baseline"),
        "restarting a probe must wait for another explicit baseline"
    )
    h.keyListener(h.captureKey)
    h.keyListener(h.captureKey)
    assert(
        h.contains("changed=0") and not h.contains("poi-change"),
        "a restarted probe must use a new baseline, not changes from the previous session"
    )

    h.logs = {}
    h.root.IterateDynamicComponents = function(_, callback)
        for _ = 1, 3000 do
            if callback(flash) then break end
        end
    end
    timed:TrackPOIs(status)
    h.logicListener({ logicTick = 4000 })
    assert(
        timed.mode and not h.contains("poi-baseline"),
        "even a crowded native tree must not be scanned before the baseline shortcut"
    )
    h.keyListener(h.captureKey)
    assert(
        not timed.mode and h.contains("limit=visits"),
        "a scan budget failure must stop the timed session and report incomplete coverage"
    )

    h.root.IterateDynamicComponents = function(_, callback)
        scans = scans + 1
        callback(flash)
    end
    timed:TrackPOIs(status)
    h.keyListener(h.captureKey)
    local beforeClockScans = scans
    assert(timed.mode.tracker.samples == 1, "the baseline shortcut must also work before the first logic callback")
    h.logicListener({ logicTick = 100000 })
    assert(
        timed.mode and scans == beforeClockScans,
        "the first client tick after an immediate baseline must anchor the clock, not expire the session"
    )
    h.logicListener({ logicTick = 100010 })
    assert(scans == beforeClockScans + 1, "sampling must begin at the normal interval after clock anchoring")
    h.keyListener(h.captureKey)
    timed:TrackPOIs(status)
    timed:Arm()
    assert(
        timed.mode and timed.mode.kind == "snapshot" and h.contains("reason=snapshot-mode"),
        "arming ordinary inspection must stop the timed mode"
    )
    timed:TrackPOIs(status)
    h.logicListener()
    h.keyListener(h.captureKey)
    local retainedKey, retainedLogic, retainedMenu = h.keyListener, h.logicListener, h.listener
    local statusCount = #statuses
    timed:Destroy()
    h.logs = {}
    local shutdownLookups = h.lookups
    retainedKey(h.captureKey)
    retainedLogic({ logicTick = 5000 })
    retainedMenu(h.event)
    assert(
        #h.logs == 0 and h.lookups == shutdownLookups and #statuses == statusCount and not timed.mode,
        "shutdown and retained callbacks must neither poll nor log nor notify a destroyed UI"
    )
end

print("world map poi_tracking tests passed")

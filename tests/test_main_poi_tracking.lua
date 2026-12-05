package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/main_fixture").new()
-- Track a real inspector/engine session against a changing native component tree.
do
    local icon = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 1,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 220, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = true,
        spriteID = 400,
    }
    local hiddenIcon = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 3,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 260, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = false,
        spriteID = 500,
    }
    local hiddenBranch = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 2,
        type = ui.ComponentType.LAYER,
        xyGlobal = { x = 200, y = 150 },
        width = 100,
        height = 100,
        visibleGlobal = false,
        IterateStaticComponents = function() end,
        IterateDynamicComponents = function(_, visit)
            env.mapTreeReads = env.mapTreeReads + 1
            visit(hiddenIcon, false)
        end,
    }
    env.mapViewport.IterateDynamicComponents = function(_, visit)
        env.mapTreeReads = env.mapTreeReads + 1
        visit(icon, false)
        visit(hiddenBranch, false)
    end
    local function normalCaptureCount()
        local count = 0
        for _, line in ipairs(env.menuInspectionLogs) do
            if line:find("BEGIN capture=", 1, true) then count = count + 1 end
        end
        return count
    end
    local snapshots = normalCaptureCount()
    local beforeTrackingQueries = env.collisionQueries
    local beforeSelectorRequests = #env.selectorDiagnosticRequests
    local beforeTrackingReads, beforeBaselineLogs = env.mapTreeReads, #env.poiTrackingLogs
    env.callbacks.onTrackFlashingPOIs()
    assert(
        env.menuInspectionStatus:lower():find("armed", 1, true)
            and env.menuInspectionStatus:lower():find("baseline", 1, true)
            and env.menuInspectionStatus:find("Ctrl+Shift+F8", 1, true),
        "arming while the map is closed must explain the manual baseline shortcut"
    )
    assert(
        env.mapTreeReads == beforeTrackingReads and env.collisionQueries == beforeTrackingQueries,
        "arming the tracker must not inspect map components or plan a route"
    )
    env.mapViewport.visibleGlobal = true
    for tick = 2000, 2010 do
        env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(
        env.mapTreeReads == beforeTrackingReads and #env.poiTrackingLogs == beforeBaselineLogs,
        "opening and settling the map must not traverse its tree or capture a baseline"
    )
    assert(
        normalCaptureCount() == snapshots and env.collisionQueries == beforeTrackingQueries,
        "waiting for the first shortcut must not capture snapshots or alter routing"
    )
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(
        env.mapTreeReads > beforeTrackingReads
            and #env.poiTrackingLogs > beforeBaselineLogs
            and env.poiTrackingLogs[#env.poiTrackingLogs]:find("poi-baseline", 1, true)
            and env.menuInspectionStatus:lower():find("baseline captured", 1, true),
        "the first shortcut must capture the settled map as the baseline"
    )
    local baselineLogs = #env.poiTrackingLogs
    icon.xyGlobal.x, icon.spriteID = 245, 401
    hiddenBranch.visibleGlobal, hiddenIcon.visibleGlobal = true, true
    for tick = 2011, 2020 do
        env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(
        #env.poiTrackingLogs == baselineLogs and normalCaptureCount() == snapshots,
        "sampling must not dump component snapshots or periodic changes"
    )
    env.eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(normalCaptureCount() == snapshots, "one-shot menu captures must stay suppressed during tracking")
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    local result = table.concat(env.poiTrackingLogs, "\n"):lower()
    assert(
        #env.poiTrackingLogs > baselineLogs and result:find("sprite", 1, true),
        "the second shortcut must finish and emit actual component changes"
    )
    assert(
        normalCaptureCount() == snapshots and #env.selectorDiagnosticRequests == beforeSelectorRequests,
        "tracking must bypass the one-shot captures and snapshot-filter diagnostics"
    )
    assert(
        env.menuInspectionStatus:lower():find("finish", 1, true),
        "finishing a probe must update the visible diagnostic status"
    )
    local readsAfterFinish, queriesAfterFinish = env.mapTreeReads, env.mapViewportQueries
    for tick = 2021, 2025 do
        env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(
        env.mapTreeReads == readsAfterFinish and env.mapViewportQueries == queriesAfterFinish,
        "finished probes must release the engine and stop polling the native map tree"
    )

    env.callbacks.onTrackFlashingPOIs()
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3000 })
    readsAfterFinish = env.mapTreeReads
    env.mapViewport.visibleGlobal = false
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3001 })
    assert(
        env.menuInspectionStatus:lower():find("map-closed", 1, true),
        "closing the map after it was seen must stop even an unstarted probe"
    )
    assert(env.mapTreeReads == readsAfterFinish, "closing before the baseline must not traverse the map")
    queriesAfterFinish = env.mapViewportQueries
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 3002 })
    assert(
        env.mapTreeReads == readsAfterFinish and env.mapViewportQueries == queriesAfterFinish,
        "closing the map must not leave the tracker polling"
    )

    env.mapViewport.visibleGlobal = true
    env.callbacks.onTrackFlashingPOIs()
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4000 })
    local readsBeforeRestart = env.mapTreeReads
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(env.mapTreeReads > readsBeforeRestart, "the first shortcut must capture a baseline before restart")
    readsBeforeRestart = env.mapTreeReads
    env.callbacks.onTrackFlashingPOIs()
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4001 })
    assert(
        env.mapTreeReads == readsBeforeRestart and env.menuInspectionStatus:lower():find("armed", 1, true),
        "restarting a probe must wait for another explicit baseline"
    )
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(env.mapTreeReads > readsBeforeRestart, "the first shortcut after restart must take a fresh baseline")
    env.mapViewport.visibleGlobal = false
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4002 })
    readsAfterFinish, queriesAfterFinish = env.mapTreeReads, env.mapViewportQueries
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 4003 })
    assert(
        env.mapTreeReads == readsAfterFinish and env.mapViewportQueries == queriesAfterFinish,
        "closing after a baseline must stop sampling without further polling"
    )
    assert(
        env.collisionQueries == beforeTrackingQueries and normalCaptureCount() == snapshots,
        "tracking, closing, and restarting must not change routing or start normal captures"
    )
end
print("main poi_tracking tests passed")

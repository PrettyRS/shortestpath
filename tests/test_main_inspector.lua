package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/main_fixture").new()
env:DefaultToggles(false)
env:SelectDestination(env.coordinate(109, 100, 0))
local beforeInspection = env.collisionQueries
env.callbacks.onInspectWorldMapMenu()
assert(env.menuInspectionStatus:find("Ctrl+Shift+F8", 1, true))
env.mapViewport.visibleGlobal = true
env.eventCallbacks.shortestpath_inspect_world_map_lifecycle()
assert(#env.menuInspectionLogs == 0, "opening the map must not capture transient widget positions")
env.eventCallbacks.shortestpath_inspect_world_map_key({
    gameKey = GameKey.F8,
    modifiers = 3,
    isRepeat = false,
})
assert(
    #env.menuInspectionLogs > 0 and env.menuInspectionStatus:find("Captured map state #1", 1, true),
    "the inspection shortcut should report the current settled map"
)
do
    local function capture()
        env.menuInspectionLogs = {}
        env.eventCallbacks.shortestpath_inspect_world_map_key({
            gameKey = GameKey.F8,
            modifiers = 3,
            isRepeat = false,
        })
        return table.concat(env.menuInspectionLogs, "\n")
    end
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticLandmarks", true)
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticMenu", false)
    local output = capture()
    assert(
        output:find("landmark-summary", 1, true)
            and not output:find("selector ", 1, true)
            and not output:find("target ", 1, true)
            and not output:find("var ", 1, true)
            and not output:find("entry[", 1, true)
            and #env.selectorDiagnosticRequests == 0,
        "landmark-only settings must produce a shareable dump without collecting unrelated selector sections"
    )
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", true)
    output = capture()
    local request = env.selectorDiagnosticRequests[#env.selectorDiagnosticRequests]
    assert(
        output:find("selector fixture selector", 1, true)
            and not output:find("trace fixture", 1, true)
            and request[1] == true
            and request[2] == false,
        "changing projection output while armed must enable only the requested selector section"
    )
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", false)
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticTrace", true)
    output = capture()
    request = env.selectorDiagnosticRequests[#env.selectorDiagnosticRequests]
    assert(
        output:find("selector trace fixture", 1, true)
            and not output:find("fixture selector", 1, true)
            and request[1] == false
            and request[2] == true,
        "trace-only capture must not re-enable projection status"
    )
    for _, filter in ipairs(require("src/world_map_diagnostic_filters")) do
        env.callbacks.onMapDiagnosticFilterChanged(filter.key, true)
        assert(
            env.callbacks.getMapDiagnosticFilter(filter.key) == true and env.persistentValues[filter.key] == true,
            "each diagnostic checkbox must persist its enabled state"
        )
        env.callbacks.onMapDiagnosticFilterChanged(filter.key, false)
        assert(
            env.callbacks.getMapDiagnosticFilter(filter.key) == false and env.persistentValues[filter.key] == false,
            "each diagnostic checkbox must persist its disabled state"
        )
    end
    local requestsBeforeDisabledCapture = #env.selectorDiagnosticRequests
    capture()
    assert(
        #env.menuInspectionLogs == 2 and #env.selectorDiagnosticRequests == requestsBeforeDisabledCapture,
        "disabling all sections must leave only capture markers and skip selector collection"
    )
    env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", true)
end
env.mapViewport.visibleGlobal = false
env.eventCallbacks.shortestpath_inspect_world_map_lifecycle()
assert(env.menuInspectionStatus:find("inspection stopped", 1, true))
assert(env.collisionQueries == beforeInspection, "diagnostics must not change or recalculate the active destination")
local clearMenu = env:WorldMapButtonMenu()
assert(
    clearMenu.entries[3].fullText == "World Map" and clearMenu.entries[2].fullText == "Clear Shortest Path route",
    "the world-map button must retain its native default beside the route-clear action"
)
clearMenu.entries[2].callback(table.unpack(clearMenu.entries[2].args))
assert(
    env.mapDestination == nil and env.mapRoute == nil and env.destinationArrow == nil,
    "clearing from the world-map button must remove both map visuals and the native arrow"
)
-- Target measurement freezes the selected tile before routing, then captures
-- actual standing coordinates without requiring an open map or another menu.
do
    local savedPlayer, savedRouteEnd = env.player, env.routeEnd
    local savedRegion, savedOffsetX, savedOffsetZ = env.regionMode, env.regionOffsetX, env.regionOffsetZ
    env.player, env.routeEnd = env.coordinate(100, 100, 0), nil
    env.callbacks.onMeasureMapTargeting()
    env:SelectDestination(env.coordinate(110, 100, 0))
    env:ClearNativeRoute()
    env.player, env.routeEnd = env.coordinate(120, 112, 0), env.coordinate(200, 200, 0)
    env.mapViewport.visibleGlobal = false
    local queries, viewportQueries = env.collisionQueries, env.mapViewportQueries
    env.menuInspectionLogs = {}
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle()
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    local output = table.concat(env.menuInspectionLogs, "\n")
    assert(
        output:find("selected source=(110,100,0)", 1, true)
            and output:find("intended source=(120,112,0)", 1, true)
            and output:find("delta source=(+10,+12,+0) display=(+10,+12)", 1, true)
            and not output:find("intended source=(200,200,0)", 1, true)
            and env.menuInspectionStatus:find("Target comparison captured", 1, true),
        "the intended tile must use the standing player, not routeEnd or a cleared destination"
    )
    assert(
        env.collisionQueries == queries
            and env.mapViewportQueries == viewportQueries
            and env.mapDestination == nil
            and env.destinationArrow == nil,
        "comparison must not reopen the map, restart routing or restore cleared visuals"
    )

    env.callbacks.onMeasureMapTargeting()
    env:SelectDestination(env.coordinate(3504, 1502, 0))
    env:ClearNativeRoute()
    env.regionMode, env.regionOffsetX, env.regionOffsetZ = true, 512, 512
    env.player, env.routeEnd = env.coordinate(4026, 2026, 0), env.coordinate(4100, 2100, 0)
    local available = World.IsAvailable
    World.IsAvailable = function() return false end
    env.menuInspectionLogs = {}
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(#env.menuInspectionLogs == 0 and env.menuInspectionStatus:find("unavailable", 1, true))
    World.IsAvailable = available
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    output = table.concat(env.menuInspectionLogs, "\n")
    assert(
        output:find("intended source=(3514,1514,0) display=(4218,3306,0)", 1, true)
            and output:find("player physical=(4026,2026,0)", 1, true)
            and output:find("delta source=(+10,+12,+0) display=(+10,+12)", 1, true),
        "region-mapped player tiles must compare against the original source-space selection"
    )
    env.player, env.routeEnd = savedPlayer, savedRouteEnd
    env.regionMode, env.regionOffsetX, env.regionOffsetZ = savedRegion, savedOffsetX, savedOffsetZ
end
print("main inspector tests passed")

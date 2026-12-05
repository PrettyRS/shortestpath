package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/main_fixture").new()
-- Definition lookup is immediate and independent of map geometry, snapshots and route selection.
do
    local definitions = {
        [401] = {
            id = 401,
            configName = "GENERAL_STORE_ELEMENT",
            category = 8,
            spriteID = 22360,
            spriteMouseOverID = -1,
            text = "General store",
            subjectText = "Shop",
            isMultiMapElement = false,
        },
        [402] = {
            id = 402,
            configName = "OTHER_ELEMENT",
            category = 8,
            spriteID = 22555,
            spriteMouseOverID = -1,
            text = "Other",
            subjectText = "Other",
        },
        [88] = { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1, spriteMouseOverID = -1 },
        [3402] = {
            id = 3402,
            configName = "THIGUI_CRAFTINGSHOPICON_RS3",
            spriteID = 22384,
            spriteMouseOverID = -1,
        },
        [90] = { id = 90, configName = "ANCIENT_RUNE_ICON", spriteID = 22384, spriteMouseOverID = -1 },
        [3900] = {
            id = 3900,
            configName = "ANCIENT_RUNE_ICON_RS3",
            spriteID = 20903,
            spriteMouseOverID = -1,
        },
    }
    local iterations, definitionLookups = 0, 0
    config.MapElement = setmetatable({
        FromID = function(elementID)
            definitionLookups = definitionLookups + 1
            return definitions[elementID]
        end,
    }, {
        __pairs = function()
            iterations = iterations + 1
            return next, definitions, nil
        end,
    })
    local mapReads, viewportReads = env.mapTreeReads, env.mapViewportQueries
    local routeQueries, selectorRequests = env.collisionQueries, #env.selectorDiagnosticRequests
    local logCount = #env.menuInspectionLogs
    env.callbacks.onFindPOIDefinitions()
    assert(
        iterations == 1
            and env.mapTreeReads == mapReads
            and env.mapViewportQueries == viewportReads
            and env.collisionQueries == routeQueries
            and #env.selectorDiagnosticRequests == selectorRequests,
        "definition lookup must query configs once without opening or traversing map UI, snapshots or routes"
    )
    local output = table.concat(env.menuInspectionLogs, "\n")
    assert(
        #env.menuInspectionLogs > logCount
            and output:find("poi-definition-match", 1, true)
            and output:find("GENERAL_STORE", 1, true)
            and output:find("22360", 1, true)
            and output:find("poi-definition-summary", 1, true)
            and not output:find("22555", 1, true),
        "known supplied sprite IDs must resolve their map-element definitions"
    )
    local baseIndex, rs3Index
    for index = logCount + 1, #env.menuInspectionLogs do
        local line = env.menuInspectionLogs[index]
        if line:find("poi-definition-match element=88 ", 1, true) then
            baseIndex = index
            assert(
                line:find("sprite=-1 ", 1, true)
                    and line:find("pair=88:3402", 1, true)
                    and line:find("variant=base", 1, true)
            )
        elseif line:find("poi-definition-match element=3402 ", 1, true) then
            rs3Index = index
            assert(
                line:find("sprite=22384 ", 1, true)
                    and line:find("pair=88:3402", 1, true)
                    and line:find("variant=rs3", 1, true)
            )
        end
    end
    assert(
        baseIndex
            and rs3Index == baseIndex + 1
            and output:find("matches=5 reported=5", 1, true)
            and output:find("pairsFound=2 pairsReported=2 counterparts=1", 1, true),
        "the main action must emit the old base beside its high-ID RS3 variant and count companion definitions"
    )
    assert(
        env.menuInspectionStatus:find("complete: 5 matching", 1, true)
            and env.menuInspectionStatus:find(
                "2 complete base/_RS3 pairs, 2 reported; 1 companion definitions",
                1,
                true
            )
            and env.menuInspectionStatus:find("coordinates are not exposed", 1, true),
        "main must forward complete definition and pair counts and the coordinate limitation to settings status"
    )
    local lookupsAfterQuery = definitionLookups
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1520 })
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    env.eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(
        iterations == 1
            and definitionLookups == lookupsAfterQuery
            and env.mapTreeReads == mapReads
            and env.mapViewportQueries == viewportReads,
        "ordinary logic, menu and hotkey callbacks must not repeat definition or map UI queries"
    )
    definitions[401].spriteID = 22555
    definitions[402].spriteMouseOverID = 22360
    definitions[3402].spriteID = 22385
    env.menuInspectionLogs = {}
    env.callbacks.onFindPOIDefinitions()
    output = table.concat(env.menuInspectionLogs, "\n")
    local refreshedRS3
    for _, line in ipairs(env.menuInspectionLogs) do
        if line:find("poi-definition-match element=3402 ", 1, true) then refreshedRS3 = line end
    end
    assert(
        iterations == 2
            and output:find("OTHER_ELEMENT", 1, true)
            and output:find("GENERAL_STORE_ELEMENT", 1, true)
            and output:find("selection=name:store", 1, true)
            and refreshedRS3
            and refreshedRS3:find("sprite=22385 ", 1, true)
            and refreshedRS3:find("pair=88:3402", 1, true)
            and env.menuInspectionStatus:find("complete: 6 matching", 1, true),
        "a repeated explicit action must preserve named definitions and refresh paired artwork"
    )
    config.MapElement = nil
end

-- A direct native-sprite query must report unchanged supplied IDs by viewport scope.
do
    local mapSprite = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 10,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 220, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = true,
        spriteID = 22360,
    }
    local legendSprite = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 11,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 3500, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = true,
        spriteID = 22360,
    }
    local otherSprite = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = 7,
        dynamicID = 12,
        type = ui.ComponentType.SPRITE,
        xyGlobal = { x = 310, y = 170 },
        width = 16,
        height = 16,
        visibleGlobal = true,
        spriteID = 22555,
    }
    env.mapViewport.IterateDynamicComponents = function(_, visit)
        env.mapTreeReads = env.mapTreeReads + 1
        visit(mapSprite, false)
        visit(legendSprite, false)
        visit(otherSprite, false)
    end
    local function matchingOutput()
        local lines = {}
        for _, line in ipairs(env.menuInspectionLogs) do
            if line:find("poi-sprite-", 1, true) then lines[#lines + 1] = line end
        end
        return table.concat(lines, "\n")
    end
    local routeQueries, selectorRequests = env.collisionQueries, #env.selectorDiagnosticRequests
    local mapReads, oldLogCount = env.mapTreeReads, #env.menuInspectionLogs
    env.callbacks.onFindPOISprites()
    assert(
        env.menuInspectionStatus:lower():find("armed", 1, true)
            and env.menuInspectionStatus:find("Ctrl+Shift+F8", 1, true),
        "direct-query action must arm the shortcut without scanning"
    )
    assert(
        env.mapTreeReads == mapReads and #env.menuInspectionLogs == oldLogCount,
        "arming while closed must not capture snapshots or traverse map components"
    )
    env.mapViewport.visibleGlobal = true
    for tick = 1500, 1505 do
        env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    assert(
        env.mapTreeReads == mapReads and #env.menuInspectionLogs == oldLogCount,
        "opening and settling the map must not trigger an automatic sprite query"
    )
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    local first = matchingOutput()
    assert(
        env.mapTreeReads > mapReads
            and first:find("GENERAL_STORE", 1, true)
            and first:find("22360", 1, true)
            and first:find("xy=(220,170)", 1, true)
            and first:find("xy=(3500,170)", 1, true)
            and first:find("scope=map", 1, true)
            and first:find("scope=outside-map", 1, true),
        "one shortcut must report native ID, name and geometry separately in and outside the map"
    )
    assert(
        first:find("poi-sprite-summary", 1, true)
            and first:find("mapMatches=1", 1, true)
            and first:find("outsideMapMatches=1", 1, true)
            and not first:find("22555", 1, true)
            and not first:find("poi-change", 1, true),
        "unchanged supplied sprites must match directly, without unrelated IDs or timed diffs"
    )
    assert(
        env.collisionQueries == routeQueries and #env.selectorDiagnosticRequests == selectorRequests,
        "sprite queries must not route or collect filtered snapshot sections"
    )
    oldLogCount, mapReads = #env.menuInspectionLogs, env.mapTreeReads
    for tick = 1506, 1510 do
        env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = tick })
    end
    env.eventCallbacks.shortestpath_inspect_world_map_menu({ miniMenu = { entries = {}, entryCount = 0 } })
    assert(
        env.mapTreeReads == mapReads and #env.menuInspectionLogs == oldLogCount,
        "armed direct mode must not poll the tree or dump context menus between shortcuts"
    )
    mapSprite.xyGlobal.x = 245
    env.menuInspectionLogs = {}
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    local second = matchingOutput()
    assert(
        second:find("xy=(245,170)", 1, true)
            and not second:find("xy=(220,170)", 1, true)
            and second:find("mapMatches=1", 1, true)
            and second:find("outsideMapMatches=1", 1, true),
        "a repeated shortcut after panning must query current positions afresh"
    )
    assert(
        env.collisionQueries == routeQueries and #env.selectorDiagnosticRequests == selectorRequests,
        "repeat queries must not affect route selection or ordinary snapshot diagnostics"
    )
    env.mapViewport.visibleGlobal = false
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1511 })
    assert(env.menuInspectionStatus:lower():find("stopp", 1, true), "closing a seen map must end direct-query mode")
    mapReads = env.mapTreeReads
    local viewportReads = env.mapViewportQueries
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1512 })
    assert(
        env.mapTreeReads == mapReads and env.mapViewportQueries == viewportReads,
        "closed direct mode must release viewport polling"
    )
    env.callbacks.onFindPOISprites()
    env.callbacks.onInspectWorldMapMenu()
    env.mapViewport.visibleGlobal = true
    env.menuInspectionLogs = {}
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1513 })
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(
        not matchingOutput():find("poi-sprite-", 1, true)
            and env.menuInspectionStatus:find("Captured map state", 1, true),
        "switching to snapshot mode must cancel the direct sprite query"
    )
    env.mapViewport.visibleGlobal = false
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1514 })
    env.callbacks.onFindPOISprites()
    env.callbacks.onTrackFlashingPOIs()
    env.mapViewport.visibleGlobal = true
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1515 })
    env.menuInspectionLogs = {}
    env.eventCallbacks.shortestpath_inspect_world_map_key({
        gameKey = GameKey.F8,
        modifiers = 3,
        isRepeat = false,
    })
    assert(
        not matchingOutput():find("poi-sprite-", 1, true)
            and env.menuInspectionStatus:lower():find("baseline captured", 1, true),
        "switching to the timed probe must cancel direct mode and capture its own baseline"
    )
    env.mapViewport.visibleGlobal = false
    env.eventCallbacks.shortestpath_inspect_world_map_lifecycle({ logicTick = 1516 })
    env.mapViewport.IterateDynamicComponents = function() end
    assert(env.collisionQueries == routeQueries, "diagnostic mode changes must leave the active route untouched")
end
print("main poi_definitions tests passed")

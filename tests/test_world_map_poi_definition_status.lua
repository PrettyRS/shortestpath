package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    local originalConfig = config
    local definitions = {
        [31] = {
            id = 31,
            configName = "GENERAL_STORE_ELEMENT",
            category = 4,
            spriteID = 22360,
            spriteMouseOverID = -1,
            text = "General store",
            subjectText = "Shop",
            isMultiMapElement = false,
        },
        [32] = {
            id = 32,
            configName = "UNRELATED_ELEMENT",
            category = 4,
            spriteID = 22555,
            spriteMouseOverID = -1,
            text = "Other",
            subjectText = "Other",
        },
    }
    local definitionReads, statuses = 0, {}
    config = {
        MapElement = setmetatable({ FromID = function(elementID) return definitions[elementID] end }, {
            __pairs = function()
                definitionReads = definitionReads + 1
                return next, definitions, nil
            end,
        }),
    }
    h.root.visibleGlobal = false
    local query = h.Inspector.new(
        function() error("definitions must not capture map snapshots") end,
        function() error("definitions must not stop a map snapshot") end,
        function() error("definitions must not collect selector traces") end,
        function() error("definitions must bypass snapshot filters") end
    )
    local function status(message) statuses[#statuses + 1] = message end
    query:Arm()
    h.logs = {}
    local previousLookups = h.lookups
    query:FindPOIDefinitions(status)
    assert(
        definitionReads == 1
            and h.lookups == previousLookups
            and not query.mode
            and h.contains("poi-definition-match")
            and h.contains("GENERAL_STORE")
            and h.contains("22360")
            and h.contains("poi-definition-summary")
            and not h.contains("22555")
            and not h.contains("BEGIN capture="),
        "explicit definition lookup must report catalog matches without a map or filtered snapshot collection"
    )
    assert(
        statuses[#statuses]:find("complete: 1 matching", 1, true)
            and statuses[#statuses]:find("0 complete base/_RS3 pairs, 0 reported; 0 companion definitions", 1, true)
            and statuses[#statuses]:find("coordinates are not exposed", 1, true),
        "complete status must distinguish definition and pair counts from marker placements"
    )
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("inactive definition mode must not read native UI") end
    local logCount, statusCount = #h.logs, #statuses
    h.logicListener({ logicTick = 100 })
    h.listener(h.event)
    h.keyListener(h.captureKey)
    assert(
        definitionReads == 1 and #h.logs == logCount and #statuses == statusCount,
        "logic ticks, menu events and the snapshot shortcut must not re-query definitions"
    )
    ui.Interfaces.GetComponent = originalGetComponent

    definitions[31].spriteID = 22555
    definitions[32].spriteMouseOverID = 22360
    h.logs = {}
    query:FindPOIDefinitions(status)
    assert(
        definitionReads == 2
            and h.contains("UNRELATED_ELEMENT")
            and h.contains("GENERAL_STORE_ELEMENT")
            and h.contains("selection=name:store")
            and statuses[#statuses]:find("complete: 2 matching", 1, true),
        "name-selected definitions must survive changed artwork while hover-sprite matches refresh"
    )
    definitions[32].spriteMouseOverID = -1
    definitions[31].configName = "UNRELATED_ELEMENT_31"
    h.logs = {}
    query:FindPOIDefinitions(status)
    assert(
        definitionReads == 3
            and h.contains("poi-definition-summary")
            and not h.contains("poi-definition-match")
            and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "a complete zero-match query must be definitive"
    )

    query:TrackPOIs(status)
    assert(query.mode and query.mode.kind == "tracking")
    query:FindPOIDefinitions(status)
    assert(
        not query.mode and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "definition query must finish a prior tracking session and leave no armed mode"
    )
    query:FindPOISprites(status)
    assert(query.mode and query.mode.kind == "sprite-query")
    query:FindPOIDefinitions(status)
    assert(
        not query.mode and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "definition query must stop sprite mode and supersede its status"
    )

    config.MapElement = nil
    query:FindPOIDefinitions(status)
    assert(
        statuses[#statuses]:find("unavailable", 1, true)
            and statuses[#statuses]:find("coordinates are not exposed", 1, true),
        "unavailable config namespace must not appear as a definitive zero"
    )
    local definitionsHelper = require("src/world_map_element_inspector")
    local originalRun = definitionsHelper.Run
    definitionsHelper.Run = function()
        return {
            visited = 8192,
            matchedScanned = 2,
            matches = nil,
            reported = 2,
            limit = "definitions",
            outputLimit = "none",
            knownFound = 0,
            pairsFound = 1,
            pairsReported = 1,
            counterparts = 1,
        }
    end
    query:FindPOIDefinitions(status)
    assert(
        statuses[#statuses]:find("partial (definitions)", 1, true)
            and statuses[#statuses]:find("2 matches in 8192 scanned", 1, true)
            and statuses[#statuses]:find(
                "1 complete base/_RS3 pairs observed (1 reported), 1 companion definitions",
                1,
                true
            )
            and statuses[#statuses]:find("total unknown", 1, true),
        "a scan budget must report partial matches and observed pairs without claiming a total"
    )
    definitionsHelper.Run = function()
        return {
            visited = 8192,
            matchedScanned = 0,
            matches = nil,
            reported = 0,
            limit = "definitions",
            outputLimit = "none",
            knownFound = 0,
            pairsFound = 0,
            pairsReported = 0,
            counterparts = 0,
        }
    end
    query:FindPOIDefinitions(status)
    assert(
        statuses[#statuses]:find("partial (definitions)", 1, true)
            and statuses[#statuses]:find("0 matches in 8192 scanned", 1, true)
            and statuses[#statuses]:find("total unknown", 1, true),
        "partial zero matches must not be presented as a complete zero"
    )
    definitionsHelper.Run = function()
        return {
            visited = 8192,
            matchedScanned = 70,
            matches = 70,
            reported = 64,
            limit = "none",
            outputLimit = "definitions",
            knownFound = 0,
            pairsFound = 2,
            pairsReported = 1,
            counterparts = 1,
        }
    end
    query:FindPOIDefinitions(status)
    assert(
        statuses[#statuses]:find("complete: 70 matching", 1, true)
            and statuses[#statuses]:find("2 complete base/_RS3 pairs, 1 reported; 1 companion definitions", 1, true),
        "a bounded console output must not reduce the known complete match and pair counts"
    )
    definitionsHelper.Run = originalRun
    config = originalConfig
    query:Destroy()
end
print("world map poi_definition_status tests passed")

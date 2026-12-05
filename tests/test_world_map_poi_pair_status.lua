package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    local originalConfig = config
    local definitions = {
        [88] = { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1, spriteMouseOverID = -1 },
        [3402] = {
            id = 3402,
            configName = "THIGUI_CRAFTINGSHOPICON_rS3",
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
    for elementID = 1, 64 do
        definitions[elementID] = {
            id = elementID,
            configName = "UNPAIRED_ICON_" .. elementID,
            spriteID = 22360,
            spriteMouseOverID = -1,
        }
    end
    local scans, fromIDReads, statuses = 0, 0, {}
    config = {
        MapElement = setmetatable({
            FromID = function(elementID)
                fromIDReads = fromIDReads + 1
                return definitions[elementID]
            end,
        }, {
            __pairs = function()
                scans = scans + 1
                return next, definitions, nil
            end,
        }),
    }
    h.root.visibleGlobal = false
    local query = h.Inspector.new(
        function() error("definitions must not capture snapshots") end,
        function() error("definitions must not stop snapshots") end,
        function() error("definitions must not collect selector traces") end,
        function() error("definitions must bypass snapshot filters") end
    )
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("definition queries must not inspect map UI") end
    h.logs = {}
    query:FindPOIDefinitions(function(message) statuses[#statuses + 1] = message end)
    local baseIndex, rs3Index
    for index, line in ipairs(h.logs) do
        if line:find("poi-definition-match", 1, true) and line:find("element=88 ", 1, true) then
            baseIndex = index
            assert(
                line:find("sprite=-1 ", 1, true)
                    and line:find("pair=88:3402", 1, true)
                    and line:find("variant=base", 1, true)
            )
        elseif line:find("poi-definition-match", 1, true) and line:find("element=3402 ", 1, true) then
            rs3Index = index
            assert(
                line:find("sprite=22384 ", 1, true)
                    and line:find("pair=88:3402", 1, true)
                    and line:find("variant=rs3", 1, true)
            )
        end
    end
    assert(
        baseIndex and rs3Index == baseIndex + 1 and baseIndex < 7,
        "the old base and high-ID RS3 definition must be adjacent ahead of capped low-ID singles"
    )
    assert(
        h.contains("element=3900 ")
            and h.contains("selection=counterpart")
            and h.contains("matches=68 reported=64")
            and h.contains("pairsFound=2 pairsReported=2 counterparts=1")
            and statuses[#statuses]:find("complete: 68 matching", 1, true)
            and statuses[#statuses]:find("2 complete base/_RS3 pairs, 2 reported; 1 companion definitions", 1, true),
        "complete counts must include unselected companions without splitting pairs at the output cap"
    )
    local logCount, statusCount, configReads = #h.logs, #statuses, fromIDReads
    h.logicListener({ logicTick = 3100 })
    h.listener(h.event)
    h.keyListener(h.captureKey)
    assert(
        scans == 1 and fromIDReads == configReads and #h.logs == logCount and #statuses == statusCount,
        "subsequent logic, menu and hotkey events must not re-read configs or UI"
    )
    definitions[3402].spriteID = 22385
    h.logs = {}
    query:FindPOIDefinitions(function(message) statuses[#statuses + 1] = message end)
    local refreshed
    for _, line in ipairs(h.logs) do
        if line:find("poi-definition-match element=3402 ", 1, true) then refreshed = line end
    end
    assert(
        scans == 2
            and refreshed
            and refreshed:find("sprite=22385 ", 1, true)
            and not refreshed:find("sprite=22384 ", 1, true)
            and refreshed:find("pair=88:3402", 1, true),
        "each explicit query must read current pair artwork without retained config proxies"
    )
    ui.Interfaces.GetComponent = originalGetComponent
    config = originalConfig
    query:Destroy()
end

print("world map poi_pair_status tests passed")

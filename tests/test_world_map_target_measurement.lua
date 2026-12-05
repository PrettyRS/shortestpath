package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    local statuses, diagnosticReads, playerReads = {}, 0, 0
    local intended, physical
    local dispatchDiagnostic = "projection=approximate zoom=75\ntrace phase=default-center mode=approximate"
    local function status(message) statuses[#statuses + 1] = message end
    local function playerTile()
        playerReads = playerReads + 1
        return intended, physical
    end
    local comparison = h.Inspector.new(
        function() error("measurement must not capture map snapshots") end,
        function() error("closing the map must not stop a targeting measurement") end,
        function(includeStatus, includeTrace)
            assert(includeStatus and includeTrace)
            diagnosticReads = diagnosticReads + 1
            return dispatchDiagnostic
        end,
        function() error("explicit measurement must not read snapshot filters") end
    )
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("measurement must not read native map UI") end
    h.logs = {}
    comparison:RecordDestination(setmetatable({}, {
        __index = function() error("unarmed measurements must not read selections") end,
    }))
    assert(diagnosticReads == 0)
    comparison:MeasureTargeting(status, playerTile)
    h.keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    h.keyListener({ gameKey = GameKey.F8, modifiers = 1, isRepeat = false })
    assert(playerReads == 0 and #h.logs == 0)
    h.keyListener(h.captureKey)
    assert(statuses[#statuses]:find("Select a map destination first", 1, true) and playerReads == 0)
    local selected = { x = 3260, z = 3221, level = 0 }
    comparison:RecordDestination(selected)
    selected.x, selected.z = 1, 2
    dispatchDiagnostic = "projection=pin zoom=200"
    h.root.visibleGlobal = false
    h.logicListener()
    h.listener(h.event)
    h.keyListener(h.captureKey)
    assert(
        statuses[#statuses]:find("unavailable", 1, true) and #h.logs == 0,
        "missing current player data must preserve the baseline for retry"
    )
    intended, physical = { x = 3308, z = 3233, level = 0 }, { x = 3308, z = 3233, level = 0 }
    h.keyListener(h.captureKey)
    assert(
        h.contains("selected source=(3260,3221,0) display=(3260,3221,0)")
            and h.contains("intended source=(3308,3233,0) display=(3308,3233,0)")
            and h.contains("delta source=(+48,+12,+0) display=(+48,+12) sameLevel=true")
            and h.contains("dispatch projection=approximate zoom=75")
            and h.contains("dispatch trace phase=default-center")
            and not h.contains("zoom=200")
            and diagnosticReads == 1,
        "comparison must retain the immutable pick and dispatch diagnostics, not the later map state"
    )
    local logCount, reads = #h.logs, playerReads
    h.keyListener(h.captureKey)
    h.logicListener()
    assert(
        #h.logs == logCount and playerReads == reads,
        "a successful comparison must finish once, without polling or repeated captures"
    )

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3504, z = 1502, level = 0 })
    intended, physical = { x = 3514, z = 1514, level = 0 }, { x = 4026, z = 2026, level = 0 }
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains("selected source=(3504,1502,0) display=(4208,3294,0)")
            and h.contains("intended source=(3514,1514,0) display=(4218,3306,0)")
            and h.contains("player physical=(4026,2026,0)")
            and h.contains("delta source=(+10,+12,+0) display=(+10,+12)"),
        "Havenhythe comparisons must distinguish source, displayed and physical region coordinates"
    )

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3310, z = 3220, level = 0 })
    comparison:RecordDestination({ x = 3320, z = 3230, level = 0 })
    intended = { x = 3310, z = 3220, level = 1 }
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains("BEGIN selection=2")
            and h.contains("selected source=(3320,3230,0)")
            and h.contains("delta source=(-10,-10,+1) display=(-10,-10) sameLevel=false")
            and statuses[#statuses]:find("different levels", 1, true),
        "a replacement pick and a different plane must not be presented as a valid flat-map calibration"
    )

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 0, z = 0, level = 0 })
    h.logs = {}
    for _, bad in ipairs({
        { x = -1, z = 0, level = 0 },
        { x = 12800, z = 0, level = 0 },
        { x = 0.5, z = 0, level = 0 },
        { x = 0 / 0, z = 0, level = 0 },
        { x = 0, z = 0, level = -1 },
        { x = 0, z = 0 },
        "invalid",
    }) do
        intended = bad
        h.keyListener(h.captureKey)
        assert(#h.logs == 0 and statuses[#statuses]:find("unavailable", 1, true))
    end
    intended, physical = { x = 0, z = 0, level = 0 }, nil
    h.keyListener(h.captureKey)
    assert(h.contains("intended source=(0,0,0)") and h.contains("display=(+0,+0) sameLevel=true"))
    ui.Interfaces.GetComponent = originalGetComponent

    for _, cancel in ipairs({
        function() comparison:Arm() end,
        function() comparison:FindPOISprites(status) end,
        function() comparison:TrackPOIs(status) end,
    }) do
        comparison:MeasureTargeting(status, function() error("cancelled measurement must not read a player") end)
        comparison:RecordDestination({ x = 3260, z = 3221, level = 0 })
        cancel()
        h.logs = {}
        h.keyListener(h.captureKey)
        assert(not h.contains("target-compare BEGIN"), "another diagnostic must cancel the pending comparison")
    end
    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3260, z = 3221, level = 0 })
    local staleKey, staleLogic = h.keyListener, h.logicListener
    comparison:Destroy()
    local oldStatuses = #statuses
    h.logs = {}
    staleKey(h.captureKey)
    staleLogic()
    assert(#h.logs == 0 and #statuses == oldStatuses, "shutdown must discard pending targeting measurements")
end

print("world map target_measurement tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
do
    -- Losing/recovering an anchor changes only the label, not a frozen tile.
    h.startCold()
    local calibrated = h.expectTarget(800, 400, 3200, 3500)
    local before = h.allocations
    h.sprite.spriteID = 22448
    local lost = h.approximate(3200, 3500)
    assert(lost.args[2] == calibrated.args[2] and h.allocations == before)
    assert(h.plugin:GetDiagnostic(true, false):find("reason=ready (approximate)", 1, true))
    h.sprite.spriteID = 22446
    assert(h.expectTarget(800, 400, 3200, 3500).args[2] == calibrated.args[2] and h.allocations == before)
    -- A recognized real pin outside the viewport is also not a geographic anchor.
    h.sprite.xyGlobal.x = 1074.5
    assert(h.approximate(3200, 3500).args[2] == calibrated.args[2])

    -- No wheel is required to continue a calibrated view through a zoom.
    h.startCold()
    h.expectTarget(800, 400, 3200, 3500)
    h.sprite.spriteID = 22448
    var.VarClient.WORLDMAP_ZOOM.value = 50
    local frozenEstimate = h.approximate(3244, 3483)
    assert(frozenEstimate.args[2].x == 3244 and frozenEstimate.args[2].z == 3483 and frozenEstimate.args[2].level == 0)
    local canvas = h.mark(frozenEstimate, 801, 400)
    assert(h.traceHas("zoom-start", "pin") and h.traceHas("zoom-estimate", "approximate"))
    assert(
        h.plugin
            :GetDiagnostic(true, false)
            :find("origin=(2843.750,3683.000) units=2.000 zoomPivot=viewport-center", 1, true)
    )
    local clears = canvas.clears
    for _ = 1, 24 do
        Event.Logic.Fire()
        assert(h.approximate(3244, 3483).args[2] == frozenEstimate.args[2])
    end
    assert(canvas.clears == clears and h.plugin.trace.count <= 16)
    local stableTrace = h.plugin:GetDiagnostic(false, true)
    for _ = 1, 20 do
        Event.Logic.Fire()
        h.approximate(3244, 3483)
    end
    assert(
        h.plugin:GetDiagnostic(false, true) == stableTrace,
        "stable frames must stop recording after the diagnostic sampling window"
    )
    h.gesture(h.wheelHook, 800, 400, h.viewport)
    h.gesture(h.wheelHook, 800, 400)
    assert(h.approximate(3244, 3483).args[2] == frozenEstimate.args[2] and canvas.clears == clears)
    assert(h.traceHas("wheel", "approximate"))

    -- Pin correction continues after the percentage is unchanged.
    h.sprite.spriteID = 22446
    for i = 0, 8 do
        h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 754.5 + 2 * i, 364.5 + 2 * i
        h.mark(h.expectTarget(800, 400, 3210 - i, 3495 + i), 800, 400)
    end
    assert(h.traceHas("anchor", "approximate"), "pin reacquisition must preserve a pre-correction sample")
    h.selectEntry(frozenEstimate)
    assert(
        h.selected[#h.selected] == frozenEstimate.args[2]
            and h.selected[#h.selected].x == 3244
            and h.selected[#h.selected].z == 3483
    )
    local beforeGates = #h.selected
    h.playerAvailable = false
    h.selectEntry(frozenEstimate)
    assert(#h.selected == beforeGates)
    h.playerAvailable = true
    var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
    h.selectEntry(frozenEstimate)
    assert(#h.selected == beforeGates)
    var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
    h.label.content = "RuneScape Underground"
    h.selectEntry(frozenEstimate)
    assert(#h.selected == beforeGates)
    h.label.content = "RuneScape Surface"
    h.activeInterface = nil
    Event.Logic.Fire()
    h.activeInterface = h.interface
    Event.Logic.Fire()
    h.selectEntry(frozenEstimate)
    assert(#h.selected == beforeGates, "a frozen approximate action must not survive close/reopen")

    -- Intermediate percentages compose and reverse without tile-rounding origins.
    h.startCold()
    h.expectTarget(800, 400, 3200, 3500)
    h.sprite.spriteID = 22448
    for _, zoom in ipairs({ 75, 50, 37 }) do
        var.VarClient.WORLDMAP_ZOOM.value = zoom
        Event.Logic.Fire()
    end
    h.approximate(3273, 3472)
    for _, zoom in ipairs({ 50, 75, 100 }) do
        var.VarClient.WORLDMAP_ZOOM.value = zoom
        Event.Logic.Fire()
    end
    h.approximate(3200, 3500)
    h.expectTarget(801, 399, 3200, 3500, nil, nil, nil, true)
    h.expectTarget(802, 398, 3201, 3501, nil, nil, nil, true)

    -- Rebasing mid-drag preserves only subsequent movement at the new scale.
    h.startCold()
    h.expectTarget(800, 400, 3200, 3500)
    h.gesture(h.clickHook, 800, 400)
    h.gesture(h.clickHook, 800, 400, h.viewport)
    h.sprite.spriteID = 22448
    h.gesture(h.holdHook, 830, 380)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    h.mark(h.approximate(3236, 3478), 801, 400)
    h.gesture(h.holdHook, 840, 390)
    h.gesture(h.holdHook, 840, 390, h.viewport)
    h.gesture(h.releaseHook, 840, 390)
    h.gesture(h.releaseHook, 840, 390, h.viewport)
    h.mark(h.approximate(3231, 3483), 801, 400)

    -- Wheel delivery preserves the starting sample; duplicate notifications
    -- cannot create extra zoom-estimate samples or apply geometry twice.
    h.startCold()
    h.expectTarget(800, 400, 3200, 3500)
    h.sprite.spriteID = 22448
    h.gesture(h.wheelHook, 800, 400)
    h.gesture(h.wheelHook, 800, 400, h.viewport)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    h.approximate(3244, 3483)
    local estimates = 0
    for _ = 1, 24 do
        Event.Logic.Fire()
        h.approximate(3244, 3483)
    end
    for line in h.plugin:GetDiagnostic(false, true):gmatch("[^\n]+") do
        if line:find("phase=zoom-estimate", 1, true) then
            estimates = estimates + 1
            assert(line:find("mode=approximate", 1, true))
        end
    end
    assert(estimates == 1 and h.traceHas("wheel", "pin") and h.plugin.trace.count <= 16)

    -- Without the default opening zoom, cold arrows and absent/malformed
end

print("cold_start passed")

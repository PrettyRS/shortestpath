package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
do
    -- Havenhythe labels stay in displayed space; callbacks stay in source space.
    h.startCold(4164, 3311)
    local haven = h.expectTarget(800, 400, 4164, 3311)
    assert(haven.args[2].x == 3460 and haven.args[2].z == 1519 and haven.args[2].level == 0)
    h.mark(haven, 800, 400)
    h.sprite.spriteID = 22448
    var.VarClient.WORLDMAP_ZOOM.value = 50
    haven = h.approximate(4208, 3294)
    assert(haven.args[2].x == 3504 and haven.args[2].z == 1502 and haven.args[2].level == 0)
    h.mark(haven, 801, 400)

    h.startCold(1, 1, function()
        h.sprite.xyGlobal.x, h.sprite.xyGlobal.y = 778.5, 370.5
    end)
    h.expectTarget(804, 396, 1, 1)
    h.sprite.spriteID = 22448
    h.approximate(0, 0)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    h.hoverAt(800, 400)
    assert(
        h.request(1).entryCount == 1
            and h.plugin:GetDiagnostic(true, false):find("projected tile outside world bounds", 1, true)
    )

    -- Prifddinas opens at 100% with no pin when the player is elsewhere.
    -- Replay the native geometry and stale player/focus from the supplied capture.
    local function startPrif(configure)
        h.startCold(2790, 3452, function()
            h.label.content = "Prifddinas"
            h.viewport.width, h.viewport.height = 3215, 1408
            h.tooltip.visibleGlobal = false
            if configure then configure() end
        end)
    end
    startPrif()
    assert(h.request(1).entryCount == 1, "Prifddinas still requires native hover calibration")
    local prifCentre = h.expectTarget(1720, 736, 2208, 3360, 1.5, 2, nil, true)
    assert(prifCentre.args[2].level == 1, "Prifddinas picks must target the city plane")
    h.mark(prifCentre, 1720, 736)
    local prifAllocations = h.allocations
    assert(
        h.expectTarget(1720, 736, 2208, 3360, nil, nil, nil, true).args[2] == prifCentre.args[2]
            and h.allocations == prifAllocations,
        "stable Prifddinas picks must reuse the coordinate"
    )
    local southwest = h.expectTarget(1080, 1120, 2048, 3264, nil, nil, nil, true)
    assert(southwest.args[2].level == 0, "the southwest map section uses plane zero")
    local northwest = h.expectTarget(1332, 356, 2111, 3455, nil, nil, nil, true)
    assert(northwest.args[2].level == 0, "the northwest map section uses plane zero")
    for _, point in ipairs({ { 1076, 736 }, { 2104, 736 }, { 1720, 352 }, { 1720, 1124 } }) do
        h.hoverAt(point[1], point[2])
        assert(h.request(1).entryCount == 1, "blank space outside Prifddinas must not select world tiles")
    end
    h.gesture(h.clickHook, 1720, 736)
    h.gesture(h.holdHook, 1760, 716)
    h.gesture(h.releaseHook, 1760, 716)
    h.expectTarget(1720, 736, 2198, 3355, nil, nil, nil, true)
    var.VarClient.WORLDMAP_ZOOM.value = 50
    h.expectTarget(1832, 736, 2226, 3355, nil, nil, nil, true)
    h.selectEntry(prifCentre)
    assert(h.selected[#h.selected] == prifCentre.args[2], "Prifddinas picks stay frozen after pan and zoom")

    -- Switching between two supported maps must invalidate hooks, projection,
    -- cached planes, and menu callbacks even without a close/reopen.
    h.startCold(2208, 3360, function()
        var.VarClient.WORLDMAP_PLAYER_COORD.value.level = 1
    end)
    local surfacePick = h.expectTarget(800, 400, 2208, 3360)
    assert(surfacePick.args[2].level == 0)
    h.label.content = "Prifddinas"
    local beforeSwitch = #h.selected
    h.selectEntry(surfacePick)
    assert(#h.selected == beforeSwitch, "a Surface menu must be rejected immediately after a map switch")
    Event.Logic.Fire()
    assert(h.request(1).entryCount == 1, "switching maps needs fresh hover calibration")
    local cityPick = h.expectTarget(800, 400, 2208, 3360)
    assert(
        cityPick.args[2] ~= surfacePick.args[2] and cityPick.args[2].level == 1,
        "identical display tiles on different maps must not reuse a cached source plane"
    )
    local cityRoute = {
        { x = 2208, z = 3360, level = 1 },
        { x = 2209, z = 3360, level = 1 },
    }
    h.plugin:SetPath(cityRoute[2], cityRoute)
    local cityCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
    assert(
        cityCanvas.items[1].kind == "triangle" and cityCanvas.items[#cityCanvas.items].kind == "sprite",
        "the city route and destination must render on Prifddinas"
    )
    h.label.content = "RuneScape Surface"
    h.selectEntry(cityPick)
    assert(#h.selected == beforeSwitch, "a city menu must be rejected immediately on return to Surface")
    Event.Logic.Fire()
    h.expectTarget(800, 400, 2208, 3360)
    local surfaceCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
    assert(#surfaceCanvas.items == 0, "Surface must not retain city-plane route or destination drawables")

    -- A real city pin takes precedence over the fixed opening anchor.
    startPrif(function()
        h.tooltip.visibleGlobal = true
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 2210, z = 3365, level = 1 }
    end)
    local pinned = h.expectTarget(800, 400, 2210, 3365)
    h.mark(pinned, 800, 400)
    h.sprite.spriteID = 22448
    h.expectTarget(800, 400, 2210, 3365, nil, nil, nil, true)
    h.sprite.spriteID = 22446
    h.expectTarget(800, 400, 2210, 3365)

    startPrif(function()
        -- A stale visible pin for a player outside the selected map cannot anchor it.
        h.tooltip.visibleGlobal = true
    end)
    h.expectTarget(1720, 736, 2208, 3360, nil, nil, nil, true)
    var.VarClient.WORLDMAP_FOCUS.value = { x = 2791, z = 3452, level = 0 }
    h.hoverAt(1720, 736)
    assert(h.request(1).entryCount == 1, "a context change must not silently reuse the default anchor")
    startPrif(function() var.VarClient.WORLDMAP_ZOOM.value = 75 end)
    h.hoverAt(1720, 736)
    assert(h.request(1).entryCount == 1, "a cold Prifddinas map at a different zoom has no verified anchor")
end

print("maps passed")

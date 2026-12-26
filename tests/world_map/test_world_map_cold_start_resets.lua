package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map/world_map_fixture").new()
require("tests/world_map/world_map_actions").new(h)
do
    -- variables still cannot synthesize a Surface anchor.
    h.startCold(3200, 9800, function() h.sprite.spriteID = 22448 end)
    h.noAction()
    for _, configure in ipairs({
        function() h.interface.children[5] = nil end,
        function() h.tooltip.visibleGlobal = false end,
        function() h.tooltip.type = ui.ComponentType.SPRITE end,
        function() h.tooltip.children = {} end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD = nil end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = nil end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = "bad" end,
        function() var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500 } end,
        function() var.VarClient.WORLDMAP_ZOOM = nil end,
        function() var.VarClient.WORLDMAP_ZOOM.value = "50" end,
        function() var.VarClient.WORLDMAP_ZOOM.value = 0 end,
        function() var.VarClient = nil end,
        function() var = nil end,
    }) do
        h.startCold(nil, nil, configure)
        h.noAction()
    end
    h.startCold(nil, nil, function()
        var.VarClient.WORLDMAP_FOCUS = nil
        h.sprite.spriteID = 22448
    end)
    h.noAction()
    h.sprite.spriteID = 22446
    h.expectTarget(800, 400, 3200, 3500)

    -- Each conservative reset erases calibration. Valid variables plus an
    -- arrow cannot recover it; a visible pin and fresh hover can.
    for _, reset in ipairs({
        function()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
            h.noAction()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
        end,
        function()
            var.VarClient.WORLDMAP_ZOOM.value = 0
            h.noAction()
            var.VarClient.WORLDMAP_ZOOM.value = 100
        end,
        function()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3201, z = 3500, level = 0 }
            var.VarClient.WORLDMAP_ZOOM.value = 50
            h.noAction()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3200, z = 3500, level = 0 }
            var.VarClient.WORLDMAP_ZOOM.value = 100
        end,
        function()
            h.viewport.width = 799
            h.noAction()
            h.viewport.width = 800
        end,
        function()
            Event.WindowFocusChanged.Fire({ hasFocus = false })
            Event.WindowFocusChanged.Fire({ hasFocus = true })
        end,
        function() Event.WindowSizeChanged.Fire({ newWidth = 1600, newHeight = 1200 }) end,
    }) do
        h.startCold()
        local captured = h.expectTarget(800, 400, 3200, 3500)
        h.sprite.spriteID = 22448
        reset()
        h.noAction()
        h.selectEntry(captured)
        assert(
            h.selected[#h.selected] == captured.args[2],
            "dispatch must not invent a projection-availability gate for a frozen valid tile"
        )
        h.sprite.spriteID = 22446
        h.expectTarget(800, 400, 3200, 3500)
    end
end

print("cold_start_resets passed")

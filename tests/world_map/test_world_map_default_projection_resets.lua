package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map/world_map_fixture").new()
require("tests/world_map/world_map_actions").new(h)
do
    local function startDefault(configure)
        h.startCold(3297, 10132, function()
            var.VarClient.WORLDMAP_ZOOM.value = 75
            h.sprite.spriteID = 22448
            h.interface.canvas.xyGlobal.x = 225
            h.interface.canvas.width, h.interface.canvas.height = 800, 600
            if configure then configure() end
        end)
    end
    local function defaultCentre()
        return h.expectTarget(625, 332, 3231, 3229, nil, nil, nil, true)
    end
    -- A default calibration obeys the same context reset gates as a pin
    -- calibration. Ordinary menu/logic refreshes must never seed it again.
    for _, reset in ipairs({
        function()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = nil
            h.noAction()
            var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3297, z = 10132, level = 0 }
        end,
        function()
            var.VarClient.WORLDMAP_ZOOM.value = 0
            h.noAction()
            var.VarClient.WORLDMAP_ZOOM.value = 75
        end,
        function()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3298, z = 10132, level = 0 }
            h.noAction()
            var.VarClient.WORLDMAP_FOCUS.value = { x = 3297, z = 10132, level = 0 }
        end,
        function()
            h.viewport.width = 801
            h.noAction()
            h.viewport.width = 800
        end,
        function()
            h.interface.canvas.xyGlobal.x = 226
            h.noAction()
            h.interface.canvas.xyGlobal.x = 225
        end,
        function()
            h.interface.canvas.xyGlobal.y = 33
            h.noAction()
            h.interface.canvas.xyGlobal.y = 32
        end,
        function()
            h.interface.canvas.width = 801
            h.noAction()
            h.interface.canvas.width = 800
        end,
        function()
            h.interface.canvas.height = 601
            h.noAction()
            h.interface.canvas.height = 600
        end,
        function()
            h.interface.canvas.visibleGlobal = false
            h.noAction()
            h.interface.canvas.visibleGlobal = true
        end,
        function()
            local canvas = h.interface.canvas
            h.interface.canvas = nil
            h.noAction()
            h.interface.canvas = canvas
        end,
        function()
            Event.WindowFocusChanged.Fire({ hasFocus = false })
            Event.WindowFocusChanged.Fire({ hasFocus = true })
        end,
        function() Event.WindowSizeChanged.Fire({ newWidth = 1600, newHeight = 1200 }) end,
    }) do
        startDefault()
        local captured = defaultCentre()
        h.mark(captured, 625, 332)
        reset()
        Event.Logic.Fire()
        h.noAction()
        h.selectEntry(captured)
        assert(
            h.selected[#h.selected] == captured.args[2],
            "projection resets must not invalidate an otherwise valid frozen menu"
        )
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
        var.VarClient.WORLDMAP_FOCUS.value = var.VarClient.WORLDMAP_PLAYER_COORD.value
        h.sprite.spriteID = 22446
        h.expectTarget(800, 400, 3200, 3500)
    end
end

print("default_projection_resets passed")

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_fixture").new()
require("tests/world_map_actions").new(h)
do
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

        -- Switching from Underground to Surface bootstraps the assumed centre,
        -- not the dungeon-valued player/focus variables from the native capture.
        startDefault(function() h.label.content = "RuneScape Underground" end)
        assert(h.request(1).entryCount == 1)
        h.label.content = "RuneScape Surface"
        Event.Logic.Fire()
        assert(h.request(1).entryCount == 1, "default projection still requires fresh native hover")
        local initial = h.expectTarget(625, 332, 3231, 3229, 2, 1.5, nil, true)
        assert(initial.args[2].x == 3231 and initial.args[2].z == 3229 and initial.args[2].level == 0)
        local defaultCanvas = h.mark(initial, 625, 332)
        assert(h.traceHas("default-center", "approximate"))
        local clears = defaultCanvas.clears
        local initialAllocations = h.allocations
        for _ = 1, 24 do
            Event.Logic.Fire()
            assert(defaultCentre().args[2] == initial.args[2])
        end
        assert(
            defaultCanvas.clears == clears and h.allocations == initialAllocations,
            "stable default picks must reuse the frozen coordinate and draw commands"
        )

        h.gesture(h.clickHook, 625, 332)
        h.gesture(h.holdHook, 655, 302)
        h.gesture(h.holdHook, 655, 302, h.viewport)
        h.gesture(h.releaseHook, 655, 302)
        h.mark(h.expectTarget(625, 332, 3221, 3219, nil, nil, nil, true), 625, 332)
        var.VarClient.WORLDMAP_ZOOM.value = 50
        h.mark(h.expectTarget(800, 400, 3309, 3185, nil, nil, nil, true), 801, 400)
        var.VarClient.WORLDMAP_ZOOM.value = 75
        h.expectTarget(625, 332, 3221, 3219, nil, nil, nil, true)
        h.selectEntry(initial)
        assert(
            h.selected[#h.selected] == initial.args[2],
            "a default-view selection must stay frozen across pan and zoom"
        )

        local beforeReopen = #h.selected
        h.viewport.visibleGlobal = false
        Event.Logic.Fire()
        h.viewport.visibleGlobal = true
        Event.Logic.Fire()
        assert(h.request(1).entryCount == 1)
        defaultCentre()
        h.selectEntry(initial)
        assert(#h.selected == beforeReopen, "reopening invalidates the old default-view menu generation")

        -- Real geometry overrides the assumption and restores normal labels.
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = 3200, z = 3500, level = 0 }
        var.VarClient.WORLDMAP_FOCUS.value = var.VarClient.WORLDMAP_PLAYER_COORD.value
        h.sprite.spriteID = 22446
        h.mark(h.expectTarget(800, 400, 3200, 3500), 800, 400)
        h.interface.children[5] = nil
        h.noAction()
        h.interface.children[5], h.sprite.spriteID = h.tooltip, 22448
        h.noAction()
        h.sprite.spriteID = 22446
        h.expectTarget(800, 400, 3200, 3500)

        -- The off-map default can have no player marker or pin layer at all.
        for _, configure in ipairs({
            function() h.interface.children[5] = nil end,
            function() h.tooltip.visibleGlobal = false end,
            function() h.tooltip.type = ui.ComponentType.SPRITE end,
            function() h.tooltip.children = {} end,
            function()
                h.sprite.spriteID = 22446
                h.sprite.visibleGlobal = false
            end,
        }) do
            startDefault(configure)
            local entry = defaultCentre()
            h.mark(entry, 625, 332)
            var.VarClient.WORLDMAP_ZOOM.value = 50
            Event.Logic.Fire()
            assert(defaultCentre().args[2] == entry.args[2])
            h.mark(h.expectTarget(800, 400, 3319, 3195, nil, nil, nil, true), 801, 400)
        end
        startDefault(function()
            h.viewport.xyGlobal.x, h.viewport.xyGlobal.y = 100, 50
            h.viewport.width, h.viewport.height = 1200, 800
        end)
        h.mark(h.expectTarget(625, 332, 3231, 3229, nil, nil, nil, true), 625, 332)
        h.mark(h.expectTarget(700, 450, 3256, 3190, nil, nil, nil, true), 700, 449)
        -- Replay the supplied 3440x1440 native geometry. The legend clips only
        -- the hover layer; (3231,3229) is assumed at the full canvas centre.
        startDefault(function()
            h.viewport.width, h.viewport.height = 3215, 1408
            h.interface.canvas.xyGlobal.x = 0
            h.interface.canvas.width, h.interface.canvas.height = 3440, 1408
            h.tooltip.visibleGlobal = false
        end)
        h.mark(h.expectTarget(1720, 736, 3231, 3229, nil, nil, nil, true), 1720, 736)
        h.mark(h.expectTarget(2140, 694, 3371, 3243, nil, nil, nil, true), 2140, 694)
        h.expectTarget(1492, 532, 3155, 3297, nil, nil, nil, true)
        -- At the old projection's (3299,3220) tile centre, target the measured
        -- intended tile (3307,3231), with the same picking/drawing transform.
        h.mark(h.expectTarget(1948, 730, 3307, 3231, nil, nil, nil, true), 1948, 730)
        local canvasDiagnostic = h.plugin:GetDiagnostic(true, false)
        assert(
            canvasDiagnostic:find("origin=(2657.667,3474.333) units=3.000", 1, true)
                and canvasDiagnostic:find("calibration=default-canvas-center", 1, true)
        )
        h.startCold(nil, nil, function() var.VarClient.WORLDMAP_ZOOM.value = 75 end)
        h.expectTarget(800, 400, 3200, 3500)
        assert(h.plugin:GetDiagnostic(true, false):find("calibration=player-pin", 1, true))
        h.startCold(nil, nil, function()
            var.VarClient.WORLDMAP_ZOOM.value = 75
            h.interface.canvas = nil
        end)
        h.expectTarget(800, 400, 3200, 3500)

        -- Missing or invalid drawing geometry cannot bootstrap an origin, nor
        -- can restoring it later recenter an already-open view.
        for _, invalidate in ipairs({
            function() h.interface.canvas = nil end,
            function() h.interface.canvas.visibleGlobal = false end,
            function() h.interface.canvas.type = ui.ComponentType.SPRITE end,
            function() h.interface.canvas.categoryID = 0 end,
            function() h.interface.canvas.dynamicID = 0 end,
            function() h.interface.canvas.width = 0 end,
            function() h.interface.canvas.height = 0 end,
        }) do
            local restoredCanvas
            startDefault(function()
                restoredCanvas = h.interface.canvas
                invalidate()
            end)
            h.noAction()
            h.interface.canvas = restoredCanvas
            restoredCanvas.visibleGlobal, restoredCanvas.type = true, ui.ComponentType.LAYER
            restoredCanvas.categoryID, restoredCanvas.dynamicID = -1, -1
            restoredCanvas.width, restoredCanvas.height = 800, 600
            h.noAction()
        end

        -- Invalid opening state consumes the bootstrap opportunity. Restoring
        -- variables or reaching 75% later cannot recenter a potentially moved view.
        for _, configure in ipairs({
            function() var.VarClient.WORLDMAP_PLAYER_COORD = nil end,
            function() var.VarClient.WORLDMAP_PLAYER_COORD.value = "bad" end,
            function() var.VarClient.WORLDMAP_ZOOM = nil end,
            function() var.VarClient.WORLDMAP_ZOOM.value = 50 end,
            function() var.VarClient.WORLDMAP_ZOOM.value = "75" end,
            function() var.VarClient.WORLDMAP_ZOOM.value = 0 end,
            function() var = nil end,
            function() h.playerAvailable = false end,
        }) do
            startDefault(configure)
            h.noAction()
            var = {
                VarClient = {
                    WORLDMAP_PLAYER_COORD = { value = { x = 3297, z = 10132, level = 0 } },
                    WORLDMAP_FOCUS = { value = { x = 3297, z = 10132, level = 0 } },
                    WORLDMAP_ZOOM = { value = 75 },
                },
            }
            h.playerAvailable = true
            h.noAction()
        end
    end
end

print("default_projection passed")

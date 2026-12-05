local Actions = {}
function Actions.new(h)
    function h.hoverAt(x, y, scaleX, scaleY, hook)
        h.mouse = { x = x * (scaleX or 1), y = y * (scaleY or 1) }
        h.viewport.isMouseOver = true
        local callback = assert(h.viewport.hooks[hook or h.repeatHook]).callback
        assert(
            callback(h.deadComponent, x - h.viewport.xyGlobal.x, y - h.viewport.xyGlobal.y) == true,
            "native mouse hooks must preserve other listeners"
        )
    end

    function h.expectTarget(x, y, expectedX, expectedZ, scaleX, scaleY, hook, approximate)
        local priorSelections = #h.selected
        h.hoverAt(x, y, scaleX, scaleY, hook)
        local menu = h.request(1)
        assert(menu.entryCount == 2 and menu.swaps == 1)
        local entry = menu.entries[1]
        local expectedLabel = ("Set Shortest Path destination (%d, %d)%s"):format(
            expectedX,
            expectedZ,
            approximate and " [approximate]" or ""
        )
        assert(entry.label == expectedLabel, entry.label .. " ~= " .. expectedLabel)
        assert(menu.entries[2].label == "native 1", "native action must remain the default left-click")
        assert(#h.selected == priorSelections, "building a menu must not set the route")
        return entry
    end
    function h.queuedInput(sourceViewport, sourceCanvas)
        local beforePan, beforeZoom, beforeHover = h.plugin.panEvents, h.plugin.zoomEvents, h.plugin.hoverEvents
        for _, hook in ipairs({ h.hoverHook, h.repeatHook, h.leaveHook, h.clickHook, h.holdHook, h.releaseHook }) do
            local event = assert(sourceViewport.hooks[hook]).callback
            assert(event(h.deadComponent, 1267, 500) == true)
        end
        for _, hook in ipairs({ h.clickHook, h.holdHook, h.releaseHook, h.wheelHook }) do
            local event = assert(sourceCanvas.hooks[hook]).callback
            assert(event(h.deadComponent, 1492, 500) == true)
        end
        assert(
            h.plugin.panEvents == beforePan
                and h.plugin.zoomEvents == beforeZoom
                and h.plugin.hoverEvents == beforeHover,
            "queued input from an unavailable native map must not affect route selection"
        )
    end

    function h.withheld()
        h.hoverAt(1492, 532)
        assert(h.request(1).entryCount == 1)
    end
    function h.gesture(hook, x, y, target)
        target = target or h.interface.canvas
        h.mouse = { x = x * (h.plugin.projection.scaleX or 1), y = y * (h.plugin.projection.scaleY or 1) }
        assert(
            target.hooks[hook].callback(h.deadComponent, x - target.xyGlobal.x, y - target.xyGlobal.y) == true,
            "map gesture observers must preserve native input handling"
        )
    end
    function h.startCold(x, z, configure)
        h.activeInterface = nil
        Event.Logic.Fire()
        var = {
            VarClient = {
                WORLDMAP_PLAYER_COORD = { value = { x = x or 3200, z = z or 3500, level = 0 } },
                WORLDMAP_FOCUS = { value = { x = x or 3200, z = z or 3500, level = 0 } },
                WORLDMAP_ZOOM = { value = 100 },
            },
        }
        h.available, h.playerAvailable = true, true
        h.interface, h.viewport, h.sprite, h.tooltip, h.label = h.makeMap(774.5, 374.5)
        h.activeInterface = h.interface
        h.viewport.width, h.viewport.height = 800, 600
        if configure then configure() end
        Event.Logic.Fire()
    end
    function h.approximate(x, z)
        return h.expectTarget(800, 400, x, z, nil, nil, nil, true)
    end
    function h.mark(entry, x, y)
        h.selectEntry(entry)
        assert(h.selected[#h.selected] == entry.args[2], "dispatch must preserve the captured source object")
        h.plugin:SetPath(entry.args[2])
        local canvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
        local marker = canvas.items[#canvas.items]
        assert(not canvas.hidden and marker and marker.kind == "sprite" and marker.spriteID == 21039)
        assert(
            h.viewport.xyGlobal.x + marker.x + marker.width / 2 == x
                and h.viewport.xyGlobal.y + marker.y + marker.height / 2 == y,
            "picking and drawing must share the effective projection"
        )
        return canvas
    end
    function h.noAction()
        h.hoverAt(800, 400)
        assert(h.request(1).entryCount == 1, "an unsupported or uncalibrated map must withhold selection")
        local canvas = h.plugin.overlay.categoryID
            and h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID)
        assert(not canvas or canvas.hidden, "an unavailable projection must not display an overlay")
    end
    function h.traceHas(phase, mode)
        for line in h.plugin:GetDiagnostic(false, true):gmatch("[^\n]+") do
            if line:find("phase=" .. phase, 1, true) and line:find("mode=" .. mode, 1, true) then
                return true
            end
        end
        return false
    end

    return h
end
return Actions

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
do
    h.root.visibleGlobal, h.root.width = true, 800
    h.components[h.pinID], h.components[h.zoomID] = h.pinLayer, h.zoomLabel
    local landmark = h.component(ui.ComponentType.LABEL, 42, -1, 200, 200, 40, 20)
    landmark.content = "Bank"
    h.root.IterateDynamicComponents = function(_, callback) callback(landmark) end
    local chosen
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function(owner, combinedID)
        assert(
            combinedID == h.rootID
                or combinedID == h.componentIDs.WORLDMAP_V2_UI__WORLDMAP_OVERLAY
                or combinedID == h.componentIDs.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
                or chosen == "mapDiagnosticComponents",
            "disabled native controls must not be queried"
        )
        return originalGetComponent(owner, combinedID)
    end
    local originalGetInterface = ui.Interfaces.GetInterface
    ui.Interfaces.GetInterface = function(owner, interfaceID)
        assert(chosen == "mapDiagnosticComponents", "disabled interface enumeration must not run")
        return originalGetInterface(owner, interfaceID)
    end
    h.pinLayer.IterateDynamicComponents = function(_, callback)
        assert(chosen == "mapDiagnosticComponents", "landmark-only must not scan pin decorations")
        callback(h.pin)
    end
    local originalClientFromID, originalPlayerFromID = var.VarClient.FromID, var.VarPlayer.FromID
    var.VarClient.FromID = function(variableID)
        assert(chosen == "mapDiagnosticVariables", "disabled client variables must not be read")
        return originalClientFromID(variableID)
    end
    var.VarPlayer.FromID = function(variableID)
        assert(chosen == "mapDiagnosticVariables", "disabled player variables must not be read")
        return originalPlayerFromID(variableID)
    end
    local originalPlayerAvailable, originalMousePosition = Player.IsAvailable, Mouse.GetPosition
    Player.IsAvailable = function()
        assert(chosen == "mapDiagnosticProjection", "disabled player projection must not be read")
        return originalPlayerAvailable()
    end
    Mouse.GetPosition = function()
        assert(chosen == "mapDiagnosticProjection", "disabled mouse projection must not be read")
        return originalMousePosition()
    end
    local guardedMenu = setmetatable({ entryCount = h.menu.entryCount }, {
        __index = function(_, key)
            assert(key == "entries" and chosen == "mapDiagnosticMenu", "disabled menu entries must not be accessed")
            return h.menu.entries
        end,
    })
    local filteredCaptures, selectorCalls = 0, {}
    local function onCapture() filteredCaptures = filteredCaptures + 1 end
    local defaults = h.Inspector.new(
        onCapture,
        function() error("map should remain open") end,
        function() error("default landmark-only capture must not query selector diagnostics") end
    )
    defaults:Arm()
    h.logs = {}
    h.listener({ miniMenu = guardedMenu })
    assert(
        filteredCaptures == 1
            and #h.logs > 2
            and h.contains("landmark-candidate parent=1465:1:0:-1")
            and h.contains("landmark-summary roots=1")
            and h.contains("BEGIN capture=1")
            and h.contains("END; Ctrl+Shift+F8")
            and not h.contains("target WORLDMAP_V2_UI__")
            and not h.contains("entry[")
            and not h.contains("selector "),
        "schema defaults must emit landmarks only while retaining capture markers"
    )
    defaults:Destroy()

    local filtered = h.Inspector.new(
        onCapture,
        function() error("map should remain open") end,
        function(includeStatus, includeTrace)
            selectorCalls[#selectorCalls + 1] = { includeStatus, includeTrace }
            return (includeStatus and "menuEvents=2 mapMenuEvents=1 hoverEvents=3\nprojection=approximate" or "")
                .. (includeTrace and "trace phase=hold errorUI=(3.000,3.000)" or "")
        end,
        function(key) return key == chosen end
    )
    filtered:Arm()
    local categories = {
        { "mapDiagnosticLandmarks", "landmark-summary roots=1" },
        { "mapDiagnosticComponents", "loaded map interface id=1465" },
        { "mapDiagnosticVariables", "var VarClient.WORLDMAP_FOCUS" },
        { "mapDiagnosticMenu", "entry[1] source=" },
        { "mapDiagnosticProjection", "player level=0" },
        { "mapDiagnosticTrace", "selector trace phase=hold" },
    }
    for index, category in ipairs(categories) do
        chosen = category[1]
        h.logs = {}
        if chosen == "mapDiagnosticMenu" then
            h.listener({ miniMenu = guardedMenu })
        else
            h.keyListener(h.captureKey)
        end
        assert(
            filtered.mode.captureIndex == index
                and filteredCaptures == index + 1
                and h.contains(category[2])
                and h.contains("BEGIN capture=" .. index)
                and h.contains("END; Ctrl+Shift+F8"),
            "each setting must independently enable its collector on the next capture"
        )
        assert(
            h.contains("landmark-summary") == (chosen == "mapDiagnosticLandmarks")
                and h.contains("loaded map interface") == (chosen == "mapDiagnosticComponents")
                and h.contains("var VarClient.") == (chosen == "mapDiagnosticVariables")
                and h.contains("entry[1]") == (chosen == "mapDiagnosticMenu")
                and h.contains("player level=") == (chosen == "mapDiagnosticProjection")
                and h.contains("selector menuEvents=") == (chosen == "mapDiagnosticProjection")
                and h.contains("selector projection=") == (chosen == "mapDiagnosticProjection")
                and h.contains("selector trace phase=") == (chosen == "mapDiagnosticTrace"),
            "disabled categories must not leak into another category's capture"
        )
    end
    assert(
        #selectorCalls == 2
            and selectorCalls[1][1]
            and not selectorCalls[1][2]
            and not selectorCalls[2][1]
            and selectorCalls[2][2],
        "projection and trace request their selector sections independently"
    )
    chosen = nil
    h.logs = {}
    local priorLookups = h.lookups
    h.listener({ miniMenu = guardedMenu })
    assert(
        #h.logs == 2
            and h.contains("BEGIN capture=7 trigger=MiniMenuOpened entries=2")
            and h.contains("END; Ctrl+Shift+F8")
            and filteredCaptures == 8
            and #selectorCalls == 2
            and h.lookups - priorLookups == 2,
        "all-off menu capture must retain only markers without querying disabled collectors"
    )
    h.logs = {}
    priorLookups = h.lookups
    h.keyListener(h.captureKey)
    assert(
        #h.logs == 2
            and h.contains("BEGIN capture=8 trigger=Ctrl+Shift+F8 entries=unavailable")
            and filteredCaptures == 9
            and h.lookups - priorLookups == 2,
        "all-off keyboard capture must retain its counter without re-arming"
    )
    local count = #h.logs
    h.logicListener()
    assert(#h.logs == count and filtered.mode, "idle map ticks must not emit filtered captures")
    filtered:Destroy()
end

print("world map filters tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path

local listener
local keyListener
local logicListener
local logs = {}
local captures = {}
local lookups = 0
log = function(line) logs[#logs + 1] = line end
Event = {
    MiniMenuOpened = {
        Subscribe = function(_, callback) listener = callback end,
        Unsubscribe = function() listener = nil end,
    },
    KeyDown = {
        Subscribe = function(_, callback) keyListener = callback end,
        Unsubscribe = function() keyListener = nil end,
    },
    Logic = {
        Subscribe = function(_, callback) logicListener = callback end,
        Unsubscribe = function() logicListener = nil end,
    },
}
GameKey = { F8 = 8 }
ModifierKey = { CONTROL = 2, SHIFT = 1 }

local focus = {
    configName = "WORLDMAP_FOCUS", valueType = 22,
    value = { level = -1, x = 0, z = 0, ToPacked = function() return -268435456 end },
}
local zoom = { value = 100, valueType = 0 }
local player = { level = 0, x = 3200, z = 3201,
    ToPacked = function(self) return (self.level << 28) | (self.x << 14) | self.z end }
local arrowCoordinate = {
    valueType = 22,
    value = { level = 0, x = 3208, z = 3212,
        ToPacked = function(self) return (self.x << 14) | self.z end },
}
Player = {
    IsAvailable = function() return true end,
    GetEntity = function() return { coordGrid = player } end,
}
Mouse = { GetPosition = function() return { x = 500, y = 300 } end }

local rootID = (1465 << 16) | 1
local pinID = (1465 << 16) | 4
local zoomID = (1465 << 16) | 2
local windowID = (1465 << 16) | 5
local universeID = (1465 << 16) | 100
local componentIDs = {
    WORLDMAP_V2__GAME_WORLD = rootID,
    WORLDMAP_V2_UI__MAINWIN = windowID,
    WORLDMAP_V2_UI__YOU_ARE_HERE = pinID,
    WORLDMAP_V2_UI__ZOOM_LEVEL = zoomID,
    WORLDMAP_V2_UI__MAPNAME = (1465 << 16) | 6,
    WORLDMAP_V2_UI__ARROW_WAYPOINT = (1465 << 16) | 7,
    WORLDMAP_V2_UI__WORLDMAP_OVERLAY = (1465 << 16) | 8,
    WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER = (1465 << 16) | 9,
    WORLDMAP_V2_UI__UNIVERSE = universeID,
}
local componentNames = {}
for name, combinedID in pairs(componentIDs) do componentNames[combinedID] = name end
id = {
    VarClient = { [10] = "WORLDMAP_FOCUS", [11] = "worldmap_zoom", [12] = "UNRELATED_VAR",
        [13] = "WORLDMAP_ARROW0_COORD" },
    VarPlayer = { [20] = "worldmap_player_coord" },
    Interface = { [1465] = "FULLSCREEN_MAP", [1466] = "WORLDMAP_UNLOADED", [999] = "INVENTORY" },
    Component = setmetatable(componentIDs, { __pairs = function() return next, componentNames, nil end }),
}
var = {
    VarClient = {
        WORLDMAP_FOCUS = focus,
        FromID = function(variableID)
            if variableID == 10 then return focus end
            if variableID == 13 then return arrowCoordinate end
            assert(variableID == 11, "inspection must not read unrelated variables")
            return zoom
        end,
    },
    VarPlayer = { FromID = function() return { value = player, valueType = 22 } end },
}
ui = { ComponentType = {
    LAYER = 1, PANEL = 2, GRID = 3, PAGED_LAYER = 4, PAGED_CAROUSEL = 5, GROUP_BOX = 6,
    SPRITE = 7, LABEL = 8, RECTANGLE = 9,
} }
local function component(kind, staticID, dynamicID, x, y, width, height)
    local result = {
        type = kind, interfaceID = 1465, staticID = staticID, categoryID = 0,
        dynamicID = dynamicID, xyGlobal = { x = x, y = y }, width = width, height = height,
        visibleGlobal = true,
    }
    if kind >= ui.ComponentType.LAYER and kind <= ui.ComponentType.GROUP_BOX then
        result.scrollable = false
        result.scrollX, result.scrollY = 0, 0
        result.scrollWidth, result.scrollHeight = width, height
    else
        setmetatable(result, { __index = function(_, key)
            assert(key:sub(1, 6) ~= "scroll", "non-collection components have no scroll properties")
        end })
    end
    return result
end
local pin = component(ui.ComponentType.SPRITE, 4, 2, 410, 250, 32, 32)
pin.spriteID = 750
local zoomLabel = component(ui.ComponentType.LABEL, 2, -1, 300, 100, 50, 20)
zoomLabel.content = "100%"
local hidden = component(ui.ComponentType.SPRITE, 3, -1, 0, 0, 1, 1)
hidden.visibleGlobal = false
local root = component(ui.ComponentType.LAYER, 1, -1, 100, 100, 800, 600)
root.visibleGlobal = false
root.IterateStaticComponents = function() end
root.IterateDynamicComponents = function() end
root.scrollable = true
root.scrollX, root.scrollY = 120.5, 256.25
root.scrollWidth, root.scrollHeight = 6400, 4800
local pinLayer = component(ui.ComponentType.LAYER, 4, -1, 100, 100, 800, 600)
pinLayer.IterateStaticComponents = function(_, callback) callback(hidden) end
pinLayer.IterateDynamicComponents = function(_, callback) callback(pin) end
local noiseVisits = 0
local crowdedWindow = component(ui.ComponentType.LAYER, 5, -1, 0, 0, 800, 600)
crowdedWindow.IterateStaticComponents = function() end
crowdedWindow.IterateDynamicComponents = function(_, callback)
    for index = 1, 300 do
        noiseVisits = noiseVisits + 1
        if callback(component(ui.ComponentType.RECTANGLE, 5, index, 1, 436, 0, 0)) then break end
    end
end
local components = { [rootID] = root, [pinID] = pinLayer, [zoomID] = zoomLabel, [windowID] = crowdedWindow }
local waypointID = componentIDs.WORLDMAP_V2_UI__ARROW_WAYPOINT
local waypointLayer = component(ui.ComponentType.LAYER, 7, -1, 300, 180, 32, 32)
local waypoint = component(ui.ComponentType.SPRITE, 7, 0, 300, 180, 32, 32)
waypoint.spriteID = 751
waypointLayer.IterateStaticComponents = function() end
waypointLayer.IterateDynamicComponents = function(_, callback) callback(waypoint) end
components[waypointID] = waypointLayer
ui.Interfaces = {
    GetComponent = function(_, combinedID)
        lookups = lookups + 1
        assert(combinedID ~= universeID, "inspection must not dump the whole map legend/tree")
        return components[combinedID]
    end,
    GetInterface = function(_, interfaceID)
        assert(interfaceID ~= 999, "inspection must not query unrelated interfaces")
        if interfaceID == 1465 then return {} end
    end,
}

local menu = {
    entryCount = 2,
    entries = {
        {
            actionEntryType = 9, actionType = 1008, verbText = "Set destination", subjectText = "Bank",
            extraText = "", subjectHash = 123456789, fullText = "Set destination Bank",
            mapElementData = { mapElementID = 42, categoryID = 3 },
        },
        {
            actionEntryType = 1, actionType = 57, verbText = "Select", subjectText = "Map",
            extraText = "", subjectHash = 9, fullText = "Select Map",
            componentData = { opIndex = 1, component = root },
            groundData = { coordGridX = 3205, coordGridZ = 3210, fromMiniMap = false },
        },
    },
    Add = function() error("inspection must never modify the menu") end,
    Swap = function() error("inspection must never reorder the menu") end,
}
local event = { miniMenu = menu }
local Inspector = require("src/world_map_inspector")
local stopped = 0
local filters = {}
for _, filter in ipairs(require("src/world_map_diagnostic_filters")) do filters[filter.key] = true end
local inspector = Inspector.new(function(index)
    captures[#captures + 1] = index
end, function() stopped = stopped + 1 end, function(includeStatus, includeTrace)
    assert(includeStatus and includeTrace, "full fixture requests status and trace")
    return "projection=approximate\ntrace phase=hold errorUI=(3.000,3.000)\ntrace phase=anchor errorUI=(6.000,4.000)"
end, function(key) return filters[key] end)
local captureKey = { gameKey = GameKey.F8, modifiers = 3, isRepeat = false }
local function contains(text)
    for _, line in ipairs(logs) do
        if line:find(text, 1, true) then return true end
    end
    return false
end

listener(event)
keyListener(captureKey)
logicListener()
assert(#logs == 0 and lookups == 0, "inspection must be inactive until explicitly armed")
inspector:Arm()
listener(event)
keyListener(captureKey)
logicListener()
assert(#logs == 0 and inspector.active and stopped == 0,
    "waiting for the map must neither capture nor end the inspection session")
root.visibleGlobal = true
root.width = 0
keyListener(captureKey)
logicListener()
assert(#logs == 0 and inspector.active, "a zero-sized map shell is not a settled viewport")
root.width = 800
logicListener()
assert(#logs == 0, "opening the map must not automatically capture transient geometry")
keyListener({ gameKey = GameKey.F8, modifiers = 0, isRepeat = false })
keyListener({ gameKey = 7, modifiers = 3, isRepeat = false })
keyListener({ gameKey = GameKey.F8, modifiers = 7, isRepeat = false })
assert(#logs == 0, "ordinary game keybindings must not trigger debug captures")
listener(event)
assert(#captures == 1 and captures[1] == 1 and inspector.active)
assert(contains("capture=1 trigger=MiniMenuOpened"))
assert(contains("hash=123456789") and contains("map element=42 category=3"),
    "capture must preserve the native entry payload, without inventing target coordinates")
assert(contains("ground x=3205 z=3210 minimap=false") and contains("op=1 interface=1465"))
assert(contains("player level=0 x=3200 z=3201") and contains("mouse pixels=(500,300)"))
assert(contains("worldmap_zoom id=11 type=0 value=100") and contains("worldmap_player_coord"))
assert(contains("sprite=750") and contains("uiXY=(410,250) size=(32,32)"),
    "dynamic pin geometry must be recorded in UI units for projection investigation")
assert(contains('text="100%"') and contains("mapOpen=true"))
assert(contains("target WORLDMAP_V2_UI__YOU_ARE_HERE visible=true")
    and contains("target WORLDMAP_V2_UI__ZOOM_LEVEL visible=true"),
    "pin and zoom geometry must be recorded despite more than 256 legend descendants")
assert(contains("scrollable=true scrollXY=(120.5,256.25) scrollSize=(6400,4800)"),
    "native map scroll offsets must retain fractional UI units and full content dimensions")
assert(contains("scrollable=false scrollXY=(0,0) scrollSize=(800,600)"),
    "non-scrollable map layers must report their native zero offsets, not omit them")
assert(contains("var VarClient.WORLDMAP_ARROW0_COORD id=13 type=22 value=level=0 x=3208 z=3212")
    and contains("target-child WORLDMAP_V2_UI__ARROW_WAYPOINT interface=1465 static=7")
    and contains("uiXY=(300,180) size=(32,32) sprite=751"),
    "native arrow coordinates and waypoint sprite geometry must survive unrelated descendant limits")
assert(noiseVisits < 256 and not contains("size=(0,0)"),
    "zero-size legend descendants must not flood the log or consume unbounded work")
assert(contains("loaded map interface id=1465 name=FULLSCREEN_MAP") and not contains("WORLDMAP_UNLOADED"))
local firstChild, pinSummary, zoomSummary, waypointSummary
for index, line in ipairs(logs) do
    if not firstChild and line:find("target-child ", 1, true) then firstChild = index end
    if line:find("target WORLDMAP_V2_UI__YOU_ARE_HERE ", 1, true) then pinSummary = index end
    if line:find("target WORLDMAP_V2_UI__ZOOM_LEVEL ", 1, true) then zoomSummary = index end
    if line:find("target WORLDMAP_V2_UI__ARROW_WAYPOINT ", 1, true) then waypointSummary = index end
end
assert(pinSummary < firstChild and zoomSummary < firstChild and waypointSummary < firstChild,
    "all anchor summaries must precede descendant samples")
assert(not contains("static=3"), "hidden components must not be reported as usable map anchors")
assert(contains("END; Ctrl+Shift+F8"))
local measurementLines = 0
for _, line in ipairs(logs) do
    assert(not line:find("\n", 1, true), "each diagnostic observation must remain a separate console message")
    if line:find("[ShortestPath map inspect] selector trace ", 1, true) then
        measurementLines = measurementLines + 1
    end
end
assert(measurementLines == 2, "multiline calibration measurements must each retain the capture prefix")
local count = #logs
logicListener()
assert(#logs == count and #captures == 1, "idle map ticks must not flood the console")
assert(menu.entryCount == 2 and #menu.entries == 2 and menu.entries[1].subjectHash == 123456789)

-- Capture again without closing the map or re-arming, after pan/zoom changes.
logs = {}
pin.xyGlobal = { x = 250, y = 170 }
zoom.value = 200
zoomLabel.content = "200%"
root.scrollX, root.scrollY = 272.25, 512.5
root.scrollWidth, root.scrollHeight = 9600, 7200
waypoint.xyGlobal = { x = 520, y = 240 }
keyListener(captureKey)
assert(#captures == 2 and captures[2] == 2 and contains("uiXY=(250,170)") and contains("value=200"))
assert(contains("capture=2 trigger=Ctrl+Shift+F8") and contains("entries=unavailable"))
assert(not contains("uiXY=(410,250)"), "a later capture must not reuse stale pin geometry")
assert(contains("scrollable=true scrollXY=(272.25,512.5) scrollSize=(9600,7200)")
    and not contains("scrollXY=(120.5,256.25)"),
    "each capture must read current scroll offsets and zoomed content dimensions")
assert(contains("uiXY=(520,240) size=(32,32) sprite=751")
    and not contains("uiXY=(300,180) size=(32,32) sprite=751"),
    "waypoint anchors must refresh with native pan and zoom geometry")

count = #logs
keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
logicListener()
assert(#logs == count and #captures == 2, "holding the shortcut must not emit repeated snapshots")

root.visibleGlobal = false
logicListener()
assert(not inspector.active and stopped == 1, "closing the map must end inspection")
logicListener()
assert(stopped == 1, "a closed session must not repeatedly notify the UI")
root.visibleGlobal = true
logicListener()
keyListener(captureKey)
assert(#captures == 2, "reopening the map must not silently restart inspection")

pinLayer.visibleGlobal = false
components[zoomID] = nil
logs = {}
inspector:Arm()
keyListener(captureKey)
assert(#captures == 3 and captures[3] == 1
    and contains("target WORLDMAP_V2_UI__YOU_ARE_HERE visible=false")
    and contains("target WORLDMAP_V2_UI__ZOOM_LEVEL unloaded") and not contains("sprite=750"),
    "hidden and unloaded controls must not be presented as usable screen anchors")
assert(contains("uiXY=(520,240) size=(32,32) sprite=751")
    and contains("scrollXY=(272.25,512.5)"),
    "waypoint and scroll observations must remain available when the player pin is hidden")

do
    local overlayID = componentIDs.WORLDMAP_V2_UI__WORLDMAP_OVERLAY
    local viewportID = componentIDs.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
    local function collection(staticID, children, width, height)
        local layer = component(ui.ComponentType.LAYER, staticID, -1, 100, 100,
            width or 800, height or 600)
        layer.IterateStaticComponents = function(_, callback)
            for _, child in ipairs(children) do if callback(child) then break end end
        end
        layer.IterateDynamicComponents = function() end
        return layer
    end
    local bank = component(ui.ComponentType.LABEL, 20, 0, 260, 210, 80, 20)
    bank.content = "Bank"
    local shop = component(ui.ComponentType.SPRITE, 21, 0, 420, 230, 24, 24)
    shop.spriteID = 752
    local wrappedIcon = component(ui.ComponentType.SPRITE, 22, 0, 500, 300, 24, 24)
    wrappedIcon.spriteID = 753
    local offscreen = component(ui.ComponentType.SPRITE, 23, 0, 950, 210, 24, 24)
    offscreen.spriteID = 754
    local blank = component(ui.ComponentType.LABEL, 24, 0, 260, 210, 80, 20)
    blank.content = ""
    local hiddenBranch = collection(25, {})
    hiddenBranch.visibleGlobal = false
    hiddenBranch.IterateStaticComponents = function() error("hidden landmark branch must not be traversed") end
    local zeroWrapper = collection(26, { wrappedIcon }, 0, 0)
    local nested = collection(27, { shop })
    local viewportLayer = collection(9, { bank })
    local overlayChildren = {
        pinLayer, crowdedWindow, waypointLayer, nested, bank,
        hiddenBranch, setmetatable({}, { __index = bank }), offscreen, blank, zeroWrapper,
    }
    local overlayLayer = collection(8, overlayChildren)
    nested.IterateDynamicComponents = function(_, callback) callback(overlayLayer) end
    components[overlayID], components[viewportID] = overlayLayer, viewportLayer
    local pinScans = 0
    pinLayer.visibleGlobal = true
    pinLayer.IterateDynamicComponents = function(_, callback)
        pinScans = pinScans + 1
        callback(pin)
    end
    logs = {}
    keyListener(captureKey)
    local landmarkCount = 0
    for _, line in ipairs(logs) do
        if line:find("landmark-candidate ", 1, true) then
            landmarkCount = landmarkCount + 1
            assert(not line:find("sprite=750", 1, true)
                and not line:find("sprite=751", 1, true)
                and not line:find("sprite=754", 1, true)
                and not line:find('text=""', 1, true),
                "landmark candidates must exclude player/waypoint decorations, offscreen icons and empty labels")
        end
    end
    assert(landmarkCount == 3 and contains('landmark-candidate parent=1465:8:0:-1 interface=1465 static=20')
        and contains('text="Bank"') and contains("sprite=752") and contains("sprite=753"),
        "targeted scanning must find visible labels and nested sprites, including through zero-sized containers")
    assert(contains("roots=3") and contains("candidates=3 skippedSubtrees=3 limit=none"),
        "overlapping roots, duplicate wrappers and cyclic references must not repeat landmark candidates")
    assert(pinScans == 1 and noiseVisits == 0,
        "the targeted pass must skip whole player-pin and legend subtrees while retaining the dedicated pin capture")

    bank.xyGlobal.x, shop.xyGlobal.x = 280, 440
    pinLayer.visibleGlobal = false
    logs = {}
    keyListener(captureKey)
    assert(contains("uiXY=(280,210) size=(80,20)")
        and contains("uiXY=(440,230) size=(24,24) sprite=752")
        and not contains("uiXY=(260,210) size=(80,20)"),
        "landmark geometry must be read afresh even when the player pin is unavailable")

    viewportLayer.visibleGlobal = false
    viewportLayer.width = 0
    logs = {}
    keyListener(captureKey)
    assert(contains('text="Bank"') and contains("sprite=752") and contains("candidates=3"),
        "a hidden or rebuilding hover layer must not discard candidates in the visible map canvas")
    viewportLayer.visibleGlobal, viewportLayer.width = true, 800

    local deep = collection(200, {})
    for index = 1, 300 do deep = collection(200 + index, { deep }) end
    overlayChildren[1] = deep
    logs = {}
    keyListener(captureKey)
    assert(contains('text="Bank"') and contains("sprite=752")
        and contains("visited=256") and contains("limit=visits"),
        "breadth-first scanning must reach shallow landmarks before a deep branch consumes the bounded visit budget")

    local hiddenVisits = 0
    root.IterateDynamicComponents = function(_, callback)
        for index = 1, 1000 do
            hiddenVisits = hiddenVisits + 1
            if callback(hiddenBranch) then break end
        end
    end
    logs = {}
    keyListener(captureKey)
    assert(hiddenVisits == 256 and contains("visited=256 candidates=0")
        and contains("limit=visits"),
        "hidden components must consume the work budget without being mistaken for an exhaustive empty scan")

    root.IterateDynamicComponents = function(_, callback)
        for index = 1, 1000 do
            local label = component(ui.ComponentType.LABEL, 600, index, 200, 200, 40, 20)
            label.content = "Facility " .. index
            if callback(label) then break end
        end
    end
    logs = {}
    keyListener(captureKey)
    assert(contains('text="Facility 32"') and not contains('text="Facility 33"')
        and contains("candidates=32") and contains("limit=candidates"),
        "a landmark-heavy view must stop at the candidate output budget")

    root.IterateDynamicComponents = function() end
    components[overlayID], components[viewportID] = nil, nil
    logs = {}
    keyListener(captureKey)
    assert(contains("landmark-summary roots=1 visited=0 candidates=0 skippedSubtrees=0 limit=none"),
        "an empty native map canvas must be distinguishable from a scan stopped at its limit")
end

inspector:Arm()
local staleListener = listener
local staleKeyListener, staleLogicListener = keyListener, logicListener
inspector:Destroy()
assert(listener == nil and keyListener == nil and logicListener == nil and not inspector.active)
logs = {}
staleListener(event)
staleKeyListener(captureKey)
staleLogicListener()
assert(stopped == 1, "shutdown must not send UI updates for a destroyed session")
assert(#logs == 0, "a callback retained during shutdown must not emit another capture")

do
    root.visibleGlobal, root.width = true, 800
    components[pinID], components[zoomID] = pinLayer, zoomLabel
    local landmark = component(ui.ComponentType.LABEL, 42, -1, 200, 200, 40, 20)
    landmark.content = "Bank"
    root.IterateDynamicComponents = function(_, callback) callback(landmark) end
    local chosen
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function(owner, combinedID)
        assert(combinedID == rootID
            or combinedID == componentIDs.WORLDMAP_V2_UI__WORLDMAP_OVERLAY
            or combinedID == componentIDs.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
            or chosen == "mapDiagnosticComponents",
            "disabled native controls must not be queried")
        return originalGetComponent(owner, combinedID)
    end
    local originalGetInterface = ui.Interfaces.GetInterface
    ui.Interfaces.GetInterface = function(owner, interfaceID)
        assert(chosen == "mapDiagnosticComponents", "disabled interface enumeration must not run")
        return originalGetInterface(owner, interfaceID)
    end
    pinLayer.IterateDynamicComponents = function(_, callback)
        assert(chosen == "mapDiagnosticComponents", "landmark-only must not scan pin decorations")
        callback(pin)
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
    local guardedMenu = setmetatable({ entryCount = menu.entryCount }, {
        __index = function(_, key)
            assert(key == "entries" and chosen == "mapDiagnosticMenu",
                "disabled menu entries must not be accessed")
            return menu.entries
        end,
    })
    local filteredCaptures, selectorCalls = 0, {}
    local function onCapture() filteredCaptures = filteredCaptures + 1 end
    local defaults = Inspector.new(onCapture, function() error("map should remain open") end,
        function() error("default landmark-only capture must not query selector diagnostics") end)
    defaults:Arm()
    logs = {}
    listener({ miniMenu = guardedMenu })
    assert(filteredCaptures == 1 and #logs > 2 and contains('landmark-candidate parent=1465:1:0:-1')
        and contains("landmark-summary roots=1") and contains("BEGIN capture=1")
        and contains("END; Ctrl+Shift+F8") and not contains("target WORLDMAP_V2_UI__")
        and not contains("entry[") and not contains("selector "),
        "schema defaults must emit landmarks only while retaining capture markers")
    defaults:Destroy()

    local filtered = Inspector.new(onCapture, function() error("map should remain open") end,
        function(includeStatus, includeTrace)
            selectorCalls[#selectorCalls + 1] = { includeStatus, includeTrace }
            return (includeStatus and "menuEvents=2 mapMenuEvents=1 hoverEvents=3\nprojection=approximate" or "")
                .. (includeTrace and "trace phase=hold errorUI=(3.000,3.000)" or "")
        end, function(key) return key == chosen end)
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
        logs = {}
        if chosen == "mapDiagnosticMenu" then
            listener({ miniMenu = guardedMenu })
        else
            keyListener(captureKey)
        end
        assert(filtered.captureIndex == index and filteredCaptures == index + 1
            and contains(category[2]) and contains("BEGIN capture=" .. index)
            and contains("END; Ctrl+Shift+F8"),
            "each setting must independently enable its collector on the next capture")
        assert(contains("landmark-summary") == (chosen == "mapDiagnosticLandmarks")
            and contains("loaded map interface") == (chosen == "mapDiagnosticComponents")
            and contains("var VarClient.") == (chosen == "mapDiagnosticVariables")
            and contains("entry[1]") == (chosen == "mapDiagnosticMenu")
            and contains("player level=") == (chosen == "mapDiagnosticProjection")
            and contains("selector menuEvents=") == (chosen == "mapDiagnosticProjection")
            and contains("selector projection=") == (chosen == "mapDiagnosticProjection")
            and contains("selector trace phase=") == (chosen == "mapDiagnosticTrace"),
            "disabled categories must not leak into another category's capture")
    end
    assert(#selectorCalls == 2 and selectorCalls[1][1] and not selectorCalls[1][2]
        and not selectorCalls[2][1] and selectorCalls[2][2],
        "projection and trace request their selector sections independently")
    chosen = nil
    logs = {}
    local priorLookups = lookups
    listener({ miniMenu = guardedMenu })
    assert(#logs == 2 and contains("BEGIN capture=7 trigger=MiniMenuOpened entries=2")
        and contains("END; Ctrl+Shift+F8") and filteredCaptures == 8
        and #selectorCalls == 2 and lookups - priorLookups == 2,
        "all-off menu capture must retain only markers without querying disabled collectors")
    logs = {}
    priorLookups = lookups
    keyListener(captureKey)
    assert(#logs == 2 and contains("BEGIN capture=8 trigger=Ctrl+Shift+F8 entries=unavailable")
        and filteredCaptures == 9 and lookups - priorLookups == 2,
        "all-off keyboard capture must retain its counter without re-arming")
    local count = #logs
    logicListener()
    assert(#logs == count and filtered.active, "idle map ticks must not emit filtered captures")
    filtered:Destroy()
end

do
    local scans, timedCaptures, timedStops = 0, 0, 0
    local statuses = {}
    local flash = component(ui.ComponentType.SPRITE, 31, 0, 220, 240, 16, 16)
    flash.spriteID, flash.visible, flash.alpha, flash.rgba = 1234, true, 1, 0xFFFFFFFF
    root.IterateStaticComponents = function() end
    root.IterateDynamicComponents = function(_, callback)
        scans = scans + 1
        callback(flash)
    end
    ui.Interfaces.GetComponent = function(_, combinedID)
        lookups = lookups + 1
        if combinedID == rootID then return root end
    end
    root.visibleGlobal = false
    logs = {}
    local timed = Inspector.new(function() timedCaptures = timedCaptures + 1 end,
        function() timedStops = timedStops + 1 end,
        function() error("timed tracking must not collect selector traces") end,
        function() error("timed tracking must not collect snapshot sections") end)
    local function status(message) statuses[#statuses + 1] = message end
    timed:TrackPOIs(status)
    logicListener({ logicTick = 100 })
    logicListener({ logicTick = 150 })
    keyListener(captureKey)
    assert(scans == 0 and not contains("poi-baseline"),
        "arming timed tracking and pressing the shortcut on a closed map must not take its baseline")
    root.visibleGlobal = true
    logicListener({ logicTick = 200 })
    logicListener({ logicTick = 960 })
    keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(scans == 0 and not contains("poi-baseline") and timed.poiTracker.samples == 0,
        "opening and settling the map for longer than the probe duration must still wait for an explicit baseline")
    keyListener(captureKey)
    assert(scans == 1 and contains("poi-baseline") and statuses[#statuses]:find("baseline", 1, true))
    local baselineLogs, baselineLookups = #logs, lookups
    listener(event)
    assert(#logs == baselineLogs and lookups == baselineLookups,
        "POI selection menus must not trigger full snapshots during timed tracking")
    logicListener({ logicTick = 969 })
    logicListener({ logicTick = 969 })
    assert(scans == 1, "intermediate and repeated ticks must not scan the tree")
    flash.visibleGlobal = false
    logicListener({ logicTick = 970 })
    flash.visibleGlobal = true
    logicListener({ logicTick = 980 })
    assert(#logs == baselineLogs, "flashing observations must be aggregated, not printed every sample")
    keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(timed.poiTracker, "key repeats must not end a tracking session")
    keyListener(captureKey)
    assert(not timed.poiTracker and contains("poi-change") and contains("poi-summary")
        and contains("reason=shortcut") and not contains("BEGIN capture=")
        and timedCaptures == 0 and timedStops == 0,
        "the shortcut must finish the timed diff without invoking one-shot capture callbacks")
    local finishedLookups, finishedScans, finishedLogs = lookups, scans, #logs
    logicListener({ logicTick = 990 })
    listener(event)
    keyListener(captureKey)
    assert(lookups == finishedLookups and scans == finishedScans and #logs == finishedLogs,
        "finished probes must not poll, capture, or restart silently")

    logs = {}
    timed:TrackPOIs(status)
    logicListener({ logicTick = 1000 })
    keyListener(captureKey)
    logicListener({ logicTick = 1749 })
    assert(timed.poiTracker, "the duration must be measured from the baseline, not the arming time")
    logicListener({ logicTick = 1750 })
    assert(not timed.poiTracker and contains("reason=duration"),
        "a tick reaching the deadline must finish even before the next scheduled sample")

    logs = {}
    timed:TrackPOIs(status)
    logicListener({ logicTick = 2000 })
    keyListener(captureKey)
    root.visibleGlobal = false
    logicListener({ logicTick = 2001 })
    assert(not timed.poiTracker and contains("reason=map-closed") and not contains("poi-change"),
        "closing the map must stop without treating its entire tree as removed")
    local closeLogs = #logs
    root.visibleGlobal = true
    logicListener({ logicTick = 2010 })
    assert(#logs == closeLogs, "reopening the map must not restart a completed probe")

    logs = {}
    timed:TrackPOIs(status)
    logicListener({ logicTick = 2100 })
    root.visibleGlobal = false
    logicListener({ logicTick = 2101 })
    assert(not timed.poiTracker and contains("reason=map-closed") and contains("samples=0")
        and not contains("poi-baseline"),
        "closing the settled map while awaiting the baseline must cancel the pending probe")
    root.visibleGlobal = true

    logs = {}
    timed:TrackPOIs(status)
    logicListener({ logicTick = 3000 })
    keyListener(captureKey)
    flash.xyGlobal.x = 280
    logicListener({ logicTick = 3010 })
    timed:TrackPOIs(status)
    assert(contains("reason=restarted"), "restarting must finish the old session before discarding its changes")
    logs = {}
    logicListener({ logicTick = 3020 })
    assert(timed.poiTracker.samples == 0 and not contains("poi-baseline"),
        "restarting a probe must wait for another explicit baseline")
    keyListener(captureKey)
    keyListener(captureKey)
    assert(contains("changed=0") and not contains("poi-change"),
        "a restarted probe must use a new baseline, not changes from the previous session")

    logs = {}
    root.IterateDynamicComponents = function(_, callback)
        for _ = 1, 3000 do if callback(flash) then break end end
    end
    timed:TrackPOIs(status)
    logicListener({ logicTick = 4000 })
    assert(timed.poiTracker and not contains("poi-baseline"),
        "even a crowded native tree must not be scanned before the baseline shortcut")
    keyListener(captureKey)
    assert(not timed.poiTracker and contains("limit=visits"),
        "a scan budget failure must stop the timed session and report incomplete coverage")

    root.IterateDynamicComponents = function(_, callback)
        scans = scans + 1
        callback(flash)
    end
    timed:TrackPOIs(status)
    keyListener(captureKey)
    local beforeClockScans = scans
    assert(timed.poiTracker.samples == 1, "the baseline shortcut must also work before the first logic callback")
    logicListener({ logicTick = 100000 })
    assert(timed.poiTracker and scans == beforeClockScans,
        "the first client tick after an immediate baseline must anchor the clock, not expire the session")
    logicListener({ logicTick = 100010 })
    assert(scans == beforeClockScans + 1, "sampling must begin at the normal interval after clock anchoring")
    keyListener(captureKey)
    timed:TrackPOIs(status)
    timed:Arm()
    assert(timed.active and not timed.poiTracker and contains("reason=snapshot-mode"),
        "arming ordinary inspection must stop the timed mode")
    timed:TrackPOIs(status)
    logicListener()
    keyListener(captureKey)
    local retainedKey, retainedLogic, retainedMenu = keyListener, logicListener, listener
    local statusCount = #statuses
    timed:Destroy()
    logs = {}
    local shutdownLookups = lookups
    retainedKey(captureKey)
    retainedLogic({ logicTick = 5000 })
    retainedMenu(event)
    assert(#logs == 0 and lookups == shutdownLookups and #statuses == statusCount and not timed.poiTracker,
        "shutdown and retained callbacks must neither poll nor log nor notify a destroyed UI")
end

do
    local treeScans, statuses = 0, {}
    local store = component(ui.ComponentType.SPRITE, 41, 0, 260, 250, 16, 16)
    store.spriteID, store.visible, store.alpha, store.rgba = 22360, true, 1, 0xFFFFFFFF
    local pub = component(ui.ComponentType.SPRITE, 42, 0, 300, 250, 16, 16)
    pub.spriteID, pub.visible, pub.visibleGlobal = 22395, false, false
    pub.alpha, pub.rgba = 1, 0xFFFFFFFF
    local other = component(ui.ComponentType.SPRITE, 43, 0, 320, 250, 16, 16)
    other.spriteID = 22446
    local legendIcon = component(ui.ComponentType.SPRITE, 44, 0, 30, 250, 16, 16)
    legendIcon.spriteID = 22360
    local legend = component(ui.ComponentType.LAYER, 5, -1, 0, 0, 100, 600)
    legend.IterateStaticComponents = function() end
    legend.IterateDynamicComponents = function(_, callback)
        treeScans = treeScans + 1
        callback(legendIcon)
    end
    root.IterateStaticComponents = function() end
    root.IterateDynamicComponents = function(_, callback)
        treeScans = treeScans + 1
        for _, child in ipairs({ store, pub, other }) do if callback(child) then break end end
    end
    ui.Interfaces.GetComponent = function(_, combinedID)
        lookups = lookups + 1
        if combinedID == rootID then return root end
        if combinedID == windowID then return legend end
    end
    root.visibleGlobal = false
    logs = {}
    local query = Inspector.new(function() error("sprite queries must not capture snapshots") end,
        function() error("sprite queries must not stop ordinary inspection") end,
        function() error("sprite queries must not collect selector traces") end,
        function() error("sprite queries must bypass snapshot filters") end)
    local function status(message) statuses[#statuses + 1] = message end
    query:FindPOISprites(status)
    logicListener({ logicTick = 100 })
    keyListener(captureKey)
    assert(query.spriteQuery and treeScans == 0 and #logs == 0,
        "sprite queries must wait for an open map and explicit shortcut without traversing while closed")
    root.visibleGlobal = true
    logicListener({ logicTick = 900 })
    keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    assert(treeScans == 0 and #logs == 0,
        "opening the settled map and key repeats must not automatically query sprites")
    keyListener(captureKey)
    assert(contains("poi-sprite-match") and contains("name=GENERAL_STORE") and contains("name=PUB")
        and contains("xy=(260,250)") and contains("scope=outside-map") and contains("visibleGlobal=false")
        and not contains("sprite=22446") and not contains("BEGIN capture=")
        and statuses[#statuses]:find("2 map-area, 1 outside-map", 1, true),
        "direct queries must report unchanged supplied sprites, including hidden and legend matches")
    local firstScans = treeScans
    logs = {}
    logicListener({ logicTick = 950 })
    listener(event)
    assert(treeScans == firstScans and #logs == 0,
        "armed sprite mode must not periodically query or emit normal menu captures")
    keyListener(captureKey)
    assert(contains("name=GENERAL_STORE") and contains("xy=(260,250)") and treeScans > firstScans,
        "a repeated query must report unchanged matches again rather than only differences")
    logs = {}
    store.xyGlobal.x = 330
    keyListener(captureKey)
    assert(contains("xy=(330,250)") and not contains("xy=(260,250)"),
        "panning and re-querying must obtain current native positions")

    query:TrackPOIs(status)
    assert(query.poiTracker and not query.spriteQuery,
        "starting timed tracking must leave direct sprite-query mode")
    query:FindPOISprites(status)
    assert(query.spriteQuery and not query.poiTracker,
        "starting sprite queries must finish and release timed tracking")
    query:Arm()
    assert(query.active and not query.spriteQuery,
        "starting ordinary inspection must leave direct sprite-query mode")

    query:FindPOISprites(status)
    logicListener({ logicTick = 1000 })
    root.visibleGlobal = false
    logicListener({ logicTick = 1001 })
    assert(not query.spriteQuery and statuses[#statuses]:find("map-closed", 1, true))
    local closedLookups, closedScans = lookups, treeScans
    logicListener({ logicTick = 1010 })
    assert(lookups == closedLookups and treeScans == closedScans,
        "closing the map must completely stop sprite-query availability polling")
    root.visibleGlobal = true
    query:FindPOISprites(status)
    logicListener()
    local retainedKey, retainedLogic, retainedMenu = keyListener, logicListener, listener
    query:Destroy()
    logs = {}
    local shutdownLookups, statusCount = lookups, #statuses
    retainedKey(captureKey)
    retainedLogic()
    retainedMenu(event)
    assert(#logs == 0 and lookups == shutdownLookups and #statuses == statusCount and not query.spriteQuery,
        "shutdown and stale callbacks must discard the query without scans, logs, or status updates")
end

do
    local originalConfig = config
    local definitions = {
        [31] = { id = 31, configName = "GENERAL_STORE_ELEMENT", category = 4,
            spriteID = 22360, spriteMouseOverID = -1, text = "General store", subjectText = "Shop",
            isMultiMapElement = false },
        [32] = { id = 32, configName = "UNRELATED_ELEMENT", category = 4,
            spriteID = 22555, spriteMouseOverID = -1, text = "Other", subjectText = "Other" },
    }
    local definitionReads, statuses = 0, {}
    config = { MapElement = setmetatable({ FromID = function(elementID) return definitions[elementID] end }, {
        __pairs = function()
            definitionReads = definitionReads + 1
            return next, definitions, nil
        end,
    }) }
    root.visibleGlobal = false
    local query = Inspector.new(function() error("definitions must not capture map snapshots") end,
        function() error("definitions must not stop a map snapshot") end,
        function() error("definitions must not collect selector traces") end,
        function() error("definitions must bypass snapshot filters") end)
    local function status(message) statuses[#statuses + 1] = message end
    query:Arm()
    logs = {}
    local previousLookups = lookups
    query:FindPOIDefinitions(status)
    assert(definitionReads == 1 and lookups == previousLookups and not query.active
        and contains("poi-definition-match") and contains("GENERAL_STORE")
        and contains("22360") and contains("poi-definition-summary") and not contains("22555")
        and not contains("BEGIN capture="),
        "explicit definition lookup must report catalog matches without a map or filtered snapshot collection")
    assert(statuses[#statuses]:find("complete: 1 matching", 1, true)
        and statuses[#statuses]:find("0 complete base/_RS3 pairs, 0 reported; 0 companion definitions", 1, true)
        and statuses[#statuses]:find("coordinates are not exposed", 1, true),
        "complete status must distinguish definition and pair counts from marker placements")
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("inactive definition mode must not read native UI") end
    local logCount, statusCount = #logs, #statuses
    logicListener({ logicTick = 100 })
    listener(event)
    keyListener(captureKey)
    assert(definitionReads == 1 and #logs == logCount and #statuses == statusCount,
        "logic ticks, menu events and the snapshot shortcut must not re-query definitions")
    ui.Interfaces.GetComponent = originalGetComponent

    definitions[31].spriteID = 22555
    definitions[32].spriteMouseOverID = 22360
    logs = {}
    query:FindPOIDefinitions(status)
    assert(definitionReads == 2 and contains("UNRELATED_ELEMENT")
        and contains("GENERAL_STORE_ELEMENT") and contains("selection=name:store")
        and statuses[#statuses]:find("complete: 2 matching", 1, true),
        "name-selected definitions must survive changed artwork while hover-sprite matches refresh")
    definitions[32].spriteMouseOverID = -1
    definitions[31].configName = "UNRELATED_ELEMENT_31"
    logs = {}
    query:FindPOIDefinitions(status)
    assert(definitionReads == 3 and contains("poi-definition-summary")
        and not contains("poi-definition-match") and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "a complete zero-match query must be definitive")

    query:TrackPOIs(status)
    assert(query.poiTracker)
    query:FindPOIDefinitions(status)
    assert(not query.poiTracker and not query.spriteQuery and not query.active
        and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "definition query must finish a prior tracking session and leave no armed mode")
    query:FindPOISprites(status)
    assert(query.spriteQuery)
    query:FindPOIDefinitions(status)
    assert(not query.spriteQuery and not query.poiTracker and not query.active
        and statuses[#statuses]:find("complete: 0 matching", 1, true),
        "definition query must stop sprite mode and supersede its status")

    config.MapElement = nil
    query:FindPOIDefinitions(status)
    assert(statuses[#statuses]:find("unavailable", 1, true)
        and statuses[#statuses]:find("coordinates are not exposed", 1, true),
        "unavailable config namespace must not appear as a definitive zero")
    local definitionsHelper = require("src/world_map_element_inspector")
    local originalRun = definitionsHelper.Run
    definitionsHelper.Run = function()
        return { visited = 8192, matchedScanned = 2, matches = nil, reported = 2,
            limit = "definitions", outputLimit = "none", knownFound = 0,
            pairsFound = 1, pairsReported = 1, counterparts = 1 }
    end
    query:FindPOIDefinitions(status)
    assert(statuses[#statuses]:find("partial (definitions)", 1, true)
        and statuses[#statuses]:find("2 matches in 8192 scanned", 1, true)
        and statuses[#statuses]:find("1 complete base/_RS3 pairs observed (1 reported), 1 companion definitions", 1, true)
        and statuses[#statuses]:find("total unknown", 1, true),
        "a scan budget must report partial matches and observed pairs without claiming a total")
    definitionsHelper.Run = function()
        return { visited = 8192, matchedScanned = 0, matches = nil, reported = 0,
            limit = "definitions", outputLimit = "none", knownFound = 0,
            pairsFound = 0, pairsReported = 0, counterparts = 0 }
    end
    query:FindPOIDefinitions(status)
    assert(statuses[#statuses]:find("partial (definitions)", 1, true)
        and statuses[#statuses]:find("0 matches in 8192 scanned", 1, true)
        and statuses[#statuses]:find("total unknown", 1, true),
        "partial zero matches must not be presented as a complete zero")
    definitionsHelper.Run = function()
        return { visited = 8192, matchedScanned = 70, matches = 70, reported = 64,
            limit = "none", outputLimit = "definitions", knownFound = 0,
            pairsFound = 2, pairsReported = 1, counterparts = 1 }
    end
    query:FindPOIDefinitions(status)
    assert(statuses[#statuses]:find("complete: 70 matching", 1, true)
        and statuses[#statuses]:find("2 complete base/_RS3 pairs, 1 reported; 1 companion definitions", 1, true),
        "a bounded console output must not reduce the known complete match and pair counts")
    definitionsHelper.Run = originalRun
    config = originalConfig
    query:Destroy()
end

do
    local originalConfig = config
    local definitions = {
        [88] = { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1, spriteMouseOverID = -1 },
        [3402] = { id = 3402, configName = "THIGUI_CRAFTINGSHOPICON_rS3",
            spriteID = 22384, spriteMouseOverID = -1 },
        [90] = { id = 90, configName = "ANCIENT_RUNE_ICON", spriteID = 22384, spriteMouseOverID = -1 },
        [3900] = { id = 3900, configName = "ANCIENT_RUNE_ICON_RS3",
            spriteID = 20903, spriteMouseOverID = -1 },
    }
    for elementID = 1, 64 do
        definitions[elementID] = { id = elementID, configName = "UNPAIRED_ICON_" .. elementID,
            spriteID = 22360, spriteMouseOverID = -1 }
    end
    local scans, fromIDReads, statuses = 0, 0, {}
    config = { MapElement = setmetatable({ FromID = function(elementID)
        fromIDReads = fromIDReads + 1
        return definitions[elementID]
    end }, {
        __pairs = function()
            scans = scans + 1
            return next, definitions, nil
        end,
    }) }
    root.visibleGlobal = false
    local query = Inspector.new(function() error("definitions must not capture snapshots") end,
        function() error("definitions must not stop snapshots") end,
        function() error("definitions must not collect selector traces") end,
        function() error("definitions must bypass snapshot filters") end)
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("definition queries must not inspect map UI") end
    logs = {}
    query:FindPOIDefinitions(function(message) statuses[#statuses + 1] = message end)
    local baseIndex, rs3Index
    for index, line in ipairs(logs) do
        if line:find("poi-definition-match", 1, true) and line:find("element=88 ", 1, true) then
            baseIndex = index
            assert(line:find("sprite=-1 ", 1, true) and line:find("pair=88:3402", 1, true)
                and line:find("variant=base", 1, true))
        elseif line:find("poi-definition-match", 1, true) and line:find("element=3402 ", 1, true) then
            rs3Index = index
            assert(line:find("sprite=22384 ", 1, true) and line:find("pair=88:3402", 1, true)
                and line:find("variant=rs3", 1, true))
        end
    end
    assert(baseIndex and rs3Index == baseIndex + 1 and baseIndex < 7,
        "the old base and high-ID RS3 definition must be adjacent ahead of capped low-ID singles")
    assert(contains("element=3900 ") and contains("selection=counterpart")
        and contains("matches=68 reported=64") and contains("pairsFound=2 pairsReported=2 counterparts=1")
        and statuses[#statuses]:find("complete: 68 matching", 1, true)
        and statuses[#statuses]:find("2 complete base/_RS3 pairs, 2 reported; 1 companion definitions", 1, true),
        "complete counts must include unselected companions without splitting pairs at the output cap")
    local logCount, statusCount, configReads = #logs, #statuses, fromIDReads
    logicListener({ logicTick = 3100 })
    listener(event)
    keyListener(captureKey)
    assert(scans == 1 and fromIDReads == configReads and #logs == logCount and #statuses == statusCount,
        "subsequent logic, menu and hotkey events must not re-read configs or UI")
    definitions[3402].spriteID = 22385
    logs = {}
    query:FindPOIDefinitions(function(message) statuses[#statuses + 1] = message end)
    local refreshed
    for _, line in ipairs(logs) do
        if line:find("poi-definition-match element=3402 ", 1, true) then refreshed = line end
    end
    assert(scans == 2 and refreshed and refreshed:find("sprite=22385 ", 1, true)
        and not refreshed:find("sprite=22384 ", 1, true) and refreshed:find("pair=88:3402", 1, true),
        "each explicit query must read current pair artwork without retained config proxies")
    ui.Interfaces.GetComponent = originalGetComponent
    config = originalConfig
    query:Destroy()
end

do
    local statuses, diagnosticReads, playerReads = {}, 0, 0
    local intended, physical
    local dispatchDiagnostic = "projection=approximate zoom=75\ntrace phase=default-center mode=approximate"
    local function status(message) statuses[#statuses + 1] = message end
    local function playerTile()
        playerReads = playerReads + 1
        return intended, physical
    end
    local comparison = Inspector.new(function() error("measurement must not capture map snapshots") end,
        function() error("closing the map must not stop a targeting measurement") end,
        function(includeStatus, includeTrace)
            assert(includeStatus and includeTrace)
            diagnosticReads = diagnosticReads + 1
            return dispatchDiagnostic
        end, function() error("explicit measurement must not read snapshot filters") end)
    local originalGetComponent = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() error("measurement must not read native map UI") end
    logs = {}
    comparison:RecordDestination(setmetatable({}, {
        __index = function() error("unarmed measurements must not read selections") end,
    }))
    assert(diagnosticReads == 0)
    comparison:MeasureTargeting(status, playerTile)
    keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
    keyListener({ gameKey = GameKey.F8, modifiers = 1, isRepeat = false })
    assert(playerReads == 0 and #logs == 0)
    keyListener(captureKey)
    assert(statuses[#statuses]:find("Select a map destination first", 1, true) and playerReads == 0)
    local selected = { x = 3260, z = 3221, level = 0 }
    comparison:RecordDestination(selected)
    selected.x, selected.z = 1, 2
    dispatchDiagnostic = "projection=pin zoom=200"
    root.visibleGlobal = false
    logicListener()
    listener(event)
    keyListener(captureKey)
    assert(statuses[#statuses]:find("unavailable", 1, true) and #logs == 0,
        "missing current player data must preserve the baseline for retry")
    intended, physical = { x = 3308, z = 3233, level = 0 }, { x = 3308, z = 3233, level = 0 }
    keyListener(captureKey)
    assert(contains("selected source=(3260,3221,0) display=(3260,3221,0)")
        and contains("intended source=(3308,3233,0) display=(3308,3233,0)")
        and contains("delta source=(+48,+12,+0) display=(+48,+12) sameLevel=true")
        and contains("dispatch projection=approximate zoom=75")
        and contains("dispatch trace phase=default-center")
        and not contains("zoom=200") and diagnosticReads == 1,
        "comparison must retain the immutable pick and dispatch diagnostics, not the later map state")
    local logCount, reads = #logs, playerReads
    keyListener(captureKey)
    logicListener()
    assert(#logs == logCount and playerReads == reads,
        "a successful comparison must finish once, without polling or repeated captures")

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3504, z = 1502, level = 0 })
    intended, physical = { x = 3514, z = 1514, level = 0 }, { x = 4026, z = 2026, level = 0 }
    logs = {}
    keyListener(captureKey)
    assert(contains("selected source=(3504,1502,0) display=(4208,3294,0)")
        and contains("intended source=(3514,1514,0) display=(4218,3306,0)")
        and contains("player physical=(4026,2026,0)")
        and contains("delta source=(+10,+12,+0) display=(+10,+12)"),
        "Havenhythe comparisons must distinguish source, displayed and physical region coordinates")

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3310, z = 3220, level = 0 })
    comparison:RecordDestination({ x = 3320, z = 3230, level = 0 })
    intended = { x = 3310, z = 3220, level = 1 }
    logs = {}
    keyListener(captureKey)
    assert(contains("BEGIN selection=2") and contains("selected source=(3320,3230,0)")
        and contains("delta source=(-10,-10,+1) display=(-10,-10) sameLevel=false")
        and statuses[#statuses]:find("different levels", 1, true),
        "a replacement pick and a different plane must not be presented as a valid flat-map calibration")

    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 0, z = 0, level = 0 })
    logs = {}
    for _, bad in ipairs({
        { x = -1, z = 0, level = 0 }, { x = 12800, z = 0, level = 0 },
        { x = 0.5, z = 0, level = 0 }, { x = 0 / 0, z = 0, level = 0 },
        { x = 0, z = 0, level = -1 }, { x = 0, z = 0 }, "invalid",
    }) do
        intended = bad
        keyListener(captureKey)
        assert(#logs == 0 and statuses[#statuses]:find("unavailable", 1, true))
    end
    intended, physical = { x = 0, z = 0, level = 0 }, nil
    keyListener(captureKey)
    assert(contains("intended source=(0,0,0)") and contains("display=(+0,+0) sameLevel=true"))
    ui.Interfaces.GetComponent = originalGetComponent

    for _, cancel in ipairs({
        function() comparison:Arm() end,
        function() comparison:FindPOISprites(status) end,
        function() comparison:TrackPOIs(status) end,
    }) do
        comparison:MeasureTargeting(status, function() error("cancelled measurement must not read a player") end)
        comparison:RecordDestination({ x = 3260, z = 3221, level = 0 })
        cancel()
        logs = {}
        keyListener(captureKey)
        assert(not contains("target-compare BEGIN"), "another diagnostic must cancel the pending comparison")
    end
    comparison:MeasureTargeting(status, playerTile)
    comparison:RecordDestination({ x = 3260, z = 3221, level = 0 })
    local staleKey, staleLogic = keyListener, logicListener
    comparison:Destroy()
    local oldStatuses = #statuses
    logs = {}
    staleKey(captureKey)
    staleLogic()
    assert(#logs == 0 and #statuses == oldStatuses, "shutdown must discard pending targeting measurements")
end

print("world-map inspection tests passed")

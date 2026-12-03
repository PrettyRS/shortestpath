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
    VarClient = { [10] = "WORLDMAP_FOCUS", [11] = "worldmap_zoom", [12] = "UNRELATED_VAR" },
    VarPlayer = { [20] = "worldmap_player_coord" },
    Interface = { [1465] = "FULLSCREEN_MAP", [1466] = "WORLDMAP_UNLOADED", [999] = "INVENTORY" },
    Component = setmetatable(componentIDs, { __pairs = function() return next, componentNames, nil end }),
}
var = {
    VarClient = {
        WORLDMAP_FOCUS = focus,
        FromID = function(variableID)
            if variableID == 10 then return focus end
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
    return {
        type = kind, interfaceID = 1465, staticID = staticID, categoryID = 0,
        dynamicID = dynamicID, xyGlobal = { x = x, y = y }, width = width, height = height,
        visibleGlobal = true,
    }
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
local inspector = Inspector.new(function(index)
    captures[#captures + 1] = index
end, function() stopped = stopped + 1 end, function()
    return "projection=tracked\ntrace phase=hold errorUI=(3.000,3.000)\ntrace phase=anchor errorUI=(6.000,4.000)"
end)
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
assert(noiseVisits < 256 and not contains("size=(0,0)"),
    "zero-size legend descendants must not flood the log or consume unbounded work")
assert(contains("loaded map interface id=1465 name=FULLSCREEN_MAP") and not contains("WORLDMAP_UNLOADED"))
local firstChild, pinSummary, zoomSummary
for index, line in ipairs(logs) do
    if not firstChild and line:find("target-child ", 1, true) then firstChild = index end
    if line:find("target WORLDMAP_V2_UI__YOU_ARE_HERE ", 1, true) then pinSummary = index end
    if line:find("target WORLDMAP_V2_UI__ZOOM_LEVEL ", 1, true) then zoomSummary = index end
end
assert(pinSummary < firstChild and zoomSummary < firstChild,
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
keyListener(captureKey)
assert(#captures == 2 and captures[2] == 2 and contains("uiXY=(250,170)") and contains("value=200"))
assert(contains("capture=2 trigger=Ctrl+Shift+F8") and contains("entries=unavailable"))
assert(not contains("uiXY=(410,250)"), "a later capture must not reuse stale pin geometry")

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

print("world-map inspection tests passed")

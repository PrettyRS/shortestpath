package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
h.listener(h.event)
h.keyListener(h.captureKey)
h.logicListener()
assert(#h.logs == 0 and h.lookups == 0, "inspection must be inactive until explicitly armed")
h.inspector:Arm()
h.listener(h.event)
h.keyListener(h.captureKey)
h.logicListener()
assert(
    #h.logs == 0 and h.inspector.mode and h.stopped == 0,
    "waiting for the map must neither capture nor end the inspection session"
)
h.root.visibleGlobal = true
h.root.width = 0
h.keyListener(h.captureKey)
h.logicListener()
assert(#h.logs == 0 and h.inspector.mode, "a zero-sized map shell is not a settled viewport")
h.root.width = 800
h.logicListener()
assert(#h.logs == 0, "opening the map must not automatically capture transient geometry")
h.keyListener({ gameKey = GameKey.F8, modifiers = 0, isRepeat = false })
h.keyListener({ gameKey = 7, modifiers = 3, isRepeat = false })
h.keyListener({ gameKey = GameKey.F8, modifiers = 7, isRepeat = false })
assert(#h.logs == 0, "ordinary game keybindings must not trigger debug captures")
h.listener(h.event)
assert(#h.captures == 1 and h.captures[1] == 1 and h.inspector.mode)
assert(h.contains("capture=1 trigger=MiniMenuOpened"))
assert(
    h.contains("hash=123456789") and h.contains("map element=42 category=3"),
    "capture must preserve the native entry payload, without inventing target coordinates"
)
assert(h.contains("ground x=3205 z=3210 minimap=false") and h.contains("op=1 interface=1465"))
assert(h.contains("player level=0 x=3200 z=3201") and h.contains("mouse pixels=(500,300)"))
assert(h.contains("worldmap_zoom id=11 type=0 value=100") and h.contains("worldmap_player_coord"))
assert(
    h.contains("sprite=750") and h.contains("uiXY=(410,250) size=(32,32)"),
    "dynamic pin geometry must be recorded in UI units for projection investigation"
)
assert(h.contains('text="100%"') and h.contains("mapOpen=true"))
assert(
    h.contains("target WORLDMAP_V2_UI__YOU_ARE_HERE visible=true")
        and h.contains("target WORLDMAP_V2_UI__ZOOM_LEVEL visible=true"),
    "pin and zoom geometry must be recorded despite more than 256 legend descendants"
)
assert(
    h.contains("scrollable=true scrollXY=(120.5,256.25) scrollSize=(6400,4800)"),
    "native map scroll offsets must retain fractional UI units and full content dimensions"
)
assert(
    h.contains("scrollable=false scrollXY=(0,0) scrollSize=(800,600)"),
    "non-scrollable map layers must report their native zero offsets, not omit them"
)
assert(
    h.contains("var VarClient.WORLDMAP_ARROW0_COORD id=13 type=22 value=level=0 x=3208 z=3212")
        and h.contains("target-child WORLDMAP_V2_UI__ARROW_WAYPOINT interface=1465 static=7")
        and h.contains("uiXY=(300,180) size=(32,32) sprite=751"),
    "native arrow coordinates and waypoint sprite geometry must survive unrelated descendant limits"
)
assert(
    h.noiseVisits < 256 and not h.contains("size=(0,0)"),
    "zero-size legend descendants must not flood the log or consume unbounded work"
)
assert(h.contains("loaded map interface id=1465 name=FULLSCREEN_MAP") and not h.contains("WORLDMAP_UNLOADED"))
local firstChild, pinSummary, zoomSummary, waypointSummary
for index, line in ipairs(h.logs) do
    if not firstChild and line:find("target-child ", 1, true) then firstChild = index end
    if line:find("target WORLDMAP_V2_UI__YOU_ARE_HERE ", 1, true) then pinSummary = index end
    if line:find("target WORLDMAP_V2_UI__ZOOM_LEVEL ", 1, true) then zoomSummary = index end
    if line:find("target WORLDMAP_V2_UI__ARROW_WAYPOINT ", 1, true) then waypointSummary = index end
end
assert(
    pinSummary < firstChild and zoomSummary < firstChild and waypointSummary < firstChild,
    "all anchor summaries must precede descendant samples"
)
assert(not h.contains("static=3"), "hidden components must not be reported as usable map anchors")
assert(h.contains("END; Ctrl+Shift+F8"))
local measurementLines = 0
for _, line in ipairs(h.logs) do
    assert(not line:find("\n", 1, true), "each diagnostic observation must remain a separate console message")
    if line:find("[ShortestPath map inspect] selector trace ", 1, true) then
        measurementLines = measurementLines + 1
    end
end
assert(measurementLines == 2, "multiline calibration measurements must each retain the capture prefix")
local count = #h.logs
h.logicListener()
assert(#h.logs == count and #h.captures == 1, "idle map ticks must not flood the console")
assert(h.menu.entryCount == 2 and #h.menu.entries == 2 and h.menu.entries[1].subjectHash == 123456789)

-- Capture again without closing the map or re-arming, after pan/zoom changes.
h.logs = {}
h.pin.xyGlobal = { x = 250, y = 170 }
h.zoom.value = 200
h.zoomLabel.content = "200%"
h.root.scrollX, h.root.scrollY = 272.25, 512.5
h.root.scrollWidth, h.root.scrollHeight = 9600, 7200
h.waypoint.xyGlobal = { x = 520, y = 240 }
h.keyListener(h.captureKey)
assert(#h.captures == 2 and h.captures[2] == 2 and h.contains("uiXY=(250,170)") and h.contains("value=200"))
assert(h.contains("capture=2 trigger=Ctrl+Shift+F8") and h.contains("entries=unavailable"))
assert(not h.contains("uiXY=(410,250)"), "a later capture must not reuse stale pin geometry")
assert(
    h.contains("scrollable=true scrollXY=(272.25,512.5) scrollSize=(9600,7200)")
        and not h.contains("scrollXY=(120.5,256.25)"),
    "each capture must read current scroll offsets and zoomed content dimensions"
)
assert(
    h.contains("uiXY=(520,240) size=(32,32) sprite=751") and not h.contains("uiXY=(300,180) size=(32,32) sprite=751"),
    "waypoint anchors must refresh with native pan and zoom geometry"
)

count = #h.logs
h.keyListener({ gameKey = GameKey.F8, modifiers = 3, isRepeat = true })
h.logicListener()
assert(#h.logs == count and #h.captures == 2, "holding the shortcut must not emit repeated snapshots")

h.root.visibleGlobal = false
h.logicListener()
assert(not h.inspector.mode and h.stopped == 1, "closing the map must end inspection")
h.logicListener()
assert(h.stopped == 1, "a closed session must not repeatedly notify the UI")
h.root.visibleGlobal = true
h.logicListener()
h.keyListener(h.captureKey)
assert(#h.captures == 2, "reopening the map must not silently restart inspection")

h.pinLayer.visibleGlobal = false
h.components[h.zoomID] = nil
h.logs = {}
h.inspector:Arm()
h.keyListener(h.captureKey)
assert(
    #h.captures == 3
        and h.captures[3] == 1
        and h.contains("target WORLDMAP_V2_UI__YOU_ARE_HERE visible=false")
        and h.contains("target WORLDMAP_V2_UI__ZOOM_LEVEL unloaded")
        and not h.contains("sprite=750"),
    "hidden and unloaded controls must not be presented as usable screen anchors"
)
assert(
    h.contains("uiXY=(520,240) size=(32,32) sprite=751") and h.contains("scrollXY=(272.25,512.5)"),
    "waypoint and scroll observations must remain available when the player pin is hidden"
)

h.inspector:Arm()
local staleListener = h.listener
local staleKeyListener, staleLogicListener = h.keyListener, h.logicListener
h.inspector:Destroy()
assert(h.listener == nil and h.keyListener == nil and h.logicListener == nil and not h.inspector.mode)
h.logs = {}
staleListener(h.event)
staleKeyListener(h.captureKey)
staleLogicListener()
assert(h.stopped == 1, "shutdown must not send UI updates for a destroyed session")
assert(#h.logs == 0, "a callback retained during shutdown must not emit another capture")

print("world map snapshot tests passed")

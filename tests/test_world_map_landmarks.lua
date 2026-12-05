package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map_inspector_fixture").new()
h.root.visibleGlobal = true
h.root.width = 800
h.inspector:Arm()
do
    local overlayID = h.componentIDs.WORLDMAP_V2_UI__WORLDMAP_OVERLAY
    local viewportID = h.componentIDs.WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER
    local function collection(staticID, children, width, height)
        local layer = h.component(ui.ComponentType.LAYER, staticID, -1, 100, 100, width or 800, height or 600)
        layer.IterateStaticComponents = function(_, callback)
            for _, child in ipairs(children) do
                if callback(child) then break end
            end
        end
        layer.IterateDynamicComponents = function() end
        return layer
    end
    local bank = h.component(ui.ComponentType.LABEL, 20, 0, 260, 210, 80, 20)
    bank.content = "Bank"
    local shop = h.component(ui.ComponentType.SPRITE, 21, 0, 420, 230, 24, 24)
    shop.spriteID = 752
    local wrappedIcon = h.component(ui.ComponentType.SPRITE, 22, 0, 500, 300, 24, 24)
    wrappedIcon.spriteID = 753
    local offscreen = h.component(ui.ComponentType.SPRITE, 23, 0, 950, 210, 24, 24)
    offscreen.spriteID = 754
    local blank = h.component(ui.ComponentType.LABEL, 24, 0, 260, 210, 80, 20)
    blank.content = ""
    local hiddenBranch = collection(25, {})
    hiddenBranch.visibleGlobal = false
    hiddenBranch.IterateStaticComponents = function() error("hidden landmark branch must not be traversed") end
    local zeroWrapper = collection(26, { wrappedIcon }, 0, 0)
    local nested = collection(27, { shop })
    local viewportLayer = collection(9, { bank })
    local overlayChildren = {
        h.pinLayer,
        h.crowdedWindow,
        h.waypointLayer,
        nested,
        bank,
        hiddenBranch,
        setmetatable({}, { __index = bank }),
        offscreen,
        blank,
        zeroWrapper,
    }
    local overlayLayer = collection(8, overlayChildren)
    nested.IterateDynamicComponents = function(_, callback) callback(overlayLayer) end
    h.components[overlayID], h.components[viewportID] = overlayLayer, viewportLayer
    local pinScans = 0
    h.pinLayer.visibleGlobal = true
    h.pinLayer.IterateDynamicComponents = function(_, callback)
        pinScans = pinScans + 1
        callback(h.pin)
    end
    h.logs = {}
    h.keyListener(h.captureKey)
    local landmarkCount = 0
    for _, line in ipairs(h.logs) do
        if line:find("landmark-candidate ", 1, true) then
            landmarkCount = landmarkCount + 1
            assert(
                not line:find("sprite=750", 1, true)
                    and not line:find("sprite=751", 1, true)
                    and not line:find("sprite=754", 1, true)
                    and not line:find('text=""', 1, true),
                "landmark candidates must exclude player/waypoint decorations, offscreen icons and empty labels"
            )
        end
    end
    assert(
        landmarkCount == 3
            and h.contains("landmark-candidate parent=1465:8:0:-1 interface=1465 static=20")
            and h.contains('text="Bank"')
            and h.contains("sprite=752")
            and h.contains("sprite=753"),
        "targeted scanning must find visible labels and nested sprites, including through zero-sized containers"
    )
    assert(
        h.contains("roots=3") and h.contains("candidates=3 skippedSubtrees=3 limit=none"),
        "overlapping roots, duplicate wrappers and cyclic references must not repeat landmark candidates"
    )
    assert(
        pinScans == 1 and h.noiseVisits == 0,
        "the targeted pass must skip whole player-pin and legend subtrees while retaining the dedicated pin capture"
    )

    bank.xyGlobal.x, shop.xyGlobal.x = 280, 440
    h.pinLayer.visibleGlobal = false
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains("uiXY=(280,210) size=(80,20)")
            and h.contains("uiXY=(440,230) size=(24,24) sprite=752")
            and not h.contains("uiXY=(260,210) size=(80,20)"),
        "landmark geometry must be read afresh even when the player pin is unavailable"
    )

    viewportLayer.visibleGlobal = false
    viewportLayer.width = 0
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains('text="Bank"') and h.contains("sprite=752") and h.contains("candidates=3"),
        "a hidden or rebuilding hover layer must not discard candidates in the visible map canvas"
    )
    viewportLayer.visibleGlobal, viewportLayer.width = true, 800

    local deep = collection(200, {})
    for index = 1, 300 do
        deep = collection(200 + index, { deep })
    end
    overlayChildren[1] = deep
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains('text="Bank"')
            and h.contains("sprite=752")
            and h.contains("visited=256")
            and h.contains("limit=visits"),
        "breadth-first scanning must reach shallow landmarks before a deep branch consumes the bounded visit budget"
    )

    local hiddenVisits = 0
    h.root.IterateDynamicComponents = function(_, callback)
        for _ = 1, 1000 do
            hiddenVisits = hiddenVisits + 1
            if callback(hiddenBranch) then break end
        end
    end
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        hiddenVisits == 256 and h.contains("visited=256 candidates=0") and h.contains("limit=visits"),
        "hidden components must consume the work budget without being mistaken for an exhaustive empty scan"
    )

    h.root.IterateDynamicComponents = function(_, callback)
        for index = 1, 1000 do
            local label = h.component(ui.ComponentType.LABEL, 600, index, 200, 200, 40, 20)
            label.content = "Facility " .. index
            if callback(label) then break end
        end
    end
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains('text="Facility 32"')
            and not h.contains('text="Facility 33"')
            and h.contains("candidates=32")
            and h.contains("limit=candidates"),
        "a landmark-heavy view must stop at the candidate output budget"
    )

    h.root.IterateDynamicComponents = function() end
    h.components[overlayID], h.components[viewportID] = nil, nil
    h.logs = {}
    h.keyListener(h.captureKey)
    assert(
        h.contains("landmark-summary roots=1 visited=0 candidates=0 skippedSubtrees=0 limit=none"),
        "an empty native map canvas must be distinguishable from a scan stopped at its limit"
    )
end

print("world map landmarks tests passed")

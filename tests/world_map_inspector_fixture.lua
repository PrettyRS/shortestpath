local Fixture = {}
function Fixture.new()
    local host = {
        log = true,
        Event = true,
        GameKey = true,
        ModifierKey = true,
        Player = true,
        Mouse = true,
        id = true,
        var = true,
        ui = true,
        config = true,
    }
    local h = setmetatable({}, {
        __index = _G,
        __newindex = function(t, k, v)
            if host[k] then
                rawset(_G, k, v)
            else
                rawset(t, k, v)
            end
        end,
    })
    h.listener, h.keyListener, h.logicListener = nil, nil, nil
    h.logs = {}
    h.captures = {}
    h.lookups = 0
    log = function(line) h.logs[#h.logs + 1] = line end
    Event = {
        MiniMenuOpened = {
            Subscribe = function(_, callback) h.listener = callback end,
            Unsubscribe = function() h.listener = nil end,
        },
        KeyDown = {
            Subscribe = function(_, callback) h.keyListener = callback end,
            Unsubscribe = function() h.keyListener = nil end,
        },
        Logic = {
            Subscribe = function(_, callback) h.logicListener = callback end,
            Unsubscribe = function() h.logicListener = nil end,
        },
    }
    GameKey = { F8 = 8 }
    ModifierKey = { CONTROL = 2, SHIFT = 1 }

    h.focus = {
        configName = "WORLDMAP_FOCUS",
        valueType = 22,
        value = { level = -1, x = 0, z = 0, ToPacked = function() return -268435456 end },
    }
    h.zoom = { value = 100, valueType = 0 }
    h.player = {
        level = 0,
        x = 3200,
        z = 3201,
        ToPacked = function(self) return (self.level << 28) | (self.x << 14) | self.z end,
    }
    h.arrowCoordinate = {
        valueType = 22,
        value = {
            level = 0,
            x = 3208,
            z = 3212,
            ToPacked = function(self) return (self.x << 14) | self.z end,
        },
    }
    Player = {
        IsAvailable = function() return true end,
        GetEntity = function() return { coordGrid = h.player } end,
    }
    Mouse = { GetPosition = function() return { x = 500, y = 300 } end }

    h.rootID = (1465 << 16) | 1
    h.pinID = (1465 << 16) | 4
    h.zoomID = (1465 << 16) | 2
    h.windowID = (1465 << 16) | 5
    h.universeID = (1465 << 16) | 100
    h.componentIDs = {
        WORLDMAP_V2__GAME_WORLD = h.rootID,
        WORLDMAP_V2_UI__MAINWIN = h.windowID,
        WORLDMAP_V2_UI__YOU_ARE_HERE = h.pinID,
        WORLDMAP_V2_UI__ZOOM_LEVEL = h.zoomID,
        WORLDMAP_V2_UI__MAPNAME = (1465 << 16) | 6,
        WORLDMAP_V2_UI__ARROW_WAYPOINT = (1465 << 16) | 7,
        WORLDMAP_V2_UI__WORLDMAP_OVERLAY = (1465 << 16) | 8,
        WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER = (1465 << 16) | 9,
        WORLDMAP_V2_UI__UNIVERSE = h.universeID,
    }
    h.componentNames = {}
    for name, combinedID in pairs(h.componentIDs) do
        h.componentNames[combinedID] = name
    end
    id = {
        VarClient = {
            [10] = "WORLDMAP_FOCUS",
            [11] = "worldmap_zoom",
            [12] = "UNRELATED_VAR",
            [13] = "WORLDMAP_ARROW0_COORD",
        },
        VarPlayer = { [20] = "worldmap_player_coord" },
        Interface = { [1465] = "FULLSCREEN_MAP", [1466] = "WORLDMAP_UNLOADED", [999] = "INVENTORY" },
        Component = setmetatable(h.componentIDs, { __pairs = function() return next, h.componentNames, nil end }),
    }
    var = {
        VarClient = {
            WORLDMAP_FOCUS = h.focus,
            FromID = function(variableID)
                if variableID == 10 then return h.focus end
                if variableID == 13 then return h.arrowCoordinate end
                assert(variableID == 11, "inspection must not read unrelated variables")
                return h.zoom
            end,
        },
        VarPlayer = { FromID = function() return { value = h.player, valueType = 22 } end },
    }
    ui = {
        ComponentType = {
            LAYER = 1,
            PANEL = 2,
            GRID = 3,
            PAGED_LAYER = 4,
            PAGED_CAROUSEL = 5,
            GROUP_BOX = 6,
            SPRITE = 7,
            LABEL = 8,
            RECTANGLE = 9,
        },
    }
    function h.component(kind, staticID, dynamicID, x, y, width, height)
        local result = {
            type = kind,
            interfaceID = 1465,
            staticID = staticID,
            categoryID = 0,
            dynamicID = dynamicID,
            xyGlobal = { x = x, y = y },
            width = width,
            height = height,
            visibleGlobal = true,
        }
        if kind >= ui.ComponentType.LAYER and kind <= ui.ComponentType.GROUP_BOX then
            result.scrollable = false
            result.scrollX, result.scrollY = 0, 0
            result.scrollWidth, result.scrollHeight = width, height
        else
            setmetatable(result, {
                __index = function(_, key)
                    assert(key:sub(1, 6) ~= "scroll", "non-collection components have no scroll properties")
                end,
            })
        end
        return result
    end
    h.pin = h.component(ui.ComponentType.SPRITE, 4, 2, 410, 250, 32, 32)
    h.pin.spriteID = 750
    h.zoomLabel = h.component(ui.ComponentType.LABEL, 2, -1, 300, 100, 50, 20)
    h.zoomLabel.content = "100%"
    h.hidden = h.component(ui.ComponentType.SPRITE, 3, -1, 0, 0, 1, 1)
    h.hidden.visibleGlobal = false
    h.root = h.component(ui.ComponentType.LAYER, 1, -1, 100, 100, 800, 600)
    h.root.visibleGlobal = false
    h.root.IterateStaticComponents = function() end
    h.root.IterateDynamicComponents = function() end
    h.root.scrollable = true
    h.root.scrollX, h.root.scrollY = 120.5, 256.25
    h.root.scrollWidth, h.root.scrollHeight = 6400, 4800
    h.pinLayer = h.component(ui.ComponentType.LAYER, 4, -1, 100, 100, 800, 600)
    h.pinLayer.IterateStaticComponents = function(_, callback) callback(h.hidden) end
    h.pinLayer.IterateDynamicComponents = function(_, callback) callback(h.pin) end
    h.noiseVisits = 0
    h.crowdedWindow = h.component(ui.ComponentType.LAYER, 5, -1, 0, 0, 800, 600)
    h.crowdedWindow.IterateStaticComponents = function() end
    h.crowdedWindow.IterateDynamicComponents = function(_, callback)
        for index = 1, 300 do
            h.noiseVisits = h.noiseVisits + 1
            if callback(h.component(ui.ComponentType.RECTANGLE, 5, index, 1, 436, 0, 0)) then break end
        end
    end
    h.components =
        { [h.rootID] = h.root, [h.pinID] = h.pinLayer, [h.zoomID] = h.zoomLabel, [h.windowID] = h.crowdedWindow }
    h.waypointID = h.componentIDs.WORLDMAP_V2_UI__ARROW_WAYPOINT
    h.waypointLayer = h.component(ui.ComponentType.LAYER, 7, -1, 300, 180, 32, 32)
    h.waypoint = h.component(ui.ComponentType.SPRITE, 7, 0, 300, 180, 32, 32)
    h.waypoint.spriteID = 751
    h.waypointLayer.IterateStaticComponents = function() end
    h.waypointLayer.IterateDynamicComponents = function(_, callback) callback(h.waypoint) end
    h.components[h.waypointID] = h.waypointLayer
    ui.Interfaces = {
        GetComponent = function(_, combinedID)
            h.lookups = h.lookups + 1
            assert(combinedID ~= h.universeID, "inspection must not dump the whole map legend/tree")
            return h.components[combinedID]
        end,
        GetInterface = function(_, interfaceID)
            assert(interfaceID ~= 999, "inspection must not query unrelated interfaces")
            if interfaceID == 1465 then return {} end
        end,
    }

    h.menu = {
        entryCount = 2,
        entries = {
            {
                actionEntryType = 9,
                actionType = 1008,
                verbText = "Set destination",
                subjectText = "Bank",
                extraText = "",
                subjectHash = 123456789,
                fullText = "Set destination Bank",
                mapElementData = { mapElementID = 42, categoryID = 3 },
            },
            {
                actionEntryType = 1,
                actionType = 57,
                verbText = "Select",
                subjectText = "Map",
                extraText = "",
                subjectHash = 9,
                fullText = "Select Map",
                componentData = { opIndex = 1, component = h.root },
                groundData = { coordGridX = 3205, coordGridZ = 3210, fromMiniMap = false },
            },
        },
        Add = function() error("inspection must never modify the menu") end,
        Swap = function() error("inspection must never reorder the menu") end,
    }
    h.event = { miniMenu = h.menu }
    h.Inspector = require("src/world_map_inspector")
    h.stopped = 0
    h.filters = {}
    for _, filter in ipairs(require("src/world_map_diagnostic_filters")) do
        h.filters[filter.key] = true
    end
    h.inspector = h.Inspector.new(
        function(index)
            h.captures[#h.captures + 1] = index
        end,
        function() h.stopped = h.stopped + 1 end,
        function(includeStatus, includeTrace)
            assert(includeStatus and includeTrace, "full fixture requests status and trace")
            return "projection=approximate\ntrace phase=hold errorUI=(3.000,3.000)\ntrace phase=anchor errorUI=(6.000,4.000)"
        end,
        function(key) return h.filters[key] end
    )
    h.captureKey = { gameKey = GameKey.F8, modifiers = 3, isRepeat = false }
    function h.contains(text)
        for _, line in ipairs(h.logs) do
            if line:find(text, 1, true) then return true end
        end
        return false
    end
    return h
end
return Fixture

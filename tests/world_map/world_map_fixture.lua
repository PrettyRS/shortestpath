local CanvasFixture = require("tests/world_map/ui_canvas_fixture")
local Fixture = {}

function Fixture.new()
    local host = { CoordGrid = true, Event = true, id = true, ui = true, Mouse = true, Player = true, var = true }
    local h = setmetatable({}, {
        __index = _G,
        __newindex = function(table, name, value)
            if host[name] then
                rawset(_G, name, value)
            else
                rawset(table, name, value)
            end
        end,
    })

    h.allocations = 0
    CoordGrid = {
        new = function(level, mapX, mapZ, localX, localZ)
            h.allocations = h.allocations + 1
            return {
                level = level,
                x = mapX * 64 + localX,
                z = mapZ * 64 + localZ,
            }
        end,
    }

    function h.event()
        local listeners = {}
        return {
            listeners = listeners,
            Subscribe = function(name, callback) listeners[name] = callback end,
            Unsubscribe = function(name) listeners[name] = nil end,
            Fire = function(payload)
                for _, callback in pairs(listeners) do
                    callback(payload)
                end
            end,
        }
    end

    Event = {
        Logic = h.event(),
        MiniMenuReady = h.event(),
        WindowSizeChanged = h.event(),
        WindowFocusChanged = h.event(),
    }
    h.viewportID = (1422 << 16) | 4
    h.pinID = (1422 << 16) | 5
    h.nameID = (1422 << 16) | 6
    h.canvasID = (1421 << 16)
    id = {
        Component = {
            WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER = h.viewportID,
            WORLDMAP_V2_UI__YOU_ARE_HERE = h.pinID,
            WORLDMAP_V2_UI__MAPNAME = h.nameID,
            WORLDMAP_V2__GAME_WORLD = h.canvasID,
        },
    }
    h.hoverHook, h.repeatHook, h.leaveHook = 1, 2, 3
    h.clickHook, h.holdHook, h.releaseHook, h.wheelHook = 4, 5, 6, 7
    h.activeInterface = nil
    h.iteratorReportsVisibility = true
    function h.proxy(object, owner)
        if not object then return nil end
        owner = owner or h.activeInterface
        local function live()
            if h.activeInterface ~= owner then
                error("unloaded or replaced native wrapper accessed")
            end
        end
        return setmetatable({}, {
            __index = function(_, key)
                live()
                if key == "GetComponent" and object == owner then
                    return function(_, staticID) return h.proxy(object:GetComponent(staticID), owner) end
                end
                if key == "GetChild" and object.GetChild then
                    return function(_, categoryID, dynamicID)
                        return h.proxy(object:GetChild(categoryID, dynamicID), owner)
                    end
                end
                return object[key]
            end,
            __newindex = function(_, key, value)
                live()
                object[key] = value
            end,
        })
    end
    h.deadComponent = setmetatable({}, {
        __index = function() error("queued native component was already destroyed") end,
        __newindex = function() error("queued native component was already destroyed") end,
    })
    ui = {
        Hook = {
            ONMOUSEOVER = h.hoverHook,
            ONMOUSEREPEAT = h.repeatHook,
            ONMOUSELEAVE = h.leaveHook,
            ONCLICK = h.clickHook,
            ONHOLD = h.holdHook,
            ONRELEASE = h.releaseHook,
            ONSCROLLWHEEL = h.wheelHook,
        },
        ComponentType = { SPRITE = 1, LABEL = 2, LAYER = 3 },
        Interfaces = {
            GetComponent = function(_, combinedID)
                assert(combinedID == h.canvasID)
                local canvas = h.activeInterface and h.activeInterface.canvas
                return h.proxy(canvas)
            end,
            GetInterface = function(_, interfaceID)
                if interfaceID == 1422 then
                    return h.proxy(h.activeInterface)
                end
            end,
        },
    }
    h.canvasState = CanvasFixture.Install(ui)
    h.mouse, h.available = nil, true
    Mouse = {
        IsAvailable = function() return h.available end,
        GetPosition = function() return h.mouse end,
    }
    h.playerAvailable = true
    Player = { IsAvailable = function() return h.playerAvailable end }
    var = {
        VarClient = {
            WORLDMAP_PLAYER_COORD = { value = CoordGrid.new(0, 50, 53, 0, 8) },
            WORLDMAP_ZOOM = { value = 75 },
            WORLDMAP_FOCUS = { value = { level = 0, x = 3200, z = 3400 } },
        },
    }

    function h.component(fields)
        local result = fields
        CanvasFixture.Parent(result)
        result.hooks = {}
        result.removals = 0
        function result:Subscribe(hook, name, callback)
            self.hooks[hook] = { name = name, callback = callback }
        end
        function result:Unsubscribe(hook, name)
            if not next(self.hooks) then error("Component doesn't have any active hooks") end
            assert(self.hooks[hook] and self.hooks[hook].name == name)
            self.hooks[hook] = nil
            self.removals = self.removals + 1
        end
        return result
    end

    function h.makeMap(pinX, pinY)
        local viewport = h.component({
            interfaceID = 1422,
            staticID = 4,
            categoryID = -1,
            dynamicID = -1,
            type = ui.ComponentType.LAYER,
            xyGlobal = { x = 225, y = 32 },
            width = 3215,
            height = 1408,
            visibleGlobal = true,
            isMouseOver = false,
            enabled = true,
            clickthrough = true,
        })
        local sprite = h.component({
            type = ui.ComponentType.SPRITE,
            spriteID = 22446,
            categoryID = 0,
            dynamicID = 0,
            xyGlobal = { x = pinX, y = pinY },
            width = 51,
            height = 51,
            visibleGlobal = true,
        })
        local tooltip = h.component({
            type = ui.ComponentType.LAYER,
            xyGlobal = { x = 400, y = 190 },
            visibleGlobal = true,
            children = {
                h.component({ type = ui.ComponentType.SPRITE, spriteID = 17, visibleGlobal = true }),
                sprite,
            },
        })
        function tooltip:IterateDynamicComponents(callback)
            for _, child in ipairs(self.children) do
                local stop
                if h.iteratorReportsVisibility then
                    stop = callback(child, child.visibleGlobal)
                else
                    stop = callback(child)
                end
                if stop then break end
            end
        end
        local label =
            h.component({ type = ui.ComponentType.LABEL, content = "RuneScape Surface", visibleGlobal = true })
        local children = { [4] = viewport, [5] = tooltip, [6] = label }
        local interface = {
            GetComponent = function(_, staticID) return children[staticID] end,
            canvas = h.component({
                interfaceID = 1421,
                staticID = 0,
                categoryID = -1,
                dynamicID = -1,
                type = ui.ComponentType.LAYER,
                xyGlobal = { x = 0, y = 32 },
                width = 3440,
                height = 1408,
                visibleGlobal = true,
                enabled = false,
                clickthrough = true,
            }),
            children = children,
        }
        return interface, viewport, sprite, tooltip, label
    end

    function h.nativeMenu(count)
        local menu = { entries = {}, swaps = 0 }
        for index = 1, count do
            menu.entries[index] = { label = "native " .. index }
        end
        menu.entryCount = count
        function menu:Add(label, callback, ...)
            self.entries[#self.entries + 1] = { label = label, callback = callback, args = { ... } }
            self.entryCount = self.entryCount + 1
        end
        function menu:Swap(first, second)
            self.entries[first], self.entries[second] = self.entries[second], self.entries[first]
            self.swaps = self.swaps + 1
        end
        return menu
    end

    function h.request(count)
        local menu = h.nativeMenu(count or 1)
        Event.MiniMenuReady.Fire({ miniMenu = menu })
        return menu
    end

    function h.selectEntry(entry)
        entry.callback(table.unpack(entry.args))
    end
    h.selected = {}
    local WorldMap = require("src/world_map/controller")
    h.plugin = WorldMap.new(function(coordinate) h.selected[#h.selected + 1] = coordinate end)
    function h.Open(pinX, pinY)
        h.interface, h.viewport, h.sprite, h.tooltip, h.label = h.makeMap(pinX or 1697, pinY or 711)
        h.activeInterface = h.interface
        Event.Logic.Fire()
        return h.interface, h.viewport, h.sprite, h.tooltip, h.label
    end
    return h
end

return Fixture

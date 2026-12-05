local Fixture = {}
function Fixture.new()
    local host = { log = true, ui = true, id = true }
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
    h.logs = {}
    log = function(line)
        assert(not line:find("\n", 1, true) and not line:find("\r", 1, true), "one observation per log line")
        h.logs[#h.logs + 1] = line
    end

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
    h.names = {
        "WORLDMAP_V2__GAME_WORLD",
        "WORLDMAP_V2_UI__WORLDMAP_OVERLAY",
        "WORLDMAP_V2_UI__MAPELEMENT_MOUSEOVER_LAYER",
        "WORLDMAP_V2_UI__MAINWIN",
    }
    id = { Component = {} }
    for index, name in ipairs(h.names) do
        id.Component[name] = (1465 << 16) | index
    end

    h.generation, h.loaded, h.lookups = 0, {}, {}
    function h.element(kind, staticID, x, y, width, height)
        return {
            type = kind,
            interfaceID = 1465,
            staticID = staticID,
            categoryID = -1,
            dynamicID = -1,
            x = x,
            y = y,
            width = width,
            height = height,
            visible = true,
            alpha = 1,
            rgba = 0xFFFFFFFF,
            static = {},
            dynamic = {},
        }
    end
    function h.attach(parent, child, dynamic)
        child.parent = parent
        local list = dynamic and parent.dynamic or parent.static
        list[#list + 1] = child
        return child
    end
    function h.wrapper(node)
        local born = h.generation
        return setmetatable({}, {
            __index = function(_, property)
                assert(born == h.generation, "native wrapper retained across samples")
                if property == "parent" then return node.parent and h.wrapper(node.parent) end
                if property == "xyGlobal" then return { x = node.x, y = node.y } end
                if property == "visibleGlobal" then
                    local cursor = node
                    while cursor do
                        if not cursor.visible then return false end
                        cursor = cursor.parent
                    end
                    return true
                end
                if property == "IterateStaticComponents" or property == "IterateDynamicComponents" then
                    local list = property == "IterateStaticComponents" and node.static or node.dynamic
                    return function(_, callback)
                        for _, child in ipairs(list) do
                            if callback(h.wrapper(child), child.visible) then return end
                        end
                    end
                end
                if property == "spriteID" then
                    assert(node.type == ui.ComponentType.SPRITE, "sprite only on sprites")
                elseif property == "content" then
                    assert(node.type == ui.ComponentType.LABEL, "text only on labels")
                end
                return node[property]
            end,
        })
    end
    ui.Interfaces = {
        GetComponent = function(_, combinedID)
            h.lookups[#h.lookups + 1] = combinedID
            return h.loaded[combinedID] and h.wrapper(h.loaded[combinedID])
        end,
    }
    h.Tracker = require("src/world_map_poi_tracker")
    h.Scan = require("src/world_map_poi_scan")
    function h.scene()
        h.logs, h.lookups, h.loaded = {}, {}, {}
        local world = h.element(ui.ComponentType.LAYER, 1, 0, 0, 400, 400)
        local overlay = h.element(ui.ComponentType.LAYER, 2, 0, 0, 0, 0)
        local hover = h.element(ui.ComponentType.LAYER, 3, 0, 0, 0, 0)
        local mainwin = h.element(ui.ComponentType.LAYER, 4, 500, 0, 180, 400)
        h.loaded[id.Component[h.names[1]]] = world
        h.loaded[id.Component[h.names[2]]] = overlay
        h.loaded[id.Component[h.names[3]]] = hover
        h.loaded[id.Component[h.names[4]]] = mainwin
        return world, overlay, hover, mainwin
    end
    function h.sample(tracker)
        h.generation = h.generation + 1
        return tracker:Sample()
    end
    function h.query()
        h.generation = h.generation + 1
        return h.Scan.FindSprites()
    end
    function h.match(fragment)
        for _, line in ipairs(h.logs) do
            if line:find(fragment, 1, true) then return line end
        end
    end
    function h.count(fragment)
        local found = 0
        for _, line in ipairs(h.logs) do
            if line:find(fragment, 1, true) then found = found + 1 end
        end
        return found
    end
    function h.nodeLine(staticID)
        return h.match("poi-change id=1465:" .. staticID .. ":-1:-1 ")
    end
    function h.assertPrimitiveSnapshot(tracker)
        for _, node in pairs(tracker.previous) do
            for field, value in pairs(node) do
                assert(
                    type(value) ~= "table" and type(value) ~= "userdata" and type(value) ~= "function",
                    "native handle retained in snapshot: " .. field
                )
            end
        end
    end

    return h
end
return Fixture

package.path = "./?.lua;./?/init.lua;" .. package.path
local Client = require("tests/integration/main_fixture_client")
local Modules = require("tests/integration/main_fixture_modules")
local Fixture = {}

function Fixture.new()
    local env = {}
    Client.Install(env)
    Modules.Install(env)
    function env:Reload()
        self.shortestPath = dofile("main.lua")
        return self.shortestPath
    end
    function env:SelectDestination(target)
        assert(self.nativeMapSelect, "native selection must be available")
        self.nativeMapSelect(target)
    end
    function env:WorldMapButtonMenu()
        local menu = {
            entries = { { fullText = "Cancel" }, { fullText = "World Map" } },
            entryCount = 2,
        }
        function menu.Add(component, label, callback, ...)
            component.entryCount = component.entryCount + 1
            component.entries[component.entryCount] = { fullText = label, callback = callback, args = { ... } }
        end
        function menu.Swap(component, first, second)
            component.entries[first], component.entries[second] = component.entries[second], component.entries[first]
        end
        self.eventCallbacks.shortestpath_world_map_clear_route({ miniMenu = menu })
        return menu
    end
    function env:ClearNativeRoute()
        local menu = self:WorldMapButtonMenu()
        assert(
            menu.entries[2].fullText == "Clear Shortest Path route",
            "the world-map button should offer to clear the active route"
        )
        menu.entries[2].callback(table.unpack(menu.entries[2].args))
    end
    function env:FinishNativeSearch()
        for _ = 1, 32 do
            self.eventCallbacks.routefinder_advance_route()
            if not self.calculationIndicatorActive then return end
        end
        error("native-map search did not finish")
    end
    function env:WarmPlanner()
        self.planner = self.planner or require("src/routing/planner")
        for _ = 1, 1024 do
            if self.planner.WarmStep(64) then return end
        end
        error("route data did not warm")
    end
    function env:Tick(count)
        for _ = 1, count or 16 do
            self.eventCallbacks.routefinder_advance_route()
        end
    end
    function env:DefaultToggles(enabled)
        for _, name in ipairs({
            "onLodestonesChanged",
            "onSpellbookTeleportsChanged",
            "onBoatTransportsChanged",
            "onSpiritTreesChanged",
            "onFairyRingsChanged",
        }) do
            self.callbacks[name](enabled)
        end
    end
    env:Reload()
    return env
end

return Fixture

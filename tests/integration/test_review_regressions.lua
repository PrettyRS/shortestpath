package.path = "./?.lua;./?/init.lua;" .. package.path

local function testCrossLevelRegionBreadcrumbsAndStaticWorldIsolation()
    local PlayerSpace = require("src/player/space")
    local Presentation = require("src/ui/route_presentation")
    local Breadcrumb = require("src/ui/breadcrumb")

    local function coord(x, z, level)
        return {
            x = x,
            z = z,
            level = level,
            ToPacked = function(self)
                return (self.level << 28) | (self.x << 14) | self.z
            end,
        }
    end

    local origCoordGrid, origPlayer, origWorld = CoordGrid, Player, World
    local origDraw = Breadcrumb.Draw
    local drawn = {}
    Breadcrumb.Draw = function(options)
        drawn[#drawn + 1] = options.coordGrid
        return true
    end
    CoordGrid = {
        new = function(level, mx, mz, lx, lz)
            return coord(mx * 64 + lx, mz * 64 + lz, level)
        end,
    }

    -- Dynamic region at physical (4400, 3300, level 0) copied from source (2200, 3300, level 1).
    local isRegion = true
    local worldAvailable = true
    local sourceUnavailable = false
    local playerPos = coord(4400, 3300, 0)
    Player = {
        IsAvailable = function() return true end,
        GetEntity = function()
            return { isValid = true, coordGrid = playerPos, routeEnd = playerPos }
        end,
    }
    World = {
        IsAvailable = function() return worldAvailable end,
        IsRegion = function() return isRegion end,
        GetRegionSourceForCoordGrid = function(c)
            if not isRegion or sourceUnavailable then return nil end
            local sx = c.x - 2200
            local sz = c.z
            return coord(sx - sx % 8, sz - sz % 8, 1)
        end,
    }

    local space = PlayerSpace.new()
    local presentation = Presentation.new(space)
    local route = { coord(2200, 3300, 1), coord(2201, 3300, 1), coord(2202, 3300, 1) }
    local count = assert(presentation:Draw(route, 1, true))
    assert(count == 2 and #drawn == 2, "cross-level region mapping must compare against source floor")
    assert(drawn[1].x == 4401 and drawn[1].level == 0 and drawn[2].x == 4402 and drawn[2].level == 0)

    isRegion = false
    local staticPos = coord(4400, 3300, 0)
    local resolved, ready = space:ToSource(staticPos)
    assert(ready and resolved.x == 4400 and resolved.z == 3300 and resolved.level == 0)

    worldAvailable = false
    local recovered, recoveredReady = space:ToSource(staticPos)
    assert(recoveredReady and recovered.x == 2200 and recovered.level == 1)
    space:Reset()
    local _, afterResetReady = space:ToSource(staticPos)
    assert(not afterResetReady, "Reset must clear cached region mappings")

    Breadcrumb.Draw = origDraw
    CoordGrid, Player, World = origCoordGrid, origPlayer, origWorld
end

local function testSelfIntersectingRouteCursor()
    local RouteState = require("src/routing/state")
    local origCoordGrid = CoordGrid
    CoordGrid = {
        new = function(level, mx, mz, lx, lz)
            local x, z = mx * 64 + lx, mz * 64 + lz
            return {
                x = x,
                z = z,
                level = level,
                ToPacked = function(self) return (self.level << 28) | (self.x << 14) | self.z end,
            }
        end,
    }

    local state = RouteState.new()
    state:Load({
        { x = 100, z = 100, level = 0 },
        { x = 101, z = 100, level = 0 },
        { x = 102, z = 100, level = 0 },
        { x = 101, z = 100, level = 0 },
        { x = 100, z = 100, level = 0 },
        { x = 99, z = 100, level = 0 },
    })
    state:UpdateCursor(CoordGrid.new(0, 1, 1, 36, 36)) -- (100, 100)
    assert(state.cursor == 1, "starting on a self-intersecting tile must stay at index 1, not jump to index 5")
    state:UpdateCursor(CoordGrid.new(0, 1, 1, 37, 36)) -- (101, 100)
    assert(state.cursor == 2, "advancing onto first pass of repeated tile must pick index 2")
    state:UpdateCursor(CoordGrid.new(0, 1, 1, 38, 36)) -- (102, 100)
    assert(state.cursor == 3)
    state:UpdateCursor(CoordGrid.new(0, 1, 1, 37, 36)) -- (101, 100) second pass
    assert(state.cursor == 4, "returning past repeated tile must pick index 4")
    state:UpdateCursor(CoordGrid.new(0, 1, 1, 36, 36)) -- (100, 100) second pass
    assert(state.cursor == 5, "second pass over start tile must pick index 5")

    CoordGrid = origCoordGrid
end

local function testApiValidationAndPendingRefreshThrottle()
    local env = require("tests/integration/main_fixture").new()
    env:DefaultToggles(false)
    env:WarmPlanner()

    local ok, err = env.shortestPath.Start({ x = "bad", z = 100, level = 0 }, env.coordinate(105, 100, 0))
    assert(ok == nil and err == "Invalid start or destination coordinate.")
    ok, err = env.shortestPath.Start(env.coordinate(100, 100, 0), { x = 105, z = 100, level = 5 })
    assert(ok == nil and err == "Invalid start or destination coordinate.")
    ok, err = env.shortestPath.Start(env.coordinate(100, 100, 0), env.coordinate(105, 100, 0), "not-a-table")
    assert(ok == nil and err == "Route options must be a table.")

    local ApiRoute = require("src/api/route")
    local stateChanges = 0
    local physicalCoord = nil
    local api = ApiRoute.new({
        ui = { ClearLodestoneInstruction = function() end },
        space = { PhysicalCoordinate = function() return physicalCoord end },
        settings = { values = { useItemTeleports = false }, minimumTeleportDistance = 0 },
        availability = {
            UpdateCharacter = function() end,
            RefreshLodestones = function() end,
            RefreshOrthen = function() end,
            RefreshSpellbook = function() end,
            items = { Refresh = function() end, available = {} },
            unlocks = {},
        },
        debug = { Sink = function() return nil end },
        events = { emit = { RouteFailed = function() end, RouteCleared = function() end } },
        onSearchStateChanged = function() stateChanges = stateChanges + 1 end,
        updateItemProgress = function() end,
        hasNativeDestination = function() return false end,
    })
    api.request = {
        routeID = 1,
        fromPlayer = true,
        start = env.coordinate(100, 100, 0),
        destination = env.coordinate(105, 100, 0),
    }
    api:Refresh()
    assert(api.refreshPending == true and stateChanges == 1)
    for _ = 1, 10 do
        api:Advance()
    end
    assert(stateChanges == 1, "Advance must wait for PhysicalCoordinate instead of spinning Refresh at 50 Hz")

    env.regionCreatedSub = nil
    env.worldCreatedSub = nil
    Event.RegionCreated = {
        Subscribe = function(name, cb) env.regionCreatedSub = { name = name, cb = cb } end,
        Unsubscribe = function() env.regionCreatedSub = nil end,
    }
    Event.WorldCreated = {
        Subscribe = function(name, cb) env.worldCreatedSub = { name = name, cb = cb } end,
        Unsubscribe = function() env.worldCreatedSub = nil end,
    }
    env:Reload()
    assert(env.regionCreatedSub and env.worldCreatedSub, "must subscribe to RegionCreated and WorldCreated")
    PluginShutdown()
    assert(env.regionCreatedSub == nil and env.worldCreatedSub == nil, "must unsubscribe on shutdown")
end

local function testUppercaseCanoeRepairVars()
    local Boats = require("src/transports/boats")
    local origVar = var
    var = {
        VarPlayer = {
            HAVENHYTHE_BOAT_STATION_WENDLEWICK_WEST_STATE = { value = 1 },
            HAVENHYTHE_BOAT_STATION_AMBERFELL_EAST_STATE = { value = 1 },
        },
    }
    local sources = Boats.GetSources({
        options = {
            useBoatTransports = true,
            useCharterShips = false,
            completedQuests = {},
            startedQuests = {},
            completedAchievements = {},
        },
    })
    local expectedCanoe = "Havenhythe canoe: Wendlewick (Burnt Lobster Tavern) to Amberfell"
    local found = false
    for _, source in ipairs(sources) do
        if source.boatRoute and source.boatRoute.name == expectedCanoe then
            found = true
            break
        end
    end
    var = origVar
    assert(found, "Boats.repairedCanoes must support uppercase VarPlayer config names")
end

local function testQuestLookupCachingAndSpellbookThrottle()
    local TransportRequirements = require("src/transports/requirements")
    local LinkRequirements = require("src/map_links/requirements")
    local Availability = require("src/player/availability")
    local origConfig, origVar, origUi, origId = config, var, ui, id

    local questTableIterations = 0
    local ghostsAhoy = { name = "Ghosts Ahoy", hasStartedQuest = true, hasFinishedQuest = true }
    local rawQuests = { [1] = ghostsAhoy, [2] = { name = "Cook's Assistant", hasFinishedQuest = true } }
    config = {
        Quest = setmetatable({}, {
            __pairs = function()
                questTableIterations = questTableIterations + 1
                return next, rawQuests, nil
            end,
        }),
    }
    var = { VarPlayer = {} }
    TransportRequirements.ClearCaches()
    for _ = 1, 20 do
        local states = LinkRequirements.Read(var)
        assert(states.ghostsAhoyCompleted == true and states.ghostsAhoyIncomplete == false)
    end
    assert(questTableIterations == 1, "LinkRequirements.Read must index config.Quest only once, not on every tick")

    local spellScans = 0
    id = { Component = { TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = 1 } }
    ui = {
        Interfaces = {
            GetComponent = function()
                spellScans = spellScans + 1
                return {
                    IterateStaticComponents = function() end,
                    IterateDynamicComponents = function() end,
                }
            end,
        },
    }
    local availability = Availability.new()
    for _ = 1, 20 do
        availability:PollLive()
    end
    assert(spellScans == 2, "PollLive must throttle spellbook scans even when spellbookScanState ~= live")

    TransportRequirements.ClearCaches()
    config, var, ui, id = origConfig, origVar, origUi, origId
end

local function testSettingsAndFeedbackGuards()
    package.loaded["src/ui/controller"] = nil
    local h = require("tests/ui/ui_fixture").new()
    local view = h.view
    view:MountSettings(h.nativeParent)
    local before = h.viewInstance

    local deadPanel = setmetatable({}, {
        __index = function() error("native component invalidated") end,
    })
    view.settings.settingsPanel = deadPanel
    view:AdvanceLogicTick()
    assert(view.settings.view == before, "invalid settings panel must not crash or remount")

    view.settings.settingsPanel = h.nativeParent
    h.nativeParent.width, h.nativeParent.height = 0, 0
    view:AdvanceLogicTick()
    assert(view.settings.view == before, "non-positive dimensions must not remount settings")

    assert(view:ShowFailure("Test"))
    view.feedback.playerMessage.root = setmetatable({}, {
        __newindex = function() error("root destroyed") end,
    })
    view.feedback.playerMessageTicks = 5
    h.logicCallbacks.routefinder_ephemeral_player_message()
    assert(view.feedback.playerMessage == nil and h.logicCallbacks.routefinder_ephemeral_player_message == nil)

    local DestinationHint = require("src/ui/destination_hint")
    local origHintList = HintList
    HintList = {
        AddArrow = function() return true end,
        RemoveArrow = function() end,
    }
    local origCoordFine = CoordFine
    CoordFine = { new = function(l, x, y, z) return { level = l, x = x, y = y, z = z } end }
    DestinationHint.Set({ x = 10, z = 20, level = 0 })
    HintList = nil
    DestinationHint.Clear()
    HintList, CoordFine = origHintList, origCoordFine
end

local function testGraphWarmStepRecoversFromError()
    local origGraph = package.loaded["src/map_links/graph"]
    local origMapLinks = package.loaded["data/generated/map_links"]
    package.loaded["src/map_links/graph"] = nil
    package.loaded["data/generated/map_links"] = {
        setmetatable({}, {
            __index = function() error("simulated map link load failure") end,
        }),
    }
    local Graph = require("src/map_links/graph")
    local ok1, err1 = pcall(Graph.WarmStep, 1)
    assert(not ok1 and tostring(err1):find("simulated map link load failure", 1, true))
    package.loaded["data/generated/map_links"] = origMapLinks
    local ok2, err2 = pcall(Graph.WarmStep, 1)
    assert(ok2, "WarmStep must clear a dead coroutine on error: " .. tostring(err2))
    package.loaded["src/map_links/graph"] = origGraph
end

local function testDeterministicCharterRoutes()
    local Charter = require("src/transports/boat_data/charter")
    local routesA, routesB = {}, {}
    Charter.Append(routesA)
    Charter.Append(routesB)
    assert(#routesA > 0 and #routesA == #routesB)
    for index = 1, #routesA do
        assert(routesA[index].name == routesB[index].name, "charter route ordering must be deterministic")
    end
end

testCrossLevelRegionBreadcrumbsAndStaticWorldIsolation()
testSelfIntersectingRouteCursor()
testApiValidationAndPendingRefreshThrottle()
testUppercaseCanoeRepairVars()
testQuestLookupCachingAndSpellbookThrottle()
testSettingsAndFeedbackGuards()
testGraphWarmStepRecoversFromError()
testDeterministicCharterRoutes()
print("review regression tests passed")

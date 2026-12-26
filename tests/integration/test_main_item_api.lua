package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
local ItemFixture = require("tests/integration/main_item_fixture")
ItemFixture.Install(env)
local starts, ready, clears = {}, {}, {}
local function started(event) starts[#starts + 1] = event end
local function completed(event) ready[#ready + 1] = event end
local function cleared(event) clears[#clears + 1] = event end
env.shortestPath.Events.RouteStarted.Subscribe(started)
env.shortestPath.Events.RouteReady.Subscribe(completed)
env.shortestPath.Events.RouteCleared.Subscribe(cleared)
local collisionAPI = package.loaded["src/collision/grid"]
local originalMask = collisionAPI.NeighborMask
local dx, dz = { -1, 1, 0, 0, -1, 1, -1, 1 }, { 0, 0, -1, 1, -1, -1, 1, 1 }
collisionAPI.NeighborMask = function(x, z, level)
    originalMask(x, z, level)
    if x < 3210 or x > 3232 or z < 3245 or z > 3380 then return 0 end
    local mask = 0
    for index = 1, 8 do
        local toX, toZ = x + dx[index], z + dz[index]
        if toX >= 3210 and toX <= 3232 and toZ >= 3245 and toZ <= 3380 then
            mask = mask | (1 << (index - 1))
        end
    end
    return mask
end
env:ResetPosition()
env.backpack = { env:Slot(8008) }
env:Changed()
env:Tick(1)
assert(env.shortestPath.StartFromPlayer(env.coordinate(3228, 3248, 0), { drawPath = false, colour = 0x123456FF }))
env:Tick()
assert(#starts == 1 and #ready == 1)
local routeID = ready[1].routeID
env.backpack = {}
env:Changed()
env:Tick()
assert(
    #starts == 1
        and #clears == 0
        and #ready == 2
        and ready[2].routeID == routeID
        and ready[2].start.x == 3213
        and ready[2].destination.x == 3228,
    "internal API refresh must preserve identity and original payload without lifecycle replacement events"
)
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "internal API refresh must preserve drawPath=false")
env.shortestPath.ClearPath()
env:ResetPosition()
env.backpack = { env:Slot(8008) }
env:Changed()
env:Tick(1)
assert(
    env.shortestPath.Start(
        env.coordinate(3213, 3376, 0),
        env.coordinate(3228, 3248, 0),
        { colour = 0x123456FF, opacity = 0.4 }
    )
)
env:Tick()
env.player = env.coordinate(3214, 3376, 0)
env.backpack = {}
env:Changed()
env:Tick()
env.drawn, env.drawnOptions = {}, {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(
    env.drawn[1] and env.drawnOptions[1].colour == 0x123456FF and env.drawnOptions[1].opacity == 0.4,
    "explicit-start refresh must preserve visual options"
)
env.shortestPath.ClearPath()

-- Deferred warmup searches must not publish the captured old snapshot.
local planner = require("src/routing/planner")
local warmStep = planner.WarmStep
planner.WarmStep = function() return false end
env:ResetPosition()
env.backpack = { env:Slot(8008) }
env:Changed()
assert(env.shortestPath.StartFromPlayer(env.coordinate(3228, 3248, 0)))
env:SelectDestination(env.coordinate(3228, 3248, 0))
env.backpack = {}
env:Changed()
env:Tick(1)
planner.WarmStep = warmStep
env:Tick()
assert(
    not env:ItemTransition() and env.lodestoneInstruction == nil,
    "warmup refresh must rebuild both native and API jobs from the current snapshot"
)
collisionAPI.NeighborMask = originalMask
-- Small synthetic corridors isolate ownership, pending jobs and item access
-- before a boat without asking the world graph to search large regions.
do
    local originalStart, originalStep = planner.Start, planner.Step
    local requests, hold = {}, false
    local landingX, landingLevel = 120, 0
    local key = "item:ring_of_kinship:daemonheim"
    local function transition()
        return {
            itemTeleportKey = key,
            transportID = "item_teleports",
            kind = "Item teleport",
            name = "Daemonheim",
            instruction = "Use Ring of kinship to Daemonheim",
            originX = 100,
            originZ = 100,
            originLevel = 0,
            destinationX = landingX,
            destinationZ = 100,
            destinationLevel = landingLevel,
        }
    end
    planner.Start = function(x, z, level, targetX, targetZ, targetLevel, options)
        local access = options.useItemTeleports and options.availableItemTeleports[key]
        local item = access and transition() or nil
        requests[#requests + 1] = { x = x, item = item }
        return {
            legs = item and { { transition = item }, { transition = { transportID = "boats" } } } or {},
            transport = { id = "boats" },
            nodes = item and {
                { x = x, z = z, level = level },
                { x = landingX, z = 100, level = landingLevel, transition = item },
                { x = landingX + 1, z = 100, level = landingLevel },
                { x = targetX, z = targetZ, level = targetLevel },
            } or {
                { x = x, z = z, level = level },
                { x = targetX, z = targetZ, level = targetLevel },
            },
        }
    end
    planner.Step = function(job)
        if hold then return nil, nil, false end
        return job.nodes, nil, true
    end
    env.shortestPath.ClearPath()
    env:ClearNativeRoute()
    env.player, env.routeEnd = env.coordinate(100, 100, 0), nil
    env.backpack, env.worn = {}, { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    env:SelectDestination(env.coordinate(150, 100, 0))
    env:Tick(1)
    assert(env:ItemTransition())
    env.backpack = { env:Slot(8008) }
    env:Changed()
    env:Tick(1)
    local beforeUnusedLoss = #requests
    env.backpack = {}
    env:Changed()
    env:Tick(1)
    assert(#requests == beforeUnusedLoss, "losing an unused item alternative must not replan")
    env.callbacks.onSpecialisedEquipmentChanged("ring_of_kinship", false)
    env:Tick(1)
    assert(not env:ItemTransition() and env.lodestoneInstruction == nil)
    env.callbacks.onSpecialisedEquipmentChanged("ring_of_kinship", true)
    env:Tick(1)
    assert(env:ItemTransition(), "reenabling a possessed family must rerun active routes")
    local count = #requests
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(
        #requests == count + 1 and not env:ItemTransition(),
        "losing an item access leg must reroute even when the final transport is a boat"
    )
    env:ClearNativeRoute()
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    hold = true
    env:SelectDestination(env.coordinate(150, 100, 0))
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 0)))
    env:Tick(1)
    count = #requests
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(
        #requests == count + 2 and requests[#requests].item == nil,
        "both pending searches must discard a lost item access leg"
    )
    hold = false
    env:Tick(1)
    assert(not env:ItemTransition() and env.lodestoneInstruction == nil)
    env.shortestPath.ClearPath()
    env:ClearNativeRoute()

    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 0)))
    env:Tick(1)
    local lastID = ready[#ready].routeID
    local startedCount, clearedCount = #starts, #clears
    env.player = env.coordinate(110, 100, 0)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(
        requests[#requests].x == 110
            and ready[#ready].routeID == lastID
            and ready[#ready].start.x == 100
            and #starts == startedCount
            and #clears == clearedCount,
        "player-following refresh must use physical position but retain the original public request"
    )
    env.shortestPath.ClearPath()
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    assert(env.shortestPath.Start(env.coordinate(100, 100, 0), env.coordinate(150, 100, 0)))
    env:Tick(1)
    env.player = env.coordinate(111, 100, 0)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(requests[#requests].x == 100, "explicit-start refresh must not follow the player")
    env.shortestPath.ClearPath()
    env.player = env.coordinate(100, 100, 0)
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 0)))
    env:Tick(1)
    count = #requests
    env.player = env.coordinate(120, 100, 0)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    env.eventCallbacks.routefinder_update_route()
    assert(
        #requests == count and env.lodestoneInstruction == nil,
        "an API walking suffix must survive loss of physically consumed access"
    )
    env.drawn = {}
    env.eventCallbacks.routefinder_draw_breadcrumbs()
    assert(#env.drawn > 0, "consuming the API teleport must retain its remaining walking route")
    env.shortestPath.ClearPath()

    env.player = env.coordinate(100, 100, 0)
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    env:SelectDestination(env.coordinate(150, 100, 0))
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 0)))
    env:Tick(1)
    count = #requests
    env.regionMode, env.regionSourceUnavailable = true, true
    env.player = env.coordinate(7000, 7000, 0)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(
        #requests == count and env.lodestoneInstruction == nil and env:ItemTransition(),
        "unmapped physical position must postpone loss-based replanning and suppress stale instructions"
    )
    env.drawn = {}
    env.eventCallbacks.routefinder_draw_breadcrumbs()
    assert(#env.drawn == 0, "a held player-following refresh must not draw the old API route")
    env.regionMode, env.regionSourceUnavailable = false, false
    env.player = env.coordinate(120, 100, 0)
    env:Tick(1)
    assert(
        env:ItemTransition() and requests[#requests].x == 120,
        "mapping recovery at the landing must preserve native walking and resume API refresh from the player"
    )
    env.shortestPath.ClearPath()
    env:ClearNativeRoute()
    landingX, landingLevel = 100, 1
    env.player = env.coordinate(100, 100, 0)
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    env:SelectDestination(env.coordinate(150, 100, 1))
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 1)))
    env:Tick(1)
    count = #requests
    env.player = env.coordinate(100, 100, 1)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    env.eventCallbacks.routefinder_update_route()
    assert(
        #requests == count and env:ItemTransition() and env.lodestoneInstruction == nil,
        "same x/z on a different plane must consume the physical landing, not match the pre-teleport origin"
    )
    env.shortestPath.ClearPath()
    env:ClearNativeRoute()
    landingX, landingLevel = 102, 0
    env.player = env.coordinate(100, 100, 0)
    env.worn = { env:Slot(15707) }
    env:Changed(202)
    env:Tick(1)
    env:SelectDestination(env.coordinate(150, 100, 0))
    env:Tick(1)
    count = #requests
    env.player = env.coordinate(102, 100, 0)
    env.worn = {}
    env:Changed(202)
    env:Tick(1)
    assert(
        #requests == count + 1 and not env:ItemTransition(),
        "arrival tolerance must not consume a landing also within tolerance of its pre-teleport origin"
    )
    env:ClearNativeRoute()
    hold = true
    assert(env.shortestPath.StartFromPlayer(env.coordinate(150, 100, 0)))
    local readyBeforeClear = #ready
    env.shortestPath.ClearPath()
    hold = false
    env:Tick(1)
    assert(#ready == readyBeforeClear, "cleared pending jobs must not publish completion")
    planner.Start, planner.Step = originalStart, originalStep
end
env:RestoreItems()
env.shortestPath.Events.RouteStarted.Unsubscribe(started)
env.shortestPath.Events.RouteReady.Unsubscribe(completed)
env.shortestPath.Events.RouteCleared.Unsubscribe(cleared)
print("main item_api tests passed")

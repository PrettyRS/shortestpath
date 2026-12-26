package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")
local Fixture = {}

function Fixture.NeighborMask(x, z, level)
    return Collision.NeighborMask(x, z, level)
end

function Fixture.OpenMask()
    return 0xFF
end

function Fixture.Finish(job, maxSteps, budget)
    for _ = 1, maxSteps do
        local route, routeError, done = RoutePlanner.Step(job, budget)
        assert(not routeError, routeError)
        if done then return assert(route) end
    end
    error("route did not finish within the step bound")
end

return Fixture

local Collision = require("src/collision/grid")
local Area = {}
local STRIDE = 16384
local DX = { -1, 1, 0, 0, -1, 1, -1, 1 }
local DZ = { 0, 0, -1, 1, -1, -1, 1, 1 }

function Area.Start(x, z, level, options)
    local key = x * STRIDE + z
    return {
        level = level,
        maxSteps = options.maxSteps,
        maxTiles = options.maxTiles,
        context = Collision.NewContext("static"),
        queue = { key },
        head = 1,
        tail = 1,
        distances = { [key] = 0 },
        tiles = { { x = x, z = z, level = level, distance = 0 } },
    }
end

local function finish(job, truncated)
    job.result = { tiles = job.tiles, truncated = truncated }
    job.tiles, job.queue, job.distances, job.context = nil, nil, nil, nil
    return job.result, nil, true
end

function Area.Step(job, budget)
    if job.result then return job.result, nil, true end
    local processed = 0
    while job.head <= job.tail and processed < budget do
        local key = job.queue[job.head]
        job.queue[job.head] = nil
        job.head = job.head + 1
        processed = processed + 1
        local x, z = key // STRIDE, key % STRIDE
        local distance = job.distances[key]
        if distance < job.maxSteps then
            local mask = Collision.NeighborMask(x, z, job.level, job.context)
            for direction = 1, 8 do
                if mask & (1 << (direction - 1)) ~= 0 then
                    local nextX, nextZ = x + DX[direction], z + DZ[direction]
                    if nextX >= 0 and nextX <= 8191 and nextZ >= 0 and nextZ <= 16383 then
                        local nextKey = nextX * STRIDE + nextZ
                        if job.distances[nextKey] == nil then
                            if #job.tiles == job.maxTiles then return finish(job, true) end
                            job.distances[nextKey] = distance + 1
                            job.tail = job.tail + 1
                            job.queue[job.tail] = nextKey
                            job.tiles[#job.tiles + 1] = {
                                x = nextX,
                                z = nextZ,
                                level = job.level,
                                distance = distance + 1,
                            }
                        end
                    end
                end
            end
        end
    end
    if job.head > job.tail then return finish(job, false) end
    return nil, nil, false
end

return Area

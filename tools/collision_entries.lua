-- Offline reachability inputs. Load the same transport tables as the plugin,
-- without evaluating player-specific availability or loading client APIs.
package.path = "./?.lua;./?/init.lua;" .. package.path

local seeds, edges = {}, {}
local function seed(x, z, level)
    assert(math.type(x) == "integer" and math.type(z) == "integer"
        and math.type(level) == "integer" and level >= 0 and level < 4,
        "invalid collision entry point")
    seeds[string.format("S %d %d %d", x, z, level)] = true
end

local function edge(x, z, level, toX, toZ, toLevel)
    seed(x, z, level)
    seed(toX, toZ, toLevel)
    edges[string.format("E %d %d %d %d %d %d", x, z, level, toX, toZ, toLevel)] = true
end

local configuredLinks = require("data/curated/links")
local suppressed = {}
for _, row in ipairs(configuredLinks.suppressions or {}) do
    suppressed[table.concat(row, ":")] = true
end
local function transport(x, z, level, toX, toZ, toLevel)
    if not suppressed[table.concat({ x, z, level, toX, toZ, toLevel }, ":")] then
        edge(x, z, level, toX, toZ, toLevel)
    end
end
for _, row in ipairs(require("src/map_transport_data").Load()) do
    transport(row[1], row[2], row[3], row[4], row[5], row[6])
end
for _, rows in ipairs({ require("data/generated/map_links"), configuredLinks.additions or {} }) do
    for _, row in ipairs(rows) do
        transport(row[2], row[3], row[4], row[6], row[7], row[8])
    end
end

-- Providers expose their destination/route tables. Include all named origins,
-- arrivals and intermediate transitions, regardless of unlock requirements.
local visited = {}
local coordinatePrefixes = { "origin", "destination", "landing", "route" }
local function coordinates(value)
    if type(value) ~= "table" or visited[value] then return end
    visited[value] = true
    if value.x and value.z then seed(value.x, value.z, value.level or 0) end
    for _, prefix in ipairs(coordinatePrefixes) do
        local x, z = value[prefix .. "X"], value[prefix .. "Z"]
        if x and z then seed(x, z, value[prefix .. "Level"] or value.level or 0) end
    end
    for _, child in pairs(value) do coordinates(child) end
end
for _, provider in ipairs(require("src/transports/catalog")) do
    coordinates(provider)
    if provider.ResolveDestination then
        for _, destination in ipairs(provider.destinations or {}) do
            for _, toggle in ipairs({ 0, 1 }) do
                coordinates(provider.ResolveDestination(destination, { maxGuildTeleportToggle = toggle }))
            end
        end
    end
end

-- Retention includes both locked and unlocked corridors; runtime requirements
-- are still enforced by collision.lua. Expand every corridor tile, not just
-- its endpoints, so blocked bridge decks are not removed.
local overrides = require("data/curated/collision")
for _, rows in ipairs({ overrides.always or {}, overrides.conditional or {} }) do
    for _, row in ipairs(rows) do
        local x, z, level, toX, toZ, toLevel = table.unpack(row, 1, 6)
        assert(level == toLevel and (x == toX or z == toZ), "invalid collision corridor")
        local dx = toX == x and 0 or (toX > x and 1 or -1)
        local dz = toZ == z and 0 or (toZ > z and 1 or -1)
        seed(x, z, level)
        while x ~= toX or z ~= toZ do
            edge(x, z, level, x + dx, z + dz, level)
            edge(x + dx, z + dz, level, x, z, level)
            x, z = x + dx, z + dz
        end
    end
end

for _, row in ipairs(require("data/curated/reachability").seeds) do
    seed(row[1], row[2], row[3])
end
local lines = {}
for line in pairs(seeds) do lines[#lines + 1] = line end
for line in pairs(edges) do lines[#lines + 1] = line end
table.sort(lines)
for _, line in ipairs(lines) do print(line) end

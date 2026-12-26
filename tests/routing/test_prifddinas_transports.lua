package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local RoutePlanner = require("src/routing/planner")
local FairyRings = require("src/transports/fairy_rings")
local SpiritTrees = require("src/transports/spirit_trees")
local Standard = require("src/transports/standard_spellbook")
local directions = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }

local function walkableNear(x, z, level)
    for radius = 0, 4 do
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    local px, pz = x + dx, z + dz
                    for _, direction in ipairs(directions) do
                        local nx, nz = px + direction[1], pz + direction[2]
                        if Collision.CanStep(nx, nz, px, pz, level) and Collision.CanStep(px, pz, nx, nz, level) then
                            return { x = px, z = pz, level = level }
                        end
                    end
                end
            end
        end
    end
    error(("no walkable tile near (%d,%d,%d)"):format(x, z, level))
end

local function plan(from, target, options, expectedID, expectedName)
    options.useLodestones = true
    options.unlockedLodestones = { Prifddinas = true }
    options.useSpellbookTeleports = options.useSpellbookTeleports == true
    options.useSpiritTrees = options.useSpiritTrees == true
    options.useFairyRings = options.useFairyRings == true
    options.useBoatTransports, options.useCharterShips = false, false
    options.useItemTeleports, options.useOrthenDevices, options.useMagicCarpets = false, false, false
    options.maxVisitedTiles = 20000
    options.neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end
    local job = assert(RoutePlanner.Start(from.x, from.z, from.level, target.x, target.z, target.level, options))
    assert(
        job.transport and job.transport.id == expectedID and job.transport.name == expectedName,
        ("expected %s:%s, got %s:%s"):format(
            expectedID,
            expectedName,
            tostring(job.transport and job.transport.id),
            tostring(job.transport and job.transport.name)
        )
    )
    for _ = 1, 128 do
        local route, err, done = RoutePlanner.Step(job, 256)
        assert(not err, err)
        if done then
            local last = assert(route and route[#route], "missing route")
            assert(
                last.x == target.x and last.z == target.z and last.level == target.level,
                "the selected transport must reach the requested tile and plane"
            )
            local used = false
            for i = 2, #route do
                local before, after = route[i - 1], route[i]
                if after.transition then
                    used = used or after.transition.transportID == expectedID
                else
                    assert(
                        before.level == after.level
                            and Collision.CanStep(before.x, before.z, after.x, after.z, after.level),
                        "walking around the transport must obey real collision"
                    )
                end
            end
            assert(used, "the completed route must contain the selected transport transition")
            return
        end
    end
    error("Prifddinas transport route exceeded its scoped search budget")
end

local edgeville = walkableNear(3132, 3496, 0)
local amlodd = walkableNear(2133, 3369, 1)
local ringQuests = {
    ["A Fairy Tale III - Battle at Ork's Rift"] = true,
    ["Plague's End"] = true,
}
plan(edgeville, amlodd, { useFairyRings = true, completedQuests = ringQuests }, "fairy_rings", "DKR to DJS")
plan(amlodd, edgeville, { useFairyRings = true, completedQuests = ringQuests }, "fairy_rings", "DJS to DKR")
for _, source in
    ipairs(FairyRings.GetSources({
        options = {
            completedQuests = { ["A Fairy Tale III - Battle at Ork's Rift"] = true },
        },
    }))
do
    assert(
        source.transport.originCode ~= "DJS" and source.transport.destinationCode ~= "DJS",
        "DJS must remain unavailable without Plague's End"
    )
end

local exchange = walkableNear(3189, 3511, 0)
local crwys = walkableNear(2279, 3371, 1)
local treeOptions = {
    useSpiritTrees = true,
    completedQuests = { ["Tree Gnome Village"] = true, ["The Path of Glouphrie"] = true },
    availableSpiritTrees = { Prifddinas = true },
}
plan(exchange, crwys, treeOptions, "spirit_trees", "Grand Exchange to Prifddinas")
plan(crwys, exchange, treeOptions, "spirit_trees", "Prifddinas to Grand Exchange")
for _, source in
    ipairs(SpiritTrees.GetSources({
        options = {
            completedQuests = treeOptions.completedQuests,
            availableSpiritTrees = {},
        },
    }))
do
    assert(
        source.transport.name:sub(-#" to Prifddinas") ~= " to Prifddinas",
        "the Prifddinas tree must not be a destination without its unlock"
    )
end

local varrock = walkableNear(3213, 3376, 0)
for toggle = 0, 1 do
    local landing = Standard.ResolveDestination({ name = "Max Guild Teleport" }, {
        maxGuildTeleportToggle = toggle,
    })
    local guild = walkableNear(landing.x, landing.z, landing.level)
    plan(varrock, guild, {
        useSpellbookTeleports = true,
        availableSpellbookTeleports = { ["Max Guild Teleport"] = true },
        maxGuildTeleportToggle = toggle,
    }, "standard_spellbook", "Max Guild Teleport")
end
local unavailable = Standard.GetSources({ options = { availableSpellbookTeleports = {} } })
for _, source in ipairs(unavailable) do
    assert(source.transport.name ~= "Max Guild Teleport", "unknown spells must remain unavailable")
end

print("Prifddinas fairy-ring, spirit-tree and Max Guild real-collision routes passed")

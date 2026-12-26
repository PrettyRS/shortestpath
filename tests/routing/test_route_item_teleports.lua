package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local MapLinks = require("src/map_links/links")
local RoutePlanner = require("src/routing/planner")
local FairyRings = require("src/transports/fairy_rings")

local function testItemRoutes()
    local function options(key, threshold, cost)
        return {
            useLodestones = false,
            useSpellbookTeleports = false,
            useBoatTransports = false,
            useSpiritTrees = false,
            useFairyRings = false,
            useOrthenDevices = false,
            useMagicCarpets = false,
            useItemTeleports = true,
            availableItemTeleports = { [key] = true },
            minimumTeleportDistance = threshold or 0,
            transportTimes = { item_teleports = cost or 1 },
            neighborMask = function(x, z, level) return Collision.NeighborMask(x, z, level) end,
        }
    end
    local function finish(job)
        for _ = 1, 64 do
            local nodes, routeError, done = RoutePlanner.Step(job, 256)
            assert(not routeError, routeError)
            if done then return assert(nodes) end
        end
        error("item route did not finish")
    end
    local dx, dz = { -1, 1, 0, 0, -1, 1, -1, 1 }, { 0, 0, -1, 1, -1, -1, 1, 1 }
    local function walkingNeighbor(x, z, level)
        local mask = Collision.NeighborMask(x, z, level)
        assert(mask ~= 0, string.format("landing %d,%d,%d cannot start walking", x, z, level))
        local direction = 1
        while mask & (1 << (direction - 1)) == 0 do
            direction = direction + 1
        end
        return x + dx[direction], z + dz[direction]
    end
    do
        local key = "item:lumbridge_teleport:lumbridge"
        local job = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key)))
        assert(job.transport and job.transport.id == "item_teleports")
        local nodes = finish(job)
        assert(
            nodes[2].transition.name == "Lumbridge"
                and nodes[2].transition.itemTeleportKey == key
                and nodes[2].transition.instruction == "Break Lumbridge teleport to Lumbridge"
                and #nodes > 2
                and nodes[#nodes].x == 3221,
            "a real-collision tablet route must preserve its key, instruction and walking suffix"
        )
        local equal = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 128)))
        assert(not equal.transport, "items must be excluded at the exact minimum-distance boundary")
        local above = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 127)))
        assert(above.transport and above.transport.id == "item_teleports")
        local expensive = assert(RoutePlanner.Start(3213, 3376, 0, 3221, 3248, 0, options(key, 0, 1000)))
        assert(not expensive.transport, "walking must remain preferable when cheaper")
    end
    local kinshipKey = "item:ring_of_kinship:daemonheim"
    local kinshipX, kinshipZ = walkingNeighbor(3442, 3694, 0)
    local special = assert(RoutePlanner.Start(3213, 3376, 0, kinshipX, kinshipZ, 0, options(kinshipKey)))
    assert(special.transport and special.transport.id == "item_teleports")
    assert(
        finish(special)[2].transition.itemTeleportKey == kinshipKey,
        "a specialised equipment route must work with real collision and topology"
    )
    local provider = require("src/transports/item_teleports")
    local families = {}
    for _, family in ipairs(provider.families) do
        families[family.id] = family
    end
    local function hasLanding(familyID, x, z, level)
        for _, destination in ipairs(families[familyID].destinations) do
            if destination.x == x and destination.z == z and destination.level == level then return true end
        end
        return false
    end
    local miscellaniaRings = {}
    for _, ring in ipairs(FairyRings.destinations) do
        if ring.code == "CIP" or ring.code == "DLQ" then miscellaniaRings[#miscellaniaRings + 1] = ring end
    end
    local fairyTargetX, fairyTargetZ = walkingNeighbor(3423, 3016, 0)
    local function verifyMiscellaniaAccess(key)
        local routeOptions = options(key)
        routeOptions.useFairyRings = true
        routeOptions.fairyRingAccess = true
        routeOptions.fairyRingDestinations = miscellaniaRings
        routeOptions.completedQuests = { ["The Fremennik Trials"] = true }
        local accessJob = assert(RoutePlanner.Start(3213, 3376, 0, fairyTargetX, fairyTargetZ, 0, routeOptions))
        local accessNodes = finish(accessJob)
        assert(
            accessNodes[2].transition.itemTeleportKey == key and accessNodes[2].level == 1,
            "luck-ring access must land upstairs in Miscellania, including Passage-stored rings"
        )
        local openedThroneDoor, descended, usedFairyRing = false, false, false
        for _, node in ipairs(accessNodes) do
            local transition = node.transition
            if transition and transition.kind == "Open Throne Room Door" then
                openedThroneDoor = true
            elseif transition and transition.originLevel == 1 and transition.destinationLevel == 0 then
                assert(openedThroneDoor, "the route must leave the throne room before descending")
                descended = true
            elseif transition and transition.kind == "Fairy ring" then
                assert(
                    descended and transition.name == "CIP to DLQ",
                    "the route must descend from the throne room before using CIP"
                )
                usedFairyRing = true
            end
        end
        assert(usedFairyRing, "the corrected upstairs landing must still support genuine fairy-ring access")
    end
    for _, familyID in ipairs({
        "ring_of_wealth",
        "ring_of_fortune",
        "luck_of_the_dwarves",
        "hazelmeres_signet_ring",
    }) do
        assert(hasLanding(familyID, 2508, 3861, 1), familyID .. " must land in the upstairs throne room")
        verifyMiscellaniaAccess("item:" .. familyID .. ":miscellania")
    end
    verifyMiscellaniaAccess("passage:red:1:ring_of_wealth:miscellania")
    assert(
        hasLanding("miscellania_teleport", 2513, 3860, 0),
        "the separate Miscellania scroll must retain its ground-level landing"
    )
    assert(hasLanding("ferocious_ring", 1738, 5312, 1), "Kuradal must retain the normalized source plane")
    local fremennik
    for _, destination in ipairs(families.ring_of_slaying.destinations) do
        if destination.x == 2792 and destination.z == 3615 then fremennik = destination end
    end
    assert(fremennik)
    local accessKey = "item:ring_of_slaying:" .. fremennik.id
    local boatOptions = options(accessKey)
    boatOptions.useBoatTransports = true
    boatOptions.completedQuests = { ["The Fremennik Trials"] = true }
    local boat = assert(RoutePlanner.Start(3213, 3376, 0, 2580, 3853, 0, boatOptions))
    assert(
        boat.transport and boat.transport.id == "boats" and boat.legs[1].transition.itemTeleportKey == accessKey,
        "preassembled boat access plans must retain the originless item access key"
    )
    local function verifyLanding(family, destination)
        local x, z, level = destination.x, destination.z, destination.level
        local label = family.id .. ":" .. destination.id
        local targetX, targetZ = walkingNeighbor(x, z, level)
        local key = "item:" .. family.id .. ":" .. destination.id
        local routeOptions = options(key)
        routeOptions.maxVisitedTiles = 256
        local job, routeError = RoutePlanner.Start(0, 0, 0, targetX, targetZ, level, routeOptions)
        assert(job, label .. ": " .. tostring(routeError))
        assert(job.transport and job.transport.itemTeleportKey == key, label .. " cannot supply a usable source")
        local nodes = finish(job)
        assert(
            nodes[2].transition.itemTeleportKey == key and #nodes >= 3,
            label .. " must support a real post-landing walking suffix"
        )
    end
    for _, family in ipairs(provider.families) do
        for _, destination in ipairs(family.destinations) do
            local x, z, level = destination.x, destination.z, destination.level
            assert(Collision.HasMapSquare(x, z), family.id .. ":" .. destination.id .. " lacks collision")
            local usable = false
            for offsetX = -2, 2 do
                for offsetZ = -2, 2 do
                    if
                        MapLinks.FeatureAt(x + offsetX, z + offsetZ, level)
                        and Collision.NeighborMask(x + offsetX, z + offsetZ, level) ~= 0
                    then
                        usable = true
                    end
                end
            end
            assert(usable, family.id .. ":" .. destination.id .. " lacks normal endpoint topology")
            verifyLanding(family, destination)
        end
    end
end
testItemRoutes()

print("route item_teleports tests passed")

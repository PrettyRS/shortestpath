local BoatRoutes = {}

local function route(name, origin, destination, options)
    options = options or {}
    return {
        name = name,
        originName = origin.name,
        destinationName = destination.name,
        originX = origin.x,
        originZ = origin.z,
        originLevel = origin.level or 0,
        x = destination.x,
        z = destination.z,
        level = destination.level or 0,
        instruction = options.instruction,
        kind = options.kind or "Boat",
        fare = options.fare,
        requiredQuests = options.requiredQuests,
        requiredStartedQuests = options.requiredStartedQuests,
        requiredAchievement = options.requiredAchievement,
        requiredAchievements = options.requiredAchievements,
        family = options.family,
        interactionRadius = options.interactionRadius,
        interactionTargetBlocked = options.interactionTargetBlocked,
        instructionRadius = options.instructionRadius,
        featurelessWalkingRadius = options.featurelessWalkingRadius,
        landingX = options.landingX,
        landingZ = options.landingZ,
        transitions = options.transitions,
    }
end

local portSarimFerry = { name = "Port Sarim", x = 3028, z = 3216 }
local musaPointFerry = { name = "Musa Point", x = 2956, z = 3146 }
local portSarimLorris = { name = "Port Sarim", x = 3028, z = 3221 }
local wendlewickHarbour = { name = "Wendlewick", x = 3387, z = 1530 }
local eastArdougne = { name = "East Ardougne", x = 2686, z = 3275 }
local brimhavenFerry = { name = "Brimhaven", x = 2772, z = 3234 }
local portSarimPestControl = { name = "Port Sarim", x = 3041, z = 3202 }
local voidKnightsOutpost = { name = "Void Knights' Outpost", x = 2658, z = 2657 }
local portSarimArc = { name = "Port Sarim", x = 3053, z = 3247 }
local waiko = { name = "Waiko", x = 1822, z = 11615 }
local grandTree = { name = "Grand Tree", x = 2484, z = 3486, level = 1 }
local gliderHangar = { name = "Gnome glider hangar", x = 2648, z = 4519 }
local crashIsland = { name = "Crash Island", x = 2893, z = 2724 }
local apeAtoll = { name = "Ape Atoll", x = 2800, z = 2709 }
local rellekkaWaterbirth = { name = "Rellekka", x = 2620, z = 3686 }
local waterbirthIsland = { name = "Waterbirth Island", x = 2546, z = 3759 }
local rellekkaMiscellania = { name = "Rellekka", x = 2629, z = 3693 }
local miscellania = { name = "Miscellania", x = 2580, z = 3853 }
local rellekkaFremennikIsles = { name = "Rellekka", x = 2644, z = 3709 }
local neitiznot = { name = "Neitiznot", x = 2311, z = 3781 }
local jatizso = { name = "Jatizso", x = 2421, z = 3781 }
local rellekkaEasternBoats = { name = "Rellekka eastern pier", x = 2707, z = 3736 }
local iceberg = { name = "Iceberg", x = 2660, z = 3989, level = 1 }
local mammothIceberg = { name = "Mammoth iceberg", x = 2462, z = 3993, level = 1 }
local burghDeRottBoat = { name = "Burgh de Rott", x = 3525, z = 3170 }
local meiyerditchBoat = { name = "Meiyerditch", x = 3605, z = 3161, level = 1 }
local icyeneGraveyardBoat = { name = "Icyene Graveyard", x = 3674, z = 3170 }
local portPhasmatysBillTeach = {
    name = "Port Phasmatys (Bill Teach's ship)",
    x = 3712, z = 3496, level = 1,
}
local mosLeHarmlessBillTeach = {
    name = "Mos Le'Harmless (Bill Teach's ship)",
    x = 3684, z = 2950, level = 1,
}
local portPhasmatysPiratePete = {
    name = "Port Phasmatys (Pirate Pete)", x = 3680, z = 3536,
}
local braindeathIsland = {
    name = "Braindeath Island", x = 2162, z = 5114, level = 1,
}
local portPhasmatysGhostCaptain = {
    name = "Port Phasmatys (Ghost Captain)", x = 3703, z = 3487,
}
local dragontoothIsland = {
    name = "Dragontooth Island", x = 3792, z = 3560,
}

-- Havenhythe is a copied map region; these are its source-world coordinates.
local havenhytheCanoes = {
    {
        name = "Wendlewick (Burnt Lobster Tavern)",
        x = 3483, z = 1504, landingX = 3484, landingZ = 1504,
        repairVar = "havenhythe_boat_station_wendlewick_west_state",
    },
    {
        name = "Wendlewick (Farm)",
        x = 3650, z = 1560, landingX = 3650, landingZ = 1559,
        repairVar = "havenhythe_boat_station_wendlewick_east_state",
    },
    {
        name = "Wendlewick (Grotto)",
        x = 3600, z = 1353, landingX = 3600, landingZ = 1354,
        repairVar = "havenhythe_boat_station_wendlewick_southeast_state",
    },
    {
        name = "Amberfell",
        x = 3763, z = 1580, landingX = 3763, landingZ = 1581,
        repairVar = "havenhythe_boat_station_amberfell_east_state",
    },
    {
        name = "Heathervein", x = 3899, z = 1640,
        repairVar = "havenhythe_boat_station_heathervein_state",
    },
    {
        name = "Linbog", x = 3886, z = 1492,
        repairVar = "havenhythe_boat_station_linbog_state",
    },
}
BoatRoutes.canoeStations = havenhytheCanoes

BoatRoutes.routes = {
    -- Starting Visions alone is insufficient: Lorris must first be convinced.
    -- Completion is verified; availableBoatRoutes can supply a known earlier unlock.
    route("Port Sarim to Wendlewick", portSarimLorris, wendlewickHarbour, {
        requiredQuests = { "Visions of Havenhythe" }, fare = 30,
        interactionRadius = 2,
        instruction = "Travel with Captain Lorris to Havenhythe (30 coins)",
    }),
    route("Wendlewick to Port Sarim", wendlewickHarbour, portSarimLorris, {
        requiredQuests = { "Visions of Havenhythe" }, fare = 30,
        interactionRadius = 2,
        instruction = "Travel with Captain Lorris to Port Sarim (30 coins)",
    }),
    route("Port Sarim to Musa Point", portSarimFerry, musaPointFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay fare for the boat to Musa Point",
    }),
    route("Musa Point to Port Sarim", musaPointFerry, portSarimFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay fare for the boat to Port Sarim",
    }),
    route("East Ardougne to Brimhaven", eastArdougne, brimhavenFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay Captain Barnaby for the boat to Brimhaven",
    }),
    route("Brimhaven to East Ardougne", brimhavenFerry, eastArdougne, {
        fare = 30,
        family = "ferry",
        instruction = "Pay Captain Barnaby for the boat to East Ardougne",
    }),
    route("Rellekka to Waterbirth Island", rellekkaWaterbirth,
        waterbirthIsland, {
            fare = 1000,
            family = "fremennik",
            instruction = "Travel with Jarvald to Waterbirth Island",
        }),
    route("Waterbirth Island to Rellekka", waterbirthIsland,
        rellekkaWaterbirth, {
            family = "fremennik",
            instruction = "Travel with Jarvald to Rellekka",
        }),
    route("Rellekka to Miscellania", rellekkaMiscellania, miscellania, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Trials" },
        instruction = "Travel with the Sailor to Miscellania",
    }),
    route("Miscellania to Rellekka", miscellania, rellekkaMiscellania, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Trials" },
        instruction = "Travel with the Sailor to Rellekka",
    }),
    route("Rellekka to Neitiznot", rellekkaFremennikIsles, neitiznot, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Maria Gunnars to Neitiznot",
    }),
    route("Neitiznot to Rellekka", neitiznot, rellekkaFremennikIsles, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Maria Gunnars to Rellekka",
    }),
    route("Rellekka to Jatizso", rellekkaFremennikIsles, jatizso, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Mord Gunnars to Jatizso",
    }),
    route("Jatizso to Rellekka", jatizso, rellekkaFremennikIsles, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Mord Gunnars to Rellekka",
    }),
    route("Rellekka to Iceberg", rellekkaEasternBoats, iceberg, {
        family = "rellekka_eastern_boats",
        requiredStartedQuests = { "Cold War" },
        instruction = "Choose Travel-Iceberg on the small boat",
    }),
    route("Iceberg to Rellekka", iceberg, rellekkaEasternBoats, {
        family = "rellekka_eastern_boats",
        requiredStartedQuests = { "Cold War" },
        instruction = "Travel on the small boat to Rellekka",
    }),
    route("Rellekka to Mammoth iceberg", rellekkaEasternBoats,
        mammothIceberg, {
            family = "rellekka_eastern_boats",
            instruction = "Choose Travel-Mammoths on the Fremennik ship",
        }),
    route("Mammoth iceberg to Rellekka", mammothIceberg,
        rellekkaEasternBoats, {
            family = "rellekka_eastern_boats",
            instruction = "Travel on the Fremennik ship to Rellekka",
        }),
    route("Port Sarim to Void Knights' Outpost",
        portSarimPestControl, voidKnightsOutpost, {
            family = "pest_control",
            instruction = "Travel with the Squire to Void Knights' Outpost",
        }),
    route("Void Knights' Outpost to Port Sarim",
        voidKnightsOutpost, portSarimPestControl, {
            family = "pest_control",
            instruction = "Travel with the Squire to Port Sarim",
        }),
    route("Port Sarim to Waiko", portSarimArc, waiko, {
        family = "arc",
        requiredQuests = { "Impressing the Locals" },
        instruction = "Travel with Quartermaster Gully to Waiko",
    }),
    route("Waiko to Port Sarim", waiko, portSarimArc, {
        family = "arc",
        requiredQuests = { "Impressing the Locals" },
        instruction = "Travel with Quartermaster Gully to Port Sarim",
    }),
    route("Grand Tree to Crash Island", grandTree, crashIsland, {
        kind = "Glider",
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "NPC travel",
                name = "Grand Tree to Gnome glider hangar",
                instruction = "Travel with Daero to the Gnome glider hangar",
                originX = grandTree.x, originZ = grandTree.z,
                originLevel = grandTree.level,
                destinationX = gliderHangar.x, destinationZ = gliderHangar.z,
                destinationLevel = gliderHangar.level or 0,
            },
            {
                kind = "Glider",
                name = "Gnome glider hangar to Crash Island",
                instruction = "Travel with Waydar to Crash Island",
                originX = gliderHangar.x, originZ = gliderHangar.z,
                originLevel = gliderHangar.level or 0,
                destinationX = crashIsland.x, destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
        },
        instruction = "Travel with Daero, then Waydar, to Crash Island",
    }),
    route("Crash Island to Grand Tree", crashIsland, grandTree, {
        kind = "Glider",
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Fly with Waydar back to the Grand Tree",
    }),
    route("Crash Island to Ape Atoll", crashIsland, apeAtoll, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Travel with Lumdo to Ape Atoll",
    }),
    route("Ape Atoll to Crash Island", apeAtoll, crashIsland, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Travel with Lumdo to Crash Island",
    }),
    route("Grand Tree to Ape Atoll via Crash Island", grandTree, apeAtoll, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "NPC travel",
                name = "Grand Tree to Gnome glider hangar",
                instruction = "Travel with Daero to the Gnome glider hangar",
                originX = grandTree.x, originZ = grandTree.z,
                originLevel = grandTree.level,
                destinationX = gliderHangar.x, destinationZ = gliderHangar.z,
                destinationLevel = gliderHangar.level or 0,
            },
            {
                kind = "Glider",
                name = "Gnome glider hangar to Crash Island",
                instruction = "Travel with Waydar to Crash Island",
                originX = gliderHangar.x, originZ = gliderHangar.z,
                originLevel = gliderHangar.level or 0,
                destinationX = crashIsland.x, destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
            {
                kind = "Boat",
                name = "Crash Island to Ape Atoll",
                instruction = "Travel with Lumdo to Ape Atoll",
                originX = crashIsland.x, originZ = crashIsland.z,
                originLevel = crashIsland.level or 0,
                destinationX = apeAtoll.x, destinationZ = apeAtoll.z,
                destinationLevel = apeAtoll.level or 0,
            },
        },
        instruction = "Travel via the glider hangar and Crash Island to Ape Atoll",
    }),
    route("Ape Atoll to Grand Tree via Crash Island", apeAtoll, grandTree, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "Boat",
                name = "Ape Atoll to Crash Island",
                instruction = "Travel with Lumdo to Crash Island",
                originX = apeAtoll.x, originZ = apeAtoll.z,
                originLevel = apeAtoll.level or 0,
                destinationX = crashIsland.x, destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
            {
                kind = "Glider",
                name = "Crash Island to Grand Tree",
                instruction = "Fly with Waydar back to the Grand Tree",
                originX = crashIsland.x, originZ = crashIsland.z,
                originLevel = crashIsland.level or 0,
                destinationX = grandTree.x, destinationZ = grandTree.z,
                destinationLevel = grandTree.level,
            },
        },
        instruction = "Take Lumdo's boat to Crash Island, then fly to the Grand Tree",
    }),
    route("Burgh de Rott to Meiyerditch", burghDeRottBoat,
        meiyerditchBoat, {
            family = "myreque_boat",
            requiredQuests = { "The Darkness of Hallowvale" },
            instruction = "Board the boat and travel to Meiyerditch",
        }),
    route("Meiyerditch to Burgh de Rott", meiyerditchBoat,
        burghDeRottBoat, {
            family = "myreque_boat",
            requiredQuests = { "The Darkness of Hallowvale" },
            instruction = "Board the boat and travel to Burgh de Rott",
        }),
    route("Burgh de Rott to Icyene Graveyard", burghDeRottBoat,
        icyeneGraveyardBoat, {
            family = "myreque_boat",
            requiredStartedQuests = { "The Lord of Vampyrium" },
            instruction = "Board the boat and travel to Icyene Graveyard",
        }),
    route("Icyene Graveyard to Burgh de Rott", icyeneGraveyardBoat,
        burghDeRottBoat, {
            family = "myreque_boat",
            requiredStartedQuests = { "The Lord of Vampyrium" },
            instruction = "Board the boat and travel to Burgh de Rott",
        }),
    route("Port Phasmatys to Mos Le'Harmless with Bill Teach",
        portPhasmatysBillTeach, mosLeHarmlessBillTeach, {
            family = "bill_teach",
            requiredQuests = { "Cabin Fever" },
            instruction = "Travel with Bill Teach to Mos Le'Harmless",
        }),
    route("Mos Le'Harmless to Port Phasmatys with Bill Teach",
        mosLeHarmlessBillTeach, portPhasmatysBillTeach, {
            family = "bill_teach",
            requiredQuests = { "Cabin Fever" },
            instruction = "Travel with Bill Teach to Port Phasmatys",
        }),
    route("Port Phasmatys to Braindeath Island with Pirate Pete",
        portPhasmatysPiratePete, braindeathIsland, {
            family = "pirate_pete",
            requiredStartedQuests = { "Rum Deal" },
            instruction = "Travel with Pirate Pete to Braindeath Island",
        }),
    route("Braindeath Island to Port Phasmatys with Pirate Pete",
        braindeathIsland, portPhasmatysPiratePete, {
            family = "pirate_pete",
            requiredStartedQuests = { "Rum Deal" },
            instruction = "Travel with Pirate Pete to Port Phasmatys",
        }),
    route("Port Phasmatys to Dragontooth Island with the Ghost Captain",
        portPhasmatysGhostCaptain, dragontoothIsland, {
            family = "ghost_captain",
            instruction = "Travel with the Ghost Captain to Dragontooth Island",
        }),
    route("Dragontooth Island to Port Phasmatys with the Ghost Captain",
        dragontoothIsland, portPhasmatysGhostCaptain, {
            family = "ghost_captain",
            instruction = "Travel with the Ghost Captain to Port Phasmatys",
        }),
}

local function endpointKey(x, z, level)
    return table.concat({ x, z, level or 0 }, ":")
end

local function appendUnique(target, seen, values)
    for _, value in ipairs(values or {}) do
        if not seen[value] then
            seen[value] = true
            target[#target + 1] = value
        end
    end
end

local function routeTransition(routeData)
    return {
        kind = routeData.kind,
        name = routeData.name,
        instruction = routeData.instruction,
        originX = routeData.originX,
        originZ = routeData.originZ,
        originLevel = routeData.originLevel,
        destinationX = routeData.x,
        destinationZ = routeData.z,
        destinationLevel = routeData.level,
        interactionRadius = routeData.interactionRadius,
        instructionRadius = routeData.instructionRadius,
        landingX = routeData.landingX,
        landingZ = routeData.landingZ,
    }
end

-- Complete a directed transport family with shortest multi-hop journeys. Only
-- direct services are used as graph edges, so generated routes never recurse
-- through other generated routes.
local function completeTransportNetwork(routes, family)
    local edgesByOrigin = {}
    local directPairs = {}
    local originKeys = {}
    local originRouteByKey = {}
    local generatedPairs = {}
    for _, routeData in ipairs(routes) do
        if routeData.family == family and not routeData.transitions then
            local originKey = endpointKey(
                routeData.originX, routeData.originZ, routeData.originLevel)
            local destinationKey = endpointKey(
                routeData.x, routeData.z, routeData.level)
            local edges = edgesByOrigin[originKey] or {}
            edgesByOrigin[originKey] = edges
            edges[#edges + 1] = routeData
            if not originRouteByKey[originKey] then
                originRouteByKey[originKey] = routeData
                originKeys[#originKeys + 1] = originKey
            end
            directPairs[originKey .. ">" .. destinationKey] = true
        end
    end

    for _, startKey in ipairs(originKeys) do
        local firstRoute = originRouteByKey[startKey]
        local queue = { { key = startKey, path = {} } }
        local queueHead = 1
        local visited = { [startKey] = true }
        while queueHead <= #queue do
            local current = queue[queueHead]
            queueHead = queueHead + 1
            for _, edge in ipairs(edgesByOrigin[current.key] or {}) do
                local destinationKey = endpointKey(edge.x, edge.z, edge.level)
                if not visited[destinationKey] then
                    visited[destinationKey] = true
                    local path = {}
                    for _, segment in ipairs(current.path) do
                        path[#path + 1] = segment
                    end
                    path[#path + 1] = edge
                    queue[#queue + 1] = { key = destinationKey, path = path }

                    if #path > 1
                        and not directPairs[startKey .. ">" .. destinationKey]
                        and not generatedPairs[startKey .. ">" .. destinationKey] then
                        generatedPairs[startKey .. ">" .. destinationKey] = true
                        local quests, started, achievements = {}, {}, {}
                        local seenQuests, seenStarted, seenAchievements = {}, {}, {}
                        local transitions = {}
                        local via = {}
                        for index, segment in ipairs(path) do
                            appendUnique(quests, seenQuests, segment.requiredQuests)
                            appendUnique(started, seenStarted,
                                segment.requiredStartedQuests)
                            appendUnique(achievements, seenAchievements,
                                segment.requiredAchievements)
                            if segment.requiredAchievement then
                                appendUnique(achievements, seenAchievements,
                                    { segment.requiredAchievement })
                            end
                            transitions[#transitions + 1] = routeTransition(segment)
                            if index < #path then via[#via + 1] = segment.destinationName end
                        end
                        local lastRoute = path[#path]
                        routes[#routes + 1] = route(
                            firstRoute.originName .. " to "
                                .. lastRoute.destinationName .. " via "
                                .. table.concat(via, " and "),
                            {
                                name = firstRoute.originName,
                                x = firstRoute.originX,
                                z = firstRoute.originZ,
                                level = firstRoute.originLevel,
                            },
                            {
                                name = lastRoute.destinationName,
                                x = lastRoute.x,
                                z = lastRoute.z,
                                level = lastRoute.level,
                            },
                            {
                                family = family,
                                requiredQuests = quests,
                                requiredStartedQuests = started,
                                requiredAchievements = achievements,
                                transitions = transitions,
                                instruction = "Travel to "
                                    .. lastRoute.destinationName .. " via "
                                    .. table.concat(via, " and "),
                            })
                    end
                end
            end
        end
    end
end

completeTransportNetwork(BoatRoutes.routes, "myreque_boat")

for _, origin in ipairs(havenhytheCanoes) do
    for _, destination in ipairs(havenhytheCanoes) do
        if origin ~= destination then
            BoatRoutes.routes[#BoatRoutes.routes + 1] = route(
                "Havenhythe canoe: " .. origin.name .. " to "
                    .. destination.name,
                origin,
                destination,
                {
                    kind = "Canoe",
                    family = "havenhythe_canoe",
                    requiredAchievement = "Canoe Fix It? Yes You Can!",
                    interactionRadius = 2,
                    interactionTargetBlocked = true,
                    featurelessWalkingRadius = 2,
                    landingX = destination.landingX,
                    landingZ = destination.landingZ,
                    instruction = "Travel by canoe to " .. destination.name,
                })
        end
    end
end

BoatRoutes.charterPorts = {
    { name = "Brimhaven", x = 2760, z = 3235 },
    { name = "Catherby", x = 2792, z = 3413 },
    { name = "Karamja", x = 2954, z = 3158 },
    {
        name = "Menaphos", x = 3204, z = 2632,
        requiredQuest = "The Jack of Spades",
    },
    {
        name = "Mos Le'Harmless", x = 3671, z = 2931,
        requiredQuest = "Cabin Fever",
    },
    { name = "Port Khazard", x = 2674, z = 3144 },
    { name = "Port Phasmatys", x = 3702, z = 3503 },
    { name = "Port Sarim", x = 3037, z = 3191 },
    {
        name = "Shipyard", x = 3001, z = 3032,
        requiredQuest = "The Grand Tree",
    },
    {
        name = "Port Tyras", x = 2142, z = 3122,
        requiredQuest = "Regicide",
    },
    {
        name = "Oo'glog", x = 2623, z = 2857,
        requiredQuest = "As a First Resort",
    },
}

-- Base fares before Cabin Fever and ring of charos discounts. Missing pairs
-- are deliberately unavailable in the in-game charter interface.
local charterFares = {
    Brimhaven = { Catherby = 480, Karamja = 200, Menaphos = 1500,
        ["Mos Le'Harmless"] = 975, ["Port Khazard"] = 400,
        ["Port Phasmatys"] = 2900, ["Port Sarim"] = 1600,
        Shipyard = 400, ["Port Tyras"] = 3200, ["Oo'glog"] = 3800 },
    Catherby = { Brimhaven = 480, Karamja = 480, Menaphos = 1500,
        ["Mos Le'Harmless"] = 1750, ["Port Khazard"] = 1600,
        ["Port Phasmatys"] = 2500, ["Port Sarim"] = 1000,
        Shipyard = 1600, ["Port Tyras"] = 3200, ["Oo'glog"] = 3400 },
    Karamja = { Brimhaven = 200, Catherby = 480, Menaphos = 1500,
        ["Mos Le'Harmless"] = 225, ["Port Khazard"] = 400,
        ["Port Phasmatys"] = 2900, Shipyard = 200,
        ["Port Tyras"] = 3200, ["Oo'glog"] = 2000 },
    Menaphos = { Brimhaven = 1500, Catherby = 1500, Karamja = 1500,
        ["Mos Le'Harmless"] = 1500, ["Port Khazard"] = 1500,
        ["Port Phasmatys"] = 1500, ["Port Sarim"] = 1500,
        Shipyard = 1500, ["Port Tyras"] = 1500, ["Oo'glog"] = 1500 },
    ["Mos Le'Harmless"] = { Brimhaven = 725, Catherby = 625,
        Karamja = 1025, Menaphos = 1500, ["Port Khazard"] = 1025,
        ["Port Sarim"] = 325, Shipyard = 275,
        ["Port Tyras"] = 1600, ["Oo'glog"] = 500 },
    ["Port Khazard"] = { Brimhaven = 1600, Catherby = 1600,
        Karamja = 1600, Menaphos = 1500, ["Mos Le'Harmless"] = 1025,
        ["Port Phasmatys"] = 4100, ["Port Sarim"] = 1280,
        Shipyard = 1600, ["Port Tyras"] = 3200, ["Oo'glog"] = 5000 },
    ["Port Phasmatys"] = { Brimhaven = 2900, Catherby = 3500,
        Karamja = 2900, Menaphos = 1500, ["Port Khazard"] = 4100,
        ["Port Sarim"] = 1300, ["Port Tyras"] = 3200,
        ["Oo'glog"] = 2800 },
    ["Port Sarim"] = { Brimhaven = 1600, Catherby = 1000,
        Menaphos = 1500, ["Mos Le'Harmless"] = 325,
        ["Port Khazard"] = 1280, ["Port Phasmatys"] = 1300,
        Shipyard = 400, ["Port Tyras"] = 3200, ["Oo'glog"] = 1400 },
    Shipyard = { Brimhaven = 400, Catherby = 1600, Karamja = 200,
        Menaphos = 1500, ["Mos Le'Harmless"] = 225,
        ["Port Khazard"] = 720, ["Port Sarim"] = 400,
        ["Port Tyras"] = 3200, ["Oo'glog"] = 900 },
    ["Port Tyras"] = { Brimhaven = 3200, Catherby = 3200,
        Karamja = 3200, Menaphos = 1600, ["Mos Le'Harmless"] = 1600,
        ["Port Khazard"] = 3200, ["Port Phasmatys"] = 3200,
        ["Port Sarim"] = 3200, Shipyard = 3200, ["Oo'glog"] = 3200 },
    ["Oo'glog"] = { Brimhaven = 3800, Catherby = 3400, Karamja = 2000,
        Menaphos = 1500, ["Mos Le'Harmless"] = 550,
        ["Port Khazard"] = 5000, ["Port Phasmatys"] = 2800,
        ["Port Sarim"] = 1400, Shipyard = 900, ["Port Tyras"] = 3200 },
}

local charterByName = {}
for _, port in ipairs(BoatRoutes.charterPorts) do charterByName[port.name] = port end
for originName, destinations in pairs(charterFares) do
    for destinationName, fare in pairs(destinations) do
        local origin = charterByName[originName]
        local destination = charterByName[destinationName]
        local requiredQuests = {}
        if origin.requiredQuest then requiredQuests[#requiredQuests + 1] = origin.requiredQuest end
        if destination.requiredQuest and destination.requiredQuest ~= origin.requiredQuest then
            requiredQuests[#requiredQuests + 1] = destination.requiredQuest
        end
        BoatRoutes.routes[#BoatRoutes.routes + 1] = route(
            "Charter ship: " .. originName .. " to " .. destinationName,
            origin,
            destination,
            {
                family = "charter",
                fare = fare,
                requiredQuests = requiredQuests,
                instruction = string.format(
                    "Charter a ship to %s (base fare: %d coins)",
                    destinationName, fare),
            })
    end
end

return BoatRoutes

local Common = {}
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

Common.New = route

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
    x = 3712,
    z = 3496,
    level = 1,
}
local mosLeHarmlessBillTeach = {
    name = "Mos Le'Harmless (Bill Teach's ship)",
    x = 3684,
    z = 2950,
    level = 1,
}
local portPhasmatysPiratePete = {
    name = "Port Phasmatys (Pirate Pete)",
    x = 3680,
    z = 3536,
}
local braindeathIsland = {
    name = "Braindeath Island",
    x = 2162,
    z = 5114,
    level = 1,
}
local portPhasmatysGhostCaptain = {
    name = "Port Phasmatys (Ghost Captain)",
    x = 3703,
    z = 3487,
}
local dragontoothIsland = {
    name = "Dragontooth Island",
    x = 3792,
    z = 3560,
}
Common.ports = {
    portSarimFerry = portSarimFerry,
    musaPointFerry = musaPointFerry,
    portSarimLorris = portSarimLorris,
    wendlewickHarbour = wendlewickHarbour,
    eastArdougne = eastArdougne,
    brimhavenFerry = brimhavenFerry,
    portSarimPestControl = portSarimPestControl,
    voidKnightsOutpost = voidKnightsOutpost,
    portSarimArc = portSarimArc,
    waiko = waiko,
    grandTree = grandTree,
    gliderHangar = gliderHangar,
    crashIsland = crashIsland,
    apeAtoll = apeAtoll,
    rellekkaWaterbirth = rellekkaWaterbirth,
    waterbirthIsland = waterbirthIsland,
    rellekkaMiscellania = rellekkaMiscellania,
    miscellania = miscellania,
    rellekkaFremennikIsles = rellekkaFremennikIsles,
    neitiznot = neitiznot,
    jatizso = jatizso,
    rellekkaEasternBoats = rellekkaEasternBoats,
    iceberg = iceberg,
    mammothIceberg = mammothIceberg,
    burghDeRottBoat = burghDeRottBoat,
    meiyerditchBoat = meiyerditchBoat,
    icyeneGraveyardBoat = icyeneGraveyardBoat,
    portPhasmatysBillTeach = portPhasmatysBillTeach,
    mosLeHarmlessBillTeach = mosLeHarmlessBillTeach,
    portPhasmatysPiratePete = portPhasmatysPiratePete,
    braindeathIsland = braindeathIsland,
    portPhasmatysGhostCaptain = portPhasmatysGhostCaptain,
    dragontoothIsland = dragontoothIsland,
}

return Common

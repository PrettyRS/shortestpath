local Common = require("src/transports/boat_data/common")
local ports = Common.ports
local burghDeRottBoat, meiyerditchBoat = ports.burghDeRottBoat, ports.meiyerditchBoat
local icyeneGraveyardBoat = ports.icyeneGraveyardBoat
local portPhasmatysBillTeach, mosLeHarmlessBillTeach = ports.portPhasmatysBillTeach, ports.mosLeHarmlessBillTeach
local portPhasmatysPiratePete, braindeathIsland = ports.portPhasmatysPiratePete, ports.braindeathIsland
local portPhasmatysGhostCaptain, dragontoothIsland = ports.portPhasmatysGhostCaptain, ports.dragontoothIsland

local Morytania = {}

function Morytania.Append(routes)
    local function route(name, origin, destination, options)
        routes[#routes + 1] = Common.New(name, origin, destination, options)
    end
    route("Burgh de Rott to Meiyerditch", burghDeRottBoat, meiyerditchBoat, {
        family = "myreque_boat",
        requiredQuests = { "The Darkness of Hallowvale" },
        instruction = "Board the boat and travel to Meiyerditch",
    })
    route("Meiyerditch to Burgh de Rott", meiyerditchBoat, burghDeRottBoat, {
        family = "myreque_boat",
        requiredQuests = { "The Darkness of Hallowvale" },
        instruction = "Board the boat and travel to Burgh de Rott",
    })
    route("Burgh de Rott to Icyene Graveyard", burghDeRottBoat, icyeneGraveyardBoat, {
        family = "myreque_boat",
        requiredStartedQuests = { "The Lord of Vampyrium" },
        instruction = "Board the boat and travel to Icyene Graveyard",
    })
    route("Icyene Graveyard to Burgh de Rott", icyeneGraveyardBoat, burghDeRottBoat, {
        family = "myreque_boat",
        requiredStartedQuests = { "The Lord of Vampyrium" },
        instruction = "Board the boat and travel to Burgh de Rott",
    })
    route("Port Phasmatys to Mos Le'Harmless with Bill Teach", portPhasmatysBillTeach, mosLeHarmlessBillTeach, {
        family = "bill_teach",
        requiredQuests = { "Cabin Fever" },
        instruction = "Travel with Bill Teach to Mos Le'Harmless",
    })
    route("Mos Le'Harmless to Port Phasmatys with Bill Teach", mosLeHarmlessBillTeach, portPhasmatysBillTeach, {
        family = "bill_teach",
        requiredQuests = { "Cabin Fever" },
        instruction = "Travel with Bill Teach to Port Phasmatys",
    })
    route("Port Phasmatys to Braindeath Island with Pirate Pete", portPhasmatysPiratePete, braindeathIsland, {
        family = "pirate_pete",
        requiredStartedQuests = { "Rum Deal" },
        instruction = "Travel with Pirate Pete to Braindeath Island",
    })
    route("Braindeath Island to Port Phasmatys with Pirate Pete", braindeathIsland, portPhasmatysPiratePete, {
        family = "pirate_pete",
        requiredStartedQuests = { "Rum Deal" },
        instruction = "Travel with Pirate Pete to Port Phasmatys",
    })
    route("Port Phasmatys to Dragontooth Island with the Ghost Captain", portPhasmatysGhostCaptain, dragontoothIsland, {
        family = "ghost_captain",
        instruction = "Travel with the Ghost Captain to Dragontooth Island",
    })
    route("Dragontooth Island to Port Phasmatys with the Ghost Captain", dragontoothIsland, portPhasmatysGhostCaptain, {
        family = "ghost_captain",
        instruction = "Travel with the Ghost Captain to Port Phasmatys",
    })
end

return Morytania

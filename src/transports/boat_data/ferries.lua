local Common = require("src/transports/boat_data/common")
local ports = Common.ports
local portSarimFerry, musaPointFerry = ports.portSarimFerry, ports.musaPointFerry
local portSarimLorris, wendlewickHarbour = ports.portSarimLorris, ports.wendlewickHarbour
local eastArdougne, brimhavenFerry = ports.eastArdougne, ports.brimhavenFerry
local portSarimPestControl, voidKnightsOutpost = ports.portSarimPestControl, ports.voidKnightsOutpost
local portSarimArc, waiko = ports.portSarimArc, ports.waiko
local rellekkaWaterbirth, waterbirthIsland = ports.rellekkaWaterbirth, ports.waterbirthIsland
local rellekkaMiscellania, miscellania = ports.rellekkaMiscellania, ports.miscellania
local rellekkaFremennikIsles, neitiznot, jatizso = ports.rellekkaFremennikIsles, ports.neitiznot, ports.jatizso
local rellekkaEasternBoats, iceberg, mammothIceberg = ports.rellekkaEasternBoats, ports.iceberg, ports.mammothIceberg

local Ferries = {}

function Ferries.Append(routes)
    local function route(name, origin, destination, options)
        routes[#routes + 1] = Common.New(name, origin, destination, options)
    end
    -- Starting Visions alone is insufficient: Lorris must first be convinced.
    -- Completion is verified; availableBoatRoutes can supply a known earlier unlock.
    route("Port Sarim to Wendlewick", portSarimLorris, wendlewickHarbour, {
        requiredQuests = { "Visions of Havenhythe" },
        fare = 30,
        interactionRadius = 2,
        instruction = "Travel with Captain Lorris to Havenhythe (30 coins)",
    })
    route("Wendlewick to Port Sarim", wendlewickHarbour, portSarimLorris, {
        requiredQuests = { "Visions of Havenhythe" },
        fare = 30,
        interactionRadius = 2,
        instruction = "Travel with Captain Lorris to Port Sarim (30 coins)",
    })
    route("Port Sarim to Musa Point", portSarimFerry, musaPointFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay fare for the boat to Musa Point",
    })
    route("Musa Point to Port Sarim", musaPointFerry, portSarimFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay fare for the boat to Port Sarim",
    })
    route("East Ardougne to Brimhaven", eastArdougne, brimhavenFerry, {
        fare = 30,
        family = "ferry",
        instruction = "Pay Captain Barnaby for the boat to Brimhaven",
    })
    route("Brimhaven to East Ardougne", brimhavenFerry, eastArdougne, {
        fare = 30,
        family = "ferry",
        instruction = "Pay Captain Barnaby for the boat to East Ardougne",
    })
    route("Rellekka to Waterbirth Island", rellekkaWaterbirth, waterbirthIsland, {
        fare = 1000,
        family = "fremennik",
        instruction = "Travel with Jarvald to Waterbirth Island",
    })
    route("Waterbirth Island to Rellekka", waterbirthIsland, rellekkaWaterbirth, {
        family = "fremennik",
        instruction = "Travel with Jarvald to Rellekka",
    })
    route("Rellekka to Miscellania", rellekkaMiscellania, miscellania, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Trials" },
        instruction = "Travel with the Sailor to Miscellania",
    })
    route("Miscellania to Rellekka", miscellania, rellekkaMiscellania, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Trials" },
        instruction = "Travel with the Sailor to Rellekka",
    })
    route("Rellekka to Neitiznot", rellekkaFremennikIsles, neitiznot, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Maria Gunnars to Neitiznot",
    })
    route("Neitiznot to Rellekka", neitiznot, rellekkaFremennikIsles, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Maria Gunnars to Rellekka",
    })
    route("Rellekka to Jatizso", rellekkaFremennikIsles, jatizso, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Mord Gunnars to Jatizso",
    })
    route("Jatizso to Rellekka", jatizso, rellekkaFremennikIsles, {
        family = "fremennik",
        requiredQuests = { "The Fremennik Isles" },
        instruction = "Travel with Mord Gunnars to Rellekka",
    })
    route("Rellekka to Iceberg", rellekkaEasternBoats, iceberg, {
        family = "rellekka_eastern_boats",
        requiredStartedQuests = { "Cold War" },
        instruction = "Choose Travel-Iceberg on the small boat",
    })
    route("Iceberg to Rellekka", iceberg, rellekkaEasternBoats, {
        family = "rellekka_eastern_boats",
        requiredStartedQuests = { "Cold War" },
        instruction = "Travel on the small boat to Rellekka",
    })
    route("Rellekka to Mammoth iceberg", rellekkaEasternBoats, mammothIceberg, {
        family = "rellekka_eastern_boats",
        instruction = "Choose Travel-Mammoths on the Fremennik ship",
    })
    route("Mammoth iceberg to Rellekka", mammothIceberg, rellekkaEasternBoats, {
        family = "rellekka_eastern_boats",
        instruction = "Travel on the Fremennik ship to Rellekka",
    })
    route("Port Sarim to Void Knights' Outpost", portSarimPestControl, voidKnightsOutpost, {
        family = "pest_control",
        instruction = "Travel with the Squire to Void Knights' Outpost",
    })
    route("Void Knights' Outpost to Port Sarim", voidKnightsOutpost, portSarimPestControl, {
        family = "pest_control",
        instruction = "Travel with the Squire to Port Sarim",
    })
    route("Port Sarim to Waiko", portSarimArc, waiko, {
        family = "arc",
        requiredQuests = { "Impressing the Locals" },
        instruction = "Travel with Quartermaster Gully to Waiko",
    })
    route("Waiko to Port Sarim", waiko, portSarimArc, {
        family = "arc",
        requiredQuests = { "Impressing the Locals" },
        instruction = "Travel with Quartermaster Gully to Port Sarim",
    })
end

return Ferries

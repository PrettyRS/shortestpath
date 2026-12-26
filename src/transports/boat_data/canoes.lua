local Common = require("src/transports/boat_data/common")
local route = Common.New
local Canoes = {}

-- Havenhythe is a copied map region; these are its source-world coordinates.
local havenhytheCanoes = {
    {
        name = "Wendlewick (Burnt Lobster Tavern)",
        x = 3483,
        z = 1504,
        landingX = 3484,
        landingZ = 1504,
        repairVar = "havenhythe_boat_station_wendlewick_west_state",
    },
    {
        name = "Wendlewick (Farm)",
        x = 3650,
        z = 1560,
        landingX = 3650,
        landingZ = 1559,
        repairVar = "havenhythe_boat_station_wendlewick_east_state",
    },
    {
        name = "Wendlewick (Grotto)",
        x = 3600,
        z = 1353,
        landingX = 3600,
        landingZ = 1354,
        repairVar = "havenhythe_boat_station_wendlewick_southeast_state",
    },
    {
        name = "Amberfell",
        x = 3763,
        z = 1580,
        landingX = 3763,
        landingZ = 1581,
        repairVar = "havenhythe_boat_station_amberfell_east_state",
    },
    {
        name = "Heathervein",
        x = 3899,
        z = 1640,
        repairVar = "havenhythe_boat_station_heathervein_state",
    },
    {
        name = "Linbog",
        x = 3886,
        z = 1492,
        repairVar = "havenhythe_boat_station_linbog_state",
    },
}
Canoes.stations = havenhytheCanoes
function Canoes.Append(routes)
    for _, origin in ipairs(havenhytheCanoes) do
        for _, destination in ipairs(havenhytheCanoes) do
            if origin ~= destination then
                routes[#routes + 1] =
                    route("Havenhythe canoe: " .. origin.name .. " to " .. destination.name, origin, destination, {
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
end

return Canoes

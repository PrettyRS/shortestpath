local Common = require("src/transports/boat_data/common")

-- Boarding/arrival anchors follow the Wiki pilot maps, using the adjacent clear
-- tile at Tree Gnome Village. The Digsite crash landing has no return service.
local grandTree = { name = "Grand Tree", x = 2464, z = 3502, level = 3 }
local stops = {
    { name = "White Wolf Mountain", x = 2850, z = 3493, level = 1 },
    { name = "Varrock Dig Site", x = 3318, z = 3441, noReturn = true },
    { name = "Al Kharid", x = 3283, z = 3212 },
    { name = "Karamja", x = 2970, z = 2973 },
    { name = "Feldip Hills", x = 2544, z = 2973, quest = "One Small Favour" },
    { name = "Tree Gnome Village", x = 2496, z = 3191, quest = "The Prisoner of Glouphrie" },
    { name = "Prifddinas", x = 2207, z = 3452, level = 1, quest = "Plague's End" },
}

local Gliders = {}

local function addRoute(routes, origin, destination)
    local quests = { "The Grand Tree" }
    if origin.quest then quests[#quests + 1] = origin.quest end
    if destination.quest and destination.quest ~= origin.quest then quests[#quests + 1] = destination.quest end
    routes[#routes + 1] = Common.New(origin.name .. " to " .. destination.name, origin, destination, {
        kind = "Gnome glider",
        family = "gnome_glider",
        requiredQuests = quests,
        interactionRadius = 3,
        interactionTargetBlocked = true,
        instruction = "Fly by Gnome glider to " .. destination.name,
    })
end

function Gliders.Append(routes)
    for _, stop in ipairs(stops) do
        addRoute(routes, grandTree, stop)
        if not stop.noReturn then addRoute(routes, stop, grandTree) end
    end
    -- Captain Muggin in Prifddinas offers onward flights to every destination.
    local prifddinas = stops[#stops]
    for _, stop in ipairs(stops) do
        if stop ~= prifddinas then addRoute(routes, prifddinas, stop) end
    end
end

return Gliders

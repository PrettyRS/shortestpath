local Common = require("src/transports/boat_data/common")
local ports = Common.ports
local grandTree, gliderHangar = ports.grandTree, ports.gliderHangar
local crashIsland, apeAtoll = ports.crashIsland, ports.apeAtoll

local ApeAtoll = {}

function ApeAtoll.Append(routes)
    local function route(name, origin, destination, options)
        routes[#routes + 1] = Common.New(name, origin, destination, options)
    end
    route("Grand Tree to Crash Island", grandTree, crashIsland, {
        kind = "Glider",
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "NPC travel",
                name = "Grand Tree to Gnome glider hangar",
                instruction = "Travel with Daero to the Gnome glider hangar",
                originX = grandTree.x,
                originZ = grandTree.z,
                originLevel = grandTree.level,
                destinationX = gliderHangar.x,
                destinationZ = gliderHangar.z,
                destinationLevel = gliderHangar.level or 0,
            },
            {
                kind = "Glider",
                name = "Gnome glider hangar to Crash Island",
                instruction = "Travel with Waydar to Crash Island",
                originX = gliderHangar.x,
                originZ = gliderHangar.z,
                originLevel = gliderHangar.level or 0,
                destinationX = crashIsland.x,
                destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
        },
        instruction = "Travel with Daero, then Waydar, to Crash Island",
    })
    route("Crash Island to Grand Tree", crashIsland, grandTree, {
        kind = "Glider",
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Fly with Waydar back to the Grand Tree",
    })
    route("Crash Island to Ape Atoll", crashIsland, apeAtoll, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Travel with Lumdo to Ape Atoll",
    })
    route("Ape Atoll to Crash Island", apeAtoll, crashIsland, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        instruction = "Travel with Lumdo to Crash Island",
    })
    route("Grand Tree to Ape Atoll via Crash Island", grandTree, apeAtoll, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "NPC travel",
                name = "Grand Tree to Gnome glider hangar",
                instruction = "Travel with Daero to the Gnome glider hangar",
                originX = grandTree.x,
                originZ = grandTree.z,
                originLevel = grandTree.level,
                destinationX = gliderHangar.x,
                destinationZ = gliderHangar.z,
                destinationLevel = gliderHangar.level or 0,
            },
            {
                kind = "Glider",
                name = "Gnome glider hangar to Crash Island",
                instruction = "Travel with Waydar to Crash Island",
                originX = gliderHangar.x,
                originZ = gliderHangar.z,
                originLevel = gliderHangar.level or 0,
                destinationX = crashIsland.x,
                destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
            {
                kind = "Boat",
                name = "Crash Island to Ape Atoll",
                instruction = "Travel with Lumdo to Ape Atoll",
                originX = crashIsland.x,
                originZ = crashIsland.z,
                originLevel = crashIsland.level or 0,
                destinationX = apeAtoll.x,
                destinationZ = apeAtoll.z,
                destinationLevel = apeAtoll.level or 0,
            },
        },
        instruction = "Travel via the glider hangar and Crash Island to Ape Atoll",
    })
    route("Ape Atoll to Grand Tree via Crash Island", apeAtoll, grandTree, {
        family = "ape_atoll",
        requiredQuests = { "Monkey Madness" },
        transitions = {
            {
                kind = "Boat",
                name = "Ape Atoll to Crash Island",
                instruction = "Travel with Lumdo to Crash Island",
                originX = apeAtoll.x,
                originZ = apeAtoll.z,
                originLevel = apeAtoll.level or 0,
                destinationX = crashIsland.x,
                destinationZ = crashIsland.z,
                destinationLevel = crashIsland.level or 0,
            },
            {
                kind = "Glider",
                name = "Crash Island to Grand Tree",
                instruction = "Fly with Waydar back to the Grand Tree",
                originX = crashIsland.x,
                originZ = crashIsland.z,
                originLevel = crashIsland.level or 0,
                destinationX = grandTree.x,
                destinationZ = grandTree.z,
                destinationLevel = grandTree.level,
            },
        },
        instruction = "Take Lumdo's boat to Crash Island, then fly to the Grand Tree",
    })
end

return ApeAtoll

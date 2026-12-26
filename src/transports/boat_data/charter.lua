local Common = require("src/transports/boat_data/common")
local route = Common.New
local Charter = {}

Charter.ports = {
    { name = "Brimhaven", x = 2760, z = 3235 },
    { name = "Catherby", x = 2792, z = 3413 },
    { name = "Karamja", x = 2954, z = 3158 },
    {
        name = "Menaphos",
        x = 3204,
        z = 2632,
        requiredQuest = "The Jack of Spades",
    },
    {
        name = "Mos Le'Harmless",
        x = 3671,
        z = 2931,
        requiredQuest = "Cabin Fever",
    },
    { name = "Port Khazard", x = 2674, z = 3144 },
    { name = "Port Phasmatys", x = 3702, z = 3503 },
    { name = "Port Sarim", x = 3037, z = 3191 },
    {
        name = "Shipyard",
        x = 3001,
        z = 3032,
        requiredQuest = "The Grand Tree",
    },
    {
        name = "Port Tyras",
        x = 2142,
        z = 3122,
        requiredQuest = "Regicide",
    },
    {
        name = "Oo'glog",
        x = 2623,
        z = 2857,
        requiredQuest = "As a First Resort",
    },
}

-- Base fares before Cabin Fever and ring of charos discounts. Missing pairs
-- are deliberately unavailable in the in-game charter interface.
local charterFares = {
    Brimhaven = {
        Catherby = 480,
        Karamja = 200,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 975,
        ["Port Khazard"] = 400,
        ["Port Phasmatys"] = 2900,
        ["Port Sarim"] = 1600,
        Shipyard = 400,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 3800,
    },
    Catherby = {
        Brimhaven = 480,
        Karamja = 480,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 1750,
        ["Port Khazard"] = 1600,
        ["Port Phasmatys"] = 2500,
        ["Port Sarim"] = 1000,
        Shipyard = 1600,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 3400,
    },
    Karamja = {
        Brimhaven = 200,
        Catherby = 480,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 225,
        ["Port Khazard"] = 400,
        ["Port Phasmatys"] = 2900,
        Shipyard = 200,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 2000,
    },
    Menaphos = {
        Brimhaven = 1500,
        Catherby = 1500,
        Karamja = 1500,
        ["Mos Le'Harmless"] = 1500,
        ["Port Khazard"] = 1500,
        ["Port Phasmatys"] = 1500,
        ["Port Sarim"] = 1500,
        Shipyard = 1500,
        ["Port Tyras"] = 1500,
        ["Oo'glog"] = 1500,
    },
    ["Mos Le'Harmless"] = {
        Brimhaven = 725,
        Catherby = 625,
        Karamja = 1025,
        Menaphos = 1500,
        ["Port Khazard"] = 1025,
        ["Port Sarim"] = 325,
        Shipyard = 275,
        ["Port Tyras"] = 1600,
        ["Oo'glog"] = 500,
    },
    ["Port Khazard"] = {
        Brimhaven = 1600,
        Catherby = 1600,
        Karamja = 1600,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 1025,
        ["Port Phasmatys"] = 4100,
        ["Port Sarim"] = 1280,
        Shipyard = 1600,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 5000,
    },
    ["Port Phasmatys"] = {
        Brimhaven = 2900,
        Catherby = 3500,
        Karamja = 2900,
        Menaphos = 1500,
        ["Port Khazard"] = 4100,
        ["Port Sarim"] = 1300,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 2800,
    },
    ["Port Sarim"] = {
        Brimhaven = 1600,
        Catherby = 1000,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 325,
        ["Port Khazard"] = 1280,
        ["Port Phasmatys"] = 1300,
        Shipyard = 400,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 1400,
    },
    Shipyard = {
        Brimhaven = 400,
        Catherby = 1600,
        Karamja = 200,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 225,
        ["Port Khazard"] = 720,
        ["Port Sarim"] = 400,
        ["Port Tyras"] = 3200,
        ["Oo'glog"] = 900,
    },
    ["Port Tyras"] = {
        Brimhaven = 3200,
        Catherby = 3200,
        Karamja = 3200,
        Menaphos = 1600,
        ["Mos Le'Harmless"] = 1600,
        ["Port Khazard"] = 3200,
        ["Port Phasmatys"] = 3200,
        ["Port Sarim"] = 3200,
        Shipyard = 3200,
        ["Oo'glog"] = 3200,
    },
    ["Oo'glog"] = {
        Brimhaven = 3800,
        Catherby = 3400,
        Karamja = 2000,
        Menaphos = 1500,
        ["Mos Le'Harmless"] = 550,
        ["Port Khazard"] = 5000,
        ["Port Phasmatys"] = 2800,
        ["Port Sarim"] = 1400,
        Shipyard = 900,
        ["Port Tyras"] = 3200,
    },
}

function Charter.Append(routes)
    for _, origin in ipairs(Charter.ports) do
        local destinations = charterFares[origin.name]
        if destinations then
            for _, destination in ipairs(Charter.ports) do
                local fare = destinations[destination.name]
                if fare then
                    local requiredQuests = {}
                    if origin.requiredQuest then requiredQuests[#requiredQuests + 1] = origin.requiredQuest end
                    if destination.requiredQuest and destination.requiredQuest ~= origin.requiredQuest then
                        requiredQuests[#requiredQuests + 1] = destination.requiredQuest
                    end
                    routes[#routes + 1] = route(
                        "Charter ship: " .. origin.name .. " to " .. destination.name,
                        origin,
                        destination,
                        {
                            family = "charter",
                            fare = fare,
                            requiredQuests = requiredQuests,
                            instruction = string.format(
                                "Charter a ship to %s (base fare: %d coins)",
                                destination.name,
                                fare
                            ),
                        }
                    )
                end
            end
        end
    end
end

return Charter

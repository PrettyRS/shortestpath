local catalogue = require("data/curated/item_teleports")

local ItemTeleportSettings = {
    colours = { "red", "purple", "green", "yellow" },
    jewellery = {
        "amulet_of_glory",
        "combat_bracelet",
        "delvers_anklet",
        "dig_site_pendant",
        "enlightened_amulet",
        "ferocious_ring",
        "games_necklace",
        "ring_of_duelling",
        "ring_of_respawn",
        "ring_of_slaying",
        "ring_of_wealth",
        "skills_necklace",
        "travellers_necklace",
    },
}

local validJewellery = {}
for _, familyID in ipairs(ItemTeleportSettings.jewellery) do
    validJewellery[familyID] = true
end

local validColour = {}
for _, colour in ipairs(ItemTeleportSettings.colours) do
    validColour[colour] = true
end

local function emptySlots()
    return { "", "", "", "", "", "" }
end

local function normalizeSlots(profile)
    local slots = emptySlots()
    if type(profile) ~= "table" or type(profile.slots) ~= "table" then
        return slots
    end
    local seen = {}
    for index = 1, 6 do
        local familyID = profile.slots[index]
        if validJewellery[familyID] and not seen[familyID] then
            slots[index] = familyID
            seen[familyID] = true
        end
    end
    return slots
end

local function hasContents(slots)
    for index = 1, 6 do
        if slots[index] ~= "" then return true end
    end
    return false
end

local function unusedColour(used)
    for _, colour in ipairs(ItemTeleportSettings.colours) do
        if not used[colour] then return colour end
    end
end

local function normalizePassages(saved)
    local passages, used = {}, {}
    if type(saved) == "table" and saved[1] == nil and saved[2] == nil then
        -- Migrate the old per-colour layouts in their established order. The
        -- removed ready flag never discards a configured jewellery layout.
        for _, colour in ipairs(ItemTeleportSettings.colours) do
            local slots = normalizeSlots(saved[colour])
            if hasContents(slots) then
                passages[#passages + 1] = { colour = colour, slots = slots }
                used[colour] = true
                if #passages == 2 then break end
            end
        end
    else
        for index = 1, 2 do
            local profile = type(saved) == "table" and saved[index] or nil
            local colour = type(profile) == "table" and profile.colour or nil
            local valid = validColour[colour] and not used[colour]
            if not valid then colour = unusedColour(used) end
            passages[index] = {
                colour = colour,
                slots = valid and normalizeSlots(profile) or emptySlots(),
            }
            used[colour] = true
        end
    end
    while #passages < 2 do
        local colour = unusedColour(used)
        passages[#passages + 1] = { colour = colour, slots = emptySlots() }
        used[colour] = true
    end
    return passages
end

function ItemTeleportSettings.Normalize(value)
    local equipment = {}
    local savedEquipment = type(value) == "table" and value.equipment or nil
    for _, family in ipairs(catalogue.families) do
        if family.specialised then
            local enabled
            if type(savedEquipment) == "table" then
                enabled = savedEquipment[family.id]
            end
            equipment[family.id] = enabled ~= false
        end
    end

    local savedPassages = type(value) == "table" and value.passages or nil
    return { equipment = equipment, passages = normalizePassages(savedPassages) }
end

return ItemTeleportSettings

package.path = "./?.lua;./?/init.lua;" .. package.path

local Settings = require("src/settings/item_teleports")
local catalogue = require("data/curated/item_teleports")

local expectedJewellery = {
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
}
local expectedColours = { "red", "purple", "green", "yellow" }
for index, familyID in ipairs(expectedJewellery) do
    assert(Settings.jewellery[index] == familyID)
end
assert(#Settings.jewellery == 13)
for index, colour in ipairs(expectedColours) do
    assert(Settings.colours[index] == colour)
end
assert(#Settings.colours == 4)

local blank = Settings.Normalize()
local specialised = {}
for _, family in ipairs(catalogue.families) do
    if family.specialised then
        specialised[family.id] = true
        assert(blank.equipment[family.id] == true, "each specialised equipment family defaults enabled")
    else
        assert(blank.equipment[family.id] == nil, "ordinary jewellery/tablets/scrolls have no equipment switches")
    end
end
assert(next(specialised), "catalogue should include specialised equipment")

local function assertProfile(profile, colour, contents)
    assert(profile.colour == colour and profile.ready == nil)
    assert(#profile.slots == 6)
    for index = 1, 6 do
        assert(profile.slots[index] == (contents[index] or ""), colour .. " slot " .. index .. " changed")
    end
end

assert(#blank.passages == 2 and blank.passages[3] == nil)
assertProfile(blank.passages[1], "red", {})
assertProfile(blank.passages[2], "purple", {})

local disabledFamily = next(specialised)
local persisted = Settings.Normalize({
    equipment = { [disabledFamily] = false, unknown = false },
    passages = {
        {
            colour = "yellow",
            slots = {
                "",
                "ring_of_duelling",
                "",
                "",
                "",
                "games_necklace",
            },
        },
        {
            colour = "green",
            slots = {
                "amulet_of_glory",
                "",
                "",
                "",
                "",
                "",
            },
        },
        {
            colour = "red",
            slots = {
                "combat_bracelet",
                "",
                "",
                "",
                "",
                "",
            },
        },
    },
})
local roundTrip = Settings.Normalize(persisted)
assert(roundTrip.equipment[disabledFamily] == false and roundTrip.equipment.unknown == nil)
assertProfile(roundTrip.passages[1], "yellow", { [2] = "ring_of_duelling", [6] = "games_necklace" })
assertProfile(roundTrip.passages[2], "green", { "amulet_of_glory" })
assert(roundTrip.passages[3] == nil, "a third Passage can never survive persistence")
assert(persisted.passages[1].slots[2] == "ring_of_duelling", "normalization must not mutate persisted data")

-- Each of the thirteen UI choices survives saving and loading, although
-- only twelve can occupy the two six-slot editors at the same time.
for index, familyID in ipairs(Settings.jewellery) do
    local profileIndex = (index - 1) % 2 + 1
    local slotIndex = math.floor((index - 1) / 2) % 6 + 1
    local settings = Settings.Normalize()
    settings.passages[profileIndex].slots[slotIndex] = familyID
    local restored = Settings.Normalize(settings)
    assert(restored.passages[profileIndex].slots[slotIndex] == familyID)
    assert(restored.passages[3 - profileIndex].slots[slotIndex] == "")
end

local legacy = Settings.Normalize({
    passages = {
        red = {
            ready = false,
            slots = {
                "",
                "ring_of_duelling",
                "",
                "",
                "",
                "",
            },
        },
        purple = { ready = true, slots = { "", "", "", "", "", "" } },
        green = {
            ready = false,
            slots = {
                "",
                "",
                "",
                "games_necklace",
                "",
                "",
            },
        },
        yellow = {
            ready = true,
            slots = {
                "amulet_of_glory",
                "",
                "",
                "",
                "",
                "",
            },
        },
    },
})
assertProfile(legacy.passages[1], "red", { [2] = "ring_of_duelling" })
assertProfile(legacy.passages[2], "green", { [4] = "games_necklace" })
assert(legacy.passages.red == nil and legacy.passages[3] == nil, "migration keeps only the first two nonempty layouts")
local oneLegacy = Settings.Normalize({
    passages = { yellow = { ready = false, slots = { "", "", "travellers_necklace", "", "", "" } } },
})
assertProfile(oneLegacy.passages[1], "yellow", { [3] = "travellers_necklace" })
assertProfile(oneLegacy.passages[2], "red", {})

local damaged = Settings.Normalize({
    equipment = { [disabledFamily] = "false" },
    passages = {
        {
            colour = "purple",
            ready = false,
            slots = {
                "ring_of_duelling",
                "",
                "ring_of_duelling",
                "unknown",
                "games_necklace",
                false,
            },
        },
        {
            colour = "purple",
            slots = {
                "amulet_of_glory",
                "",
                "",
                "",
                "",
                "",
            },
        },
    },
})
assert(damaged.equipment[disabledFamily] == true)
assertProfile(damaged.passages[1], "purple", { "ring_of_duelling", [5] = "games_necklace" })
assertProfile(damaged.passages[2], "red", {})

local malformed = Settings.Normalize({
    passages = {
        { colour = "cyan", slots = { "ring_of_duelling" } },
        { colour = "green", slots = "not a slot array" },
    },
})
assertProfile(malformed.passages[1], "red", {})
assertProfile(malformed.passages[2], "green", {})
assertProfile(
    Settings.Normalize({
        passages = { { colour = "red", slots = true } },
    }).passages[1],
    "red",
    {}
)

print("item teleport settings tests passed")

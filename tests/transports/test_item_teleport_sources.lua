package.path = "./?.lua;./?/init.lua;" .. package.path

local Fixture = require("tests/transports/item_teleport_fixture")
local backpack, worn, bank = {}, {}, {}
local members, magic, combat = true, 60, 75
local h = Fixture.new(function() return backpack, worn, bank, members, magic, combat end)
local ItemTeleports, Settings = h.ItemTeleports, h.Settings
local cfg = h.cfg
local item = h.item
local settings = Settings.Normalize()
local function read(options) return h:Read(settings, options) end

local passageKey = "passage:red:2:ring_of_duelling:castle_wars"
settings.passages[1].slots[2] = "ring_of_duelling"
backpack = { item(44542) }
local context = {
    options = { useItemTeleports = true, availableItemTeleports = read(), transportTimes = { item_teleports = 3 } },
    directDistance = 11,
    minimumTransportDistance = 10,
}

local sources = ItemTeleports.GetSources(context)
assert(
    #sources == 1
        and sources[1].transport.itemTeleportKey == passageKey
        and sources[1].transport.kind == "Item teleport"
        and sources[1].transport.name == "Castle Wars"
        and sources[1].transport.instruction == "Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars"
        and sources[1].x == 2442
        and sources[1].z == 3089
        and sources[1].level == 0
        and sources[1].cost == 3
        and sources[1].originX == nil
        and sources[1].originZ == nil,
    "Passage instructions separate the item from its slot and destination; the icon identifies colour"
)
context.directDistance = 10
assert(not ItemTeleports.IsEnabled(context), "transport threshold is exclusive at the boundary")
context.directDistance = 11
context.options.useItemTeleports = false
assert(not ItemTeleports.IsEnabled(context) and #ItemTeleports.GetSources(context) == 0)
context.options.useItemTeleports = true
context.options.availableItemTeleports = nil
assert(not ItemTeleports.IsEnabled(context) and #ItemTeleports.GetSources(context) == 0)
settings.passages[1].slots[2] = ""
assert(not read()[passageKey], "an unconfigured Passage supplies no sources")
settings.passages[1].slots[2] = "ring_of_duelling"
backpack = { item(44540) }
assert(not read()[passageKey], "unattuned Passage is not a colour")
backpack = { item(44543) }
assert(not read()[passageKey], "different colour must not borrow this layout")
settings.passages[2].slots[1] = "amulet_of_glory"
local purpleKey = "passage:purple:1:amulet_of_glory:edgeville"
assert(read()[purpleKey] and not read()[passageKey], "different colours retain distinct contents")
backpack = { item(44542), item(44543), item(44544) }
local both = read()
assert(
    both[passageKey] and both[purpleKey] and not both["passage:green:2:ring_of_duelling:castle_wars"],
    "only two configured, carried colours may supply access"
)
backpack = { item(44542), item(44542) }
assert(read()[passageKey] and not read()[purpleKey], "two copies of the same colour still supply one access key")
settings.passages[1].slots[3] = "ring_of_duelling"
assert(
    read()[passageKey] and not read()["passage:red:3:ring_of_duelling:castle_wars"],
    "a duplicate slot is repaired without discarding the first valid slot"
)
settings.passages[1].slots[3] = "unknown"
assert(read()[passageKey], "unknown slots cannot disable other valid slots")
settings.passages[1].slots[3] = ""
backpack = {}
bank = { item(44542) }
assert(not read()[passageKey], "banked Passage supplies no sources")
local previousSettings = settings
settings = Settings.Normalize({
    passages = {
        purple = {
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
        yellow = {
            ready = false,
            slots = {
                "",
                "",
                "",
                "",
                "",
                "amulet_of_glory",
            },
        },
    },
})
backpack = { item(44543), item(44545) }
assert(
    read()["passage:purple:2:ring_of_duelling:castle_wars"] and read()["passage:yellow:6:amulet_of_glory:edgeville"],
    "legacy readiness is ignored while its first two nonempty colours remain usable"
)
settings = {
    equipment = previousSettings.equipment,
    passages = {
        {
            colour = "red",
            slots = {
                "",
                "ring_of_duelling",
                "",
                "",
                "",
                "",
            },
        },
        {
            colour = "red",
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
    },
}
backpack = { item(44542), item(44544) }
local repaired = read()
assert(
    repaired[passageKey]
        and not repaired["passage:red:1:amulet_of_glory:edgeville"]
        and not repaired["passage:green:1:amulet_of_glory:edgeville"],
    "duplicate colours are cleared and a third profile cannot supply sources"
)
settings = previousSettings

-- All required state is checked against only the current character/world.
backpack = { item(9999), item(42) }
cfg.Quest = {
    { name = "Completed quest", hasFinishedQuest = true },
    { name = "Started quest", hasStartedQuest = true },
}
cfg.Achievement = { { name = "Completed achievement", progress = -2 } }
local accessible = "item:gated:accessible"
assert(
    read()[accessible] and not read()["item:gated:blocked"] and not read()["item:gated:advanced"],
    "family requirements combine with per-destination gates and forbidden items"
)
backpack = { item(9999) }
assert(read()["item:gated:blocked"])
magic = 70
assert(read()["item:gated:advanced"])
magic = 60
members = false
assert(not read()[accessible], "members requirements fail on free worlds")
members = true
cfg.Quest[1].hasFinishedQuest = false
assert(not read()[accessible], "unknown/incomplete quest excludes the gated family")
cfg.Quest[1].hasFinishedQuest = true
cfg.Achievement[1].progress = nil
assert(not read()[accessible], "unknown achievement state cannot grant access")
cfg.Achievement[1].progress = -2
combat = 69
assert(not read()[accessible], "combat thresholds use documented combat level")
combat = 75
assert(
    read({
        skillTypes = { MAGIC = "magic" },
        completedQuests = { ["Completed quest"] = true },
        startedQuests = { ["Started quest"] = true },
        completedAchievements = { ["Completed achievement"] = true },
    })[accessible],
    "explicit injected requirement snapshots can replace live config"
)
h:Restore()
print("item teleport source tests passed")

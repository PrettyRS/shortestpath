package.path = "./?.lua;./?/init.lua;" .. package.path

local catalogueName = "data/curated/item_teleports"
local settingsName = "src/item_teleport_settings"
local providerName = "src/transports/item_teleports"
local originalCatalogue = package.loaded[catalogueName]
local originalSettings = package.loaded[settingsName]
local originalProvider = package.loaded[providerName]

local fixture = { families = {
    { id = "lumbridge_teleport", label = "Lumbridge teleport", itemIDs = { 8008 },
        members = false, specialised = false, equippedOnly = false,
        destinations = { { id = "lumbridge", name = "Lumbridge", x = 3219,
            z = 3248, level = 0, action = "Break" } } },
    { id = "amulet_of_glory", label = "Amulet of glory", itemIDs = { 1712, 1706 },
        members = true, specialised = false, equippedOnly = false,
        destinations = { { id = "edgeville", name = "Edgeville", x = 3087,
            z = 3496, level = 0, action = "Use" } } },
    { id = "ring_of_duelling", label = "Ring of duelling", itemIDs = { 2552 },
        members = true, specialised = false, equippedOnly = false,
        destinations = { { id = "castle_wars", name = "Castle Wars", x = 2442,
            z = 3089, level = 0, action = "Use" } } },
    { id = "ring_of_kinship", label = "Ring of kinship", itemIDs = { 15707 },
        members = false, specialised = true, equippedOnly = false,
        destinations = { { id = "daemonheim", name = "Daemonheim", x = 3442,
            z = 3694, level = 0, action = "Use" } } },
    { id = "worn_only", label = "Worn only", itemIDs = { 9000 },
        members = false, specialised = true, equippedOnly = true,
        destinations = { { id = "worn", name = "Worn landing", x = 3000,
            z = 3000, level = 0, action = "Use" } } },
    { id = "gated", label = "Gated", itemIDs = { 9999 }, members = true,
        specialised = true, equippedOnly = false,
        requiredQuests = { "Completed quest" },
        requiredStartedQuests = { "Started quest" },
        requiredAchievements = { "Completed achievement" },
        requiredSkills = { MAGIC = 50 }, requiredCombatLevel = 70,
        destinations = {
            { id = "accessible", name = "Accessible", x = 3010,
                z = 3010, level = 0, action = "Use" },
            { id = "blocked", name = "Blocked", x = 3011, z = 3011,
                level = 0, action = "Use", forbiddenInventoryIDs = { 42 } },
            { id = "advanced", name = "Advanced", x = 3012, z = 3012,
                level = 0, action = "Use", requiredSkills = { MAGIC = 70 } },
        } },
} }
package.loaded[catalogueName] = fixture
package.loaded[settingsName] = nil
package.loaded[providerName] = nil
local Settings = require(settingsName)
local ItemTeleports = require(providerName)
assert(ItemTeleports.families == fixture.families
    and ItemTeleports.destinations[1] == fixture.families[1].destinations[1])

local inventoryConfig = { id = 10, configName = "INV" }
local wornConfig = { id = 20, configName = "WoRn" }
local bankConfig = { id = 30, configName = "BANK" }
local cfg = { Inv = { INV = inventoryConfig, [20] = wornConfig, BANK = bankConfig },
    Quest = {}, Achievement = {} }
assert(ItemTeleports.ContainerIDs(cfg) == 10)
local invID, wornID = ItemTeleports.ContainerIDs(cfg)
assert(invID == 10 and wornID == 20,
    "resolve named worn inventory through config iteration, not a guessed ID")
assert(select(2, ItemTeleports.ContainerIDs({ Inv = { INV = inventoryConfig } })) == nil)

local backpack, worn, bank = {}, {}, {}
local containers = {}
local calls = {}
local function container(slots, valid)
    return { isValid = valid ~= false, slotCount = #slots,
        GetSlot = function(_, index)
            assert(index >= 1 and index <= #slots and index == math.floor(index))
            return slots[index]
        end }
end
local inventoryAPI = { Find = function(id)
    calls[#calls + 1] = id
    return containers[id]
end }
local function replaceContainers()
    containers = { [10] = container(backpack), [20] = container(worn),
        [30] = container(bank) }
    calls = {}
end
local members = true
local worldAPI = { IsMembers = function() return members end }
local magic, combat = 60, 75
local playerAPI = {
    GetLevelUncapped = function(skill)
        assert(skill == "magic")
        return magic
    end,
    GetCombatLevel = function() return combat end,
}
local function item(itemID, count)
    return { obj = { id = itemID }, count = count or 1 }
end
local settings = Settings.Normalize()
local function read(options)
    replaceContainers()
    local available = ItemTeleports.ReadAvailable(inventoryAPI, cfg, worldAPI,
        playerAPI, settings, options or { skillTypes = { MAGIC = "magic" } })
    for _, id in ipairs(calls) do assert(id ~= 30, "bank inventory must never be scanned") end
    return available
end
local tabletKey = "item:lumbridge_teleport:lumbridge"
local gloryKey = "item:amulet_of_glory:edgeville"
local ringKey = "item:ring_of_duelling:castle_wars"
local kinshipKey = "item:ring_of_kinship:daemonheim"

bank = { item(8008) }
assert(next(read()) == nil, "banked items do not supply item teleports")
backpack = { item(8008) }
assert(read()[tabletKey] == true)
local first = read()
backpack = { item(8008, 2), item(8008, 1) }
local duplicate = read()
assert(duplicate[tabletKey] and next(duplicate) == tabletKey,
    "duplicates and stack counts share one access key")
backpack = { item(8008, 0) }
assert(not read()[tabletKey])
backpack = { { obj = nil, count = 1 }, item(1704) }
assert(next(read()) == nil, "empty/noted or uncharged items cannot grant access")
backpack = { item(8008) }
replaceContainers()
containers[10] = container(backpack, false)
assert(next(ItemTeleports.ReadAvailable(inventoryAPI, cfg, worldAPI,
    playerAPI, settings)) == nil, "invalid inventory must clear old positives")
assert(first[tabletKey], "previous snapshots must remain immutable")
backpack = {}

backpack = { item(1712) }
assert(read()[gloryKey])
backpack = {}
worn = { item(1706) }
assert(read()[gloryKey], "a wearable item retains its key when moved to equipment")
worn = {}
backpack = { item(15707) }
assert(read()[kinshipKey])
settings.equipment.ring_of_kinship = false
assert(not read()[kinshipKey])
settings.equipment.ring_of_kinship = true
backpack = {}
worn = { item(15707) }
assert(read()[kinshipKey], "worn specialised item is available independently")
worn = { item(9000) }
assert(read()["item:worn_only:worn"])
backpack = { item(9000) }
worn = {}
assert(not read()["item:worn_only:worn"], "equipped-only item cannot be used from backpack")
backpack = {}

settings.passages[1].slots[2] = "ring_of_duelling"
backpack = { item(44542) }
local passageKey = "passage:red:2:ring_of_duelling:castle_wars"
assert(read()[passageKey] and not read()[ringKey],
    "configured Passage does not require the original ring or a ready flag")
local context = { options = { useItemTeleports = true,
    availableItemTeleports = read(), transportTimes = { item_teleports = 3 } },
    directDistance = 11, minimumTransportDistance = 10 }
assert(ItemTeleports.IsEnabled(context))
local sources = ItemTeleports.GetSources(context)
assert(#sources == 1 and sources[1].transport.itemTeleportKey == passageKey
    and sources[1].transport.kind == "Item teleport"
    and sources[1].transport.name == "Castle Wars"
    and sources[1].transport.instruction ==
        "Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars"
    and sources[1].x == 2442 and sources[1].z == 3089
    and sources[1].level == 0 and sources[1].cost == 3
    and sources[1].originX == nil and sources[1].originZ == nil,
    "Passage instructions separate the item from its slot and destination; the icon identifies colour")
context.directDistance = 10
assert(not ItemTeleports.IsEnabled(context),
    "transport threshold is exclusive at the boundary")
context.directDistance = 11
context.options.useItemTeleports = false
assert(not ItemTeleports.IsEnabled(context)
    and #ItemTeleports.GetSources(context) == 0)
context.options.useItemTeleports = true
context.options.availableItemTeleports = nil
assert(not ItemTeleports.IsEnabled(context)
    and #ItemTeleports.GetSources(context) == 0)
settings.passages[1].slots[2] = ""
assert(not read()[passageKey], "an unconfigured Passage supplies no sources")
settings.passages[1].slots[2] = "ring_of_duelling"
backpack = { item(44540) }
assert(not read()[passageKey], "unattuned Passage is not a colour")
backpack = { item(44543) }
assert(not read()[passageKey], "different colour must not borrow this layout")
settings.passages[2].slots[1] = "amulet_of_glory"
local purpleKey = "passage:purple:1:amulet_of_glory:edgeville"
assert(read()[purpleKey] and not read()[passageKey],
    "different colours retain distinct contents")
backpack = { item(44542), item(44543), item(44544) }
local both = read()
assert(both[passageKey] and both[purpleKey]
    and not both["passage:green:2:ring_of_duelling:castle_wars"],
    "only two configured, carried colours may supply access")
backpack = { item(44542), item(44542) }
assert(read()[passageKey] and not read()[purpleKey],
    "two copies of the same colour still supply one access key")
settings.passages[1].slots[3] = "ring_of_duelling"
assert(read()[passageKey]
    and not read()["passage:red:3:ring_of_duelling:castle_wars"],
    "a duplicate slot is repaired without discarding the first valid slot")
settings.passages[1].slots[3] = "unknown"
assert(read()[passageKey], "unknown slots cannot disable other valid slots")
settings.passages[1].slots[3] = ""
backpack = {}
bank = { item(44542) }
assert(not read()[passageKey], "banked Passage supplies no sources")
local previousSettings = settings
settings = Settings.Normalize({ passages = {
    purple = { ready = false, slots = {
        "", "ring_of_duelling", "", "", "", "",
    } },
    yellow = { ready = false, slots = {
        "", "", "", "", "", "amulet_of_glory",
    } },
} })
backpack = { item(44543), item(44545) }
assert(read()["passage:purple:2:ring_of_duelling:castle_wars"]
    and read()["passage:yellow:6:amulet_of_glory:edgeville"],
    "legacy readiness is ignored while its first two nonempty colours remain usable")
settings = {
    equipment = previousSettings.equipment,
    passages = {
        { colour = "red", slots = {
            "", "ring_of_duelling", "", "", "", "",
        } },
        { colour = "red", slots = {
            "amulet_of_glory", "", "", "", "", "",
        } },
        { colour = "green", slots = {
            "amulet_of_glory", "", "", "", "", "",
        } },
    },
}
backpack = { item(44542), item(44544) }
local repaired = read()
assert(repaired[passageKey]
    and not repaired["passage:red:1:amulet_of_glory:edgeville"]
    and not repaired["passage:green:1:amulet_of_glory:edgeville"],
    "duplicate colours are cleared and a third profile cannot supply sources")
settings = previousSettings


-- All required state is checked against only the current character/world.
backpack = { item(9999), item(42) }
cfg.Quest = {
    { name = "Completed quest", hasFinishedQuest = true },
    { name = "Started quest", hasStartedQuest = true },
}
cfg.Achievement = { { name = "Completed achievement", progress = -2 } }
local accessible = "item:gated:accessible"
assert(read()[accessible] and not read()["item:gated:blocked"]
    and not read()["item:gated:advanced"],
    "family requirements combine with per-destination gates and forbidden items")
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
assert(read({ skillTypes = { MAGIC = "magic" },
    completedQuests = { ["Completed quest"] = true },
    startedQuests = { ["Started quest"] = true },
    completedAchievements = { ["Completed achievement"] = true } })[accessible],
    "explicit injected requirement snapshots can replace live config")
backpack = {}
worn = { item(9999) }
replaceContainers()
containers[10] = container(backpack, false)
local unknownBackpack = ItemTeleports.ReadAvailable(inventoryAPI, cfg,
    worldAPI, playerAPI, settings, { skillTypes = { MAGIC = "magic" } })
assert(unknownBackpack[accessible] and not unknownBackpack["item:gated:blocked"],
    "an unavailable backpack cannot prove that a forbidden item is absent")
worn = {}


-- Switch back to the real catalogue to catch ID and landing drift.
package.loaded[providerName] = nil
package.loaded[settingsName] = nil
package.loaded[catalogueName] = originalCatalogue
local real = require(providerName)
local realFamilies = {}
for _, family in ipairs(real.families) do realFamilies[family.id] = family end
assert(realFamilies.ring_of_duelling and realFamilies.ring_of_duelling.itemIDs[1] == 2566)
local realTablet
for _, family in ipairs(real.families) do
    for _, itemID in ipairs(family.itemIDs) do
        if itemID == 8008 then realTablet = family end
    end
end
assert(realTablet, "real catalogue includes the consumable Lumbridge tablet")
local realDestination
for _, destination in ipairs(realTablet.destinations) do
    if destination.name == "Lumbridge" then realDestination = destination end
end
assert(realDestination and realDestination.x == 3219
    and realDestination.z == 3248 and realDestination.level == 0
    and realDestination.action == "Break")
backpack = { item(8008) }
replaceContainers()
local actual = real.ReadAvailable(inventoryAPI, cfg, worldAPI, playerAPI,
    require(settingsName).Normalize())
local actualKey = "item:" .. realTablet.id .. ":" .. realDestination.id
assert(actual[actualKey], "a carried real tablet produces its catalogue access key")
local actualSources = real.GetSources({ options = {
    useItemTeleports = true, availableItemTeleports = actual,
} })
local foundTablet
for _, source in ipairs(actualSources) do
    if source.transport.itemTeleportKey == actualKey then foundTablet = source end
end
assert(foundTablet and foundTablet.transport.instruction
    == "Break Lumbridge teleport to Lumbridge"
    and foundTablet.x == 3219 and foundTablet.z == 3248,
    "real tablet source must retain its landing and player-facing action")
package.loaded[providerName] = originalProvider
package.loaded[settingsName] = originalSettings
package.loaded[catalogueName] = originalCatalogue

print("item teleport provider tests passed")

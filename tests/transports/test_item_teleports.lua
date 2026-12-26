package.path = "./?.lua;./?/init.lua;" .. package.path

local Fixture = require("tests/transports/item_teleport_fixture")
local backpack, worn, bank = {}, {}, {}
local h = Fixture.new(function() return backpack, worn, bank, true, 60, 75 end)
local ItemTeleports, Settings = h.ItemTeleports, h.Settings
local cfg, inventoryAPI = h.cfg, h.inventoryAPI
local worldAPI, playerAPI = h.worldAPI, h.playerAPI
local containers, container = h.containers, h.container
local function replaceContainers() h:ReplaceContainers() end
local item = h.item
local settings = Settings.Normalize()
local function read(options) return h:Read(settings, options) end

assert(
    ItemTeleports.families == h.fixture.families
        and ItemTeleports.destinations[1] == h.fixture.families[1].destinations[1]
)
assert(ItemTeleports.ContainerIDs(cfg) == 10)
local invID, wornID = ItemTeleports.ContainerIDs(cfg)
assert(invID == 10 and wornID == 20, "resolve named worn inventory through config iteration, not a guessed ID")
assert(select(2, ItemTeleports.ContainerIDs({ Inv = { INV = h.inventoryConfig } })) == nil)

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
assert(duplicate[tabletKey] and next(duplicate) == tabletKey, "duplicates and stack counts share one access key")
backpack = { item(8008, 0) }
assert(not read()[tabletKey])
backpack = { { obj = nil, count = 1 }, item(1704) }
assert(next(read()) == nil, "empty/noted or uncharged items cannot grant access")
backpack = { item(8008) }
replaceContainers()
containers[10] = container(backpack, false)
assert(
    next(ItemTeleports.ReadAvailable(inventoryAPI, cfg, worldAPI, playerAPI, settings)) == nil,
    "invalid inventory must clear old positives"
)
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
assert(
    read()[passageKey] and not read()[ringKey],
    "configured Passage does not require the original ring or a ready flag"
)
local context = {
    options = { useItemTeleports = true, availableItemTeleports = read(), transportTimes = { item_teleports = 3 } },
    directDistance = 11,
    minimumTransportDistance = 10,
}
assert(ItemTeleports.IsEnabled(context))
backpack = {}
worn = { item(9999) }
cfg.Quest = {
    { name = "Completed quest", hasFinishedQuest = true },
    { name = "Started quest", hasStartedQuest = true },
}
cfg.Achievement = { { name = "Completed achievement", progress = -2 } }
local accessible = "item:gated:accessible"
replaceContainers()
containers[10] = container(backpack, false)
local unknownBackpack =
    ItemTeleports.ReadAvailable(inventoryAPI, cfg, worldAPI, playerAPI, settings, { skillTypes = { MAGIC = "magic" } })
assert(
    unknownBackpack[accessible] and not unknownBackpack["item:gated:blocked"],
    "an unavailable backpack cannot prove that a forbidden item is absent"
)
h:Restore()
print("item teleport provider tests passed")

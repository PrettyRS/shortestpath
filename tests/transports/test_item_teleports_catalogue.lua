package.path = "./?.lua;./?/init.lua;" .. package.path

local Fixture = require("tests/transports/item_teleport_fixture")
local backpack, worn, bank = {}, {}, {}
local h = Fixture.new(function() return backpack, worn, bank, true, 60, 75 end)
local inventoryAPI, cfg = h.inventoryAPI, h.cfg
local worldAPI, playerAPI = h.worldAPI, h.playerAPI
local item = h.item
local function replaceContainers() h:ReplaceContainers() end
local catalogueName, settingsName, providerName = h.catalogueName, h.settingsName, h.providerName
local originalCatalogue = h.originalCatalogue

h:Restore()

package.loaded[providerName] = nil
package.loaded[settingsName] = nil
package.loaded[catalogueName] = originalCatalogue
local real = require(providerName)
local realFamilies = {}
for _, family in ipairs(real.families) do
    realFamilies[family.id] = family
end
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
assert(
    realDestination
        and realDestination.x == 3219
        and realDestination.z == 3248
        and realDestination.level == 0
        and realDestination.action == "Break"
)
backpack = { item(8008) }
replaceContainers()
local actual = real.ReadAvailable(inventoryAPI, cfg, worldAPI, playerAPI, require(settingsName).Normalize())
local actualKey = "item:" .. realTablet.id .. ":" .. realDestination.id
assert(actual[actualKey], "a carried real tablet produces its catalogue access key")
local actualSources =
    real.GetSources({ options = {
        useItemTeleports = true,
        availableItemTeleports = actual,
    } })
local foundTablet
for _, source in ipairs(actualSources) do
    if source.transport.itemTeleportKey == actualKey then foundTablet = source end
end
assert(
    foundTablet
        and foundTablet.transport.instruction == "Break Lumbridge teleport to Lumbridge"
        and foundTablet.x == 3219
        and foundTablet.z == 3248,
    "real tablet source must retain its landing and player-facing action"
)
h:Restore()
print("item teleport catalogue tests passed")

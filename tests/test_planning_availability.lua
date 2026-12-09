package.path = "./?.lua;./?/init.lua;" .. package.path

local Availability = require("src/runtime/availability")
local Lodestones = require("src/transports/lodestones")
local OrthenDevices = require("src/transports/orthen_devices")
local Scanner = require("src/transports/spellbook_scanner")

local oldLodestones, oldOrthen, oldSpells = Lodestones.ReadUnlocks, OrthenDevices.ReadUnlocks, Scanner.ReadCastable
local calls = { lodestones = 0, orthen = 0, spells = 0, items = 0, character = 0 }
Lodestones.ReadUnlocks = function()
    calls.lodestones = calls.lodestones + 1
    return { Lumbridge = true }
end
OrthenDevices.ReadUnlocks = function()
    calls.orthen = calls.orthen + 1
    return { ["Base Camp"] = true }, "variables"
end
Scanner.ReadCastable = function()
    calls.spells = calls.spells + 1
    return { ["Varrock Teleport"] = true }, "live", { sprites = { ["Varrock Teleport"] = 42 } }
end

local availability = Availability.new()
function availability.UpdateCharacter(_)
    calls.character = calls.character + 1
end
availability.items.Refresh = function(itemAccess, force, enabled)
    calls.items = calls.items + 1
    assert(force == true)
    itemAccess.available = enabled and { passage = true } or {}
end

availability:RefreshForPlanning({
    useLodestones = false,
    useOrthenDevices = false,
    useSpellbookTeleports = false,
    useItemTeleports = true,
})
assert(calls.character == 1 and calls.items == 1)
assert(
    calls.lodestones == 0 and calls.orthen == 0 and calls.spells == 0,
    "disabled families must not inspect live capabilities"
)
assert(availability.items.available.passage == true)
assert(availability.unlocks.unlockedLodestones == nil)
assert(availability.unlocks.unlockedOrthenDevices == nil)
assert(next(availability.unlocks.castableSpellbookTeleports) == nil)

availability:RefreshForPlanning({ useLodestones = true, useOrthenDevices = false, useSpellbookTeleports = false })
assert(calls.lodestones == 1 and calls.orthen == 0 and calls.spells == 0)
assert(availability.unlocks.unlockedLodestones.Lumbridge == true)
assert(next(availability.items.available) == nil, "turning off item teleports must clear old availability")

availability:RefreshForPlanning({ useLodestones = false, useOrthenDevices = true, useSpellbookTeleports = true })
assert(calls.lodestones == 1 and calls.orthen == 1 and calls.spells == 1)
assert(availability.unlocks.unlockedOrthenDevices["Base Camp"] == true)
assert(availability.unlocks.orthenUnlockState == "variables")
assert(availability.unlocks.castableSpellbookTeleports["Varrock Teleport"] == true)
assert(availability.unlocks.spellbookSprites["Varrock Teleport"] == 42)

availability:RefreshForPlanning({ useItemTeleports = false })
assert(
    calls.lodestones == 2 and calls.orthen == 2 and calls.spells == 2,
    "unspecified family settings must keep the previous default scanning behavior"
)
assert(calls.character == 4 and calls.items == 4)

Lodestones.ReadUnlocks, OrthenDevices.ReadUnlocks, Scanner.ReadCastable = oldLodestones, oldOrthen, oldSpells

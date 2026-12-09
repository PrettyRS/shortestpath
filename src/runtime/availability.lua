local PlayerSpace = require("src/runtime/player_space")
local ItemAccess = require("src/runtime/item_access")
local LinkRequirements = require("src/link_requirements")
local Lodestones = require("src/transports/lodestones")
local OrthenDevices = require("src/transports/orthen_devices")
local SpellbookScanner = require("src/transports/spellbook_scanner")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")
local Availability = {}
Availability.__index = Availability

local spellbookDestinations = { { name = "Home Teleport" } }
for _, provider in ipairs({
    StandardSpellbook,
    AncientSpellbook,
    LunarSpellbook,
}) do
    for _, teleport in ipairs(provider.destinations) do
        spellbookDestinations[#spellbookDestinations + 1] = teleport
    end
end

function Availability.new(onCharacterChanged)
    return setmetatable({
        items = ItemAccess.new(),
        onCharacterChanged = onCharacterChanged,
        unlocks = {
            unlockedLodestones = nil,
            unlockedOrthenDevices = nil,
            orthenUnlockState = "unavailable",
            castableSpellbookTeleports = {},
            spellbookSprites = {},
            spellbookScanTick = 0,
            spellbookScanState = nil,
            linkRequirements = {},
        },
    }, Availability)
end

function Availability:UpdateCharacter()
    local player = PlayerSpace.PlayerEntity()
    local characterName = player and player.displayName or nil
    if type(characterName) ~= "string" or characterName == "" then characterName = nil end
    if not self.items:SetCharacter(characterName) then return false end
    if self.onCharacterChanged then self.onCharacterChanged() end
    self:ResetUnlocks()
    return true
end

function Availability:ResetUnlocks()
    local unlocks = self.unlocks
    unlocks.unlockedLodestones = nil
    unlocks.unlockedOrthenDevices = nil
    unlocks.orthenUnlockState = "unavailable"
    unlocks.castableSpellbookTeleports = {}
    unlocks.spellbookSprites = {}
    unlocks.spellbookScanState = nil
end

function Availability.Same(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for name, value in pairs(left) do
        if value == true and right[name] ~= true then return false end
    end
    for name, value in pairs(right) do
        if value == true and left[name] ~= true then return false end
    end
    return true
end
function Availability:RefreshForPlanning(settings)
    self:UpdateCharacter()
    if settings.useLodestones ~= false then self:RefreshLodestones() end
    if settings.useOrthenDevices ~= false then self:RefreshOrthen() end
    if settings.useSpellbookTeleports ~= false then self:RefreshSpellbook() end
    self.items:Refresh(true, settings.useItemTeleports)
end

function Availability:RefreshSpellbook()
    local detectedSpells, detectedState, scanDetails = SpellbookScanner.ReadCastable(spellbookDestinations)
    local spellsChanged = false
    if detectedState == "live" and type(detectedSpells) == "table" then
        spellsChanged = not Availability.Same(self.unlocks.castableSpellbookTeleports, detectedSpells)
        self.unlocks.castableSpellbookTeleports = detectedSpells
        self.unlocks.spellbookSprites = scanDetails.sprites or {}
    end
    self.unlocks.spellbookScanState = detectedState
    return spellsChanged
end

function Availability:RefreshLodestones()
    local detectedUnlocks = Lodestones.ReadUnlocks()
    if detectedUnlocks == nil then return false end
    local changed = not Availability.Same(self.unlocks.unlockedLodestones, detectedUnlocks)
    self.unlocks.unlockedLodestones = detectedUnlocks
    return changed
end

function Availability:RefreshOrthen()
    local detectedUnlocks, detectedState = OrthenDevices.ReadUnlocks()
    self.unlocks.orthenUnlockState = detectedState or "unavailable"
    if detectedUnlocks == nil then return false end
    local changed = not Availability.Same(self.unlocks.unlockedOrthenDevices, detectedUnlocks)
    self.unlocks.unlockedOrthenDevices = detectedUnlocks
    return changed
end

function Availability:ReadLinkRequirements()
    self.unlocks.linkRequirements = LinkRequirements.Read()
    return self.unlocks.linkRequirements
end

function Availability:PollLive()
    local unlocks = self.unlocks
    unlocks.spellbookScanTick = unlocks.spellbookScanTick + 1
    local spellsChanged = false
    if unlocks.spellbookScanState ~= "live" or unlocks.spellbookScanTick % 10 == 1 then
        spellsChanged = self:RefreshSpellbook()
    end
    local lodestonesChanged = self:RefreshLodestones()
    local orthenChanged = self:RefreshOrthen()
    local detected = LinkRequirements.Read()
    local linkChanged = not LinkRequirements.Same(detected, unlocks.linkRequirements)
    unlocks.linkRequirements = detected
    return lodestonesChanged, orthenChanged, spellsChanged, linkChanged
end

return Availability

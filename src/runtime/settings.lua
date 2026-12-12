local PlayerSpace = require("src/runtime/player_space")

local Settings = {}
Settings.__index = Settings

local BOOLEAN_SETTING_DEFAULTS = {
    useLodestones = true,
    useSpellbookTeleports = true,
    useItemTeleports = true,
    useBoatTransports = true,
    useCharterShips = false,
    useSpiritTrees = true,
    useFairyRings = true,
    useOrthenDevices = true,
    useMagicCarpets = true,
}

local function storedBoolean(key, default)
    local value = PersistentDB:GetBool(key)
    if type(value) == "boolean" then return value end
    return default
end
function Settings.new()
    local values = {}
    for name, default in pairs(BOOLEAN_SETTING_DEFAULTS) do
        values[name] = storedBoolean(name, default)
    end
    local distance = PersistentDB:GetInt("minimumTeleportDistance")
    return setmetatable({
        values = values,
        minimumTeleportDistance = math.max(0, math.min(250, math.tointeger(tonumber(distance) or 0) or 0)),
    }, Settings)
end

function Settings:SetBoolean(name, enabled)
    self.values[name] = enabled
    PersistentDB:SetBool(name, enabled)
end

function Settings:SetMinimumTeleportDistance(value)
    self.minimumTeleportDistance = math.max(0, math.min(250, math.tointeger(tonumber(value) or 0) or 0))
    PersistentDB:SetInt("minimumTeleportDistance", self.minimumTeleportDistance)
end

function Settings.Callbacks(app)
    local function setBooleanSetting(name, enabled, routeReason)
        app.settings:SetBoolean(name, enabled)
        if routeReason and app.native:HasDestination() then app.native:Begin(false, routeReason) end
    end
    return {
        onLodestonesChanged = function(enabled)
            setBooleanSetting("useLodestones", enabled, "lodestone setting changed")
        end,
        getUseLodestones = function() return app.settings.values.useLodestones end,
        getUseSpellbookTeleports = function() return app.settings.values.useSpellbookTeleports end,
        onSpellbookTeleportsChanged = function(enabled)
            setBooleanSetting("useSpellbookTeleports", enabled, "spellbook setting changed")
        end,
        getUseItemTeleports = function() return app.settings.values.useItemTeleports end,
        onItemTeleportsChanged = function(enabled)
            setBooleanSetting("useItemTeleports", enabled)
            app.availability.items.dirty = true
        end,
        getItemTeleportSettings = function() return app.availability.items.settings end,
        hasItemTeleportCharacter = function() return app.availability.items.characterName ~= nil end,
        onSpecialisedEquipmentChanged = function(familyID, enabled)
            app.availability:UpdateCharacter()
            app.availability.items:SetEquipment(familyID, enabled)
        end,
        onPassageColourChanged = function(passageIndex, colour)
            app.availability:UpdateCharacter()
            return app.availability.items:SetPassageColour(passageIndex, colour)
        end,
        onPassageSlotChanged = function(passageIndex, slotIndex, familyID)
            app.availability:UpdateCharacter()
            return app.availability.items:SetPassageSlot(passageIndex, slotIndex, familyID)
        end,
        getUseBoatTransports = function() return app.settings.values.useBoatTransports end,
        onBoatTransportsChanged = function(enabled)
            setBooleanSetting("useBoatTransports", enabled, "boat setting changed")
        end,
        getUseCharterShips = function() return app.settings.values.useCharterShips end,
        onCharterShipsChanged = function(enabled)
            setBooleanSetting("useCharterShips", enabled, "charter-ship setting changed")
        end,
        getUseSpiritTrees = function() return app.settings.values.useSpiritTrees end,
        onSpiritTreesChanged = function(enabled)
            setBooleanSetting("useSpiritTrees", enabled, "spirit-tree setting changed")
        end,
        getUseFairyRings = function() return app.settings.values.useFairyRings end,
        onFairyRingsChanged = function(enabled)
            setBooleanSetting("useFairyRings", enabled, "fairy-ring setting changed")
        end,
        getUseOrthenDevices = function() return app.settings.values.useOrthenDevices end,
        onOrthenDevicesChanged = function(enabled)
            setBooleanSetting("useOrthenDevices", enabled, "Orthen-device setting changed")
        end,
        getUseMagicCarpets = function() return app.settings.values.useMagicCarpets end,
        onMagicCarpetsChanged = function(enabled)
            setBooleanSetting("useMagicCarpets", enabled, "magic-carpet setting changed")
        end,
        getMinimumTeleportDistance = function()
            return app.settings.minimumTeleportDistance
        end,
        onMinimumTeleportDistanceChanged = function(value)
            app.settings:SetMinimumTeleportDistance(value)
            if app.native:HasDestination() then app.native:Begin(false, "minimum teleport distance changed") end
        end,
        getPlayerEntity = PlayerSpace.PlayerEntity,
    }
end

return Settings

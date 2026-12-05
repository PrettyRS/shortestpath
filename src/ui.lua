local Feedback = require("src/ui_feedback")
local Settings = require("src/ui_settings")

local RoutefinderUI = {}
RoutefinderUI.__index = RoutefinderUI

local FAILURE_COLOUR = 0xFF5A5AFF
local SUCCESS_COLOUR = 0xFFE066FF

function RoutefinderUI.new(callbacks)
    return setmetatable({
        callbacks = callbacks,
        feedback = Feedback.new(callbacks),
        settings = Settings.new(callbacks),
    }, RoutefinderUI)
end

function RoutefinderUI:AdvanceLogicTick(logicEvent)
    self.settings:CheckResize()
    self.feedback:Advance(logicEvent)
end

function RoutefinderUI:SetPathCalculationActive(active)
    self.feedback:SetCalculationActive(active)
end

function RoutefinderUI:ClearPlayerMessage()
    self.feedback:ClearPlayerMessage()
end

function RoutefinderUI:ShowPlayerMessage(text, colour)
    return self.feedback:ShowPlayerMessage(text, colour)
end

function RoutefinderUI:ShowFailure(message)
    return self:ShowPlayerMessage(message, FAILURE_COLOUR)
end

function RoutefinderUI:ShowDestinationReached()
    return self:ShowPlayerMessage("Destination reached", SUCCESS_COLOUR)
end

function RoutefinderUI:MountSettings(panel)
    self.settings:Mount(panel)
end

function RoutefinderUI:RefreshItemTeleportSettings()
    self.settings:Refresh()
end

function RoutefinderUI:SetMenuInspectionStatus(text)
    self.settings:SetInspectionStatus(text)
end

function RoutefinderUI:SetLodestoneInstruction(name, iconSpriteID)
    self:SetTransportInstruction("Use the " .. tostring(name) .. " lodestone", nil, iconSpriteID)
end

function RoutefinderUI:SetTransportInstruction(text, iconObjectID, iconSpriteID)
    self.feedback:SetTransportInstruction(text, iconObjectID, iconSpriteID)
end

function RoutefinderUI:ClearLodestoneInstruction()
    self.feedback:ClearInstruction()
end

function RoutefinderUI:SetPlayerPosition(_coordinate)
    self.feedback:UpdateAnchors()
end

function RoutefinderUI:ClearPlayerPosition()
    self.feedback:ClearAnchors()
end

function RoutefinderUI:Destroy()
    self.feedback:Destroy()
    self.settings:Destroy()
end

return RoutefinderUI

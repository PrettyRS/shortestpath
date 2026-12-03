local RoutefinderUI = {}
RoutefinderUI.__index = RoutefinderUI

local Coordinates = require("src/coordinates")

local PLAYER_MESSAGE_EVENT = "routefinder_ephemeral_player_message"
local PLAYER_MESSAGE_TICKS = 2 * 50
local PLAYER_MESSAGE_FADE_TICKS = 0.5 * 50
local CALCULATION_INDICATOR_DELAY_TICKS = 0.6 * 50
local CALCULATION_INDICATOR_TEXT = "Still calculating..."
local FAILURE_COLOUR = 0xFF5A5AFF
local SUCCESS_COLOUR = 0xFFE066FF
local MAXIMUM_TELEPORT_DISTANCE = 250
local TELEPORT_DISTANCE_STEP = 10

function RoutefinderUI.new(callbacks)
    return setmetatable({
        callbacks = callbacks,
        status = "No route active.",
        selection = "No destination selected.",
        menuInspectionStatus = "",
        logicTick = 0,
    }, RoutefinderUI)
end

local function teleportDistanceLabel(value)
    if value <= 0 then return "Minimum teleport distance: none" end
    return string.format("Minimum teleport distance: %d tiles", value)
end

function RoutefinderUI:AdvanceLogicTick(logicEvent)
    local reportedTick = logicEvent and tonumber(logicEvent.logicTick)
    self.logicTick = reportedTick or (self.logicTick + 1)
    if self.view and self.contentPanel.visibleGlobal then
        local width, height = self.contentPanel.width, self.contentPanel.height
        if self.view.width ~= width or self.view.height ~= height then
            self.view:SetSize(width, height)
        end
    end
    if self.calculationStartedTick
        and not self.calculationIndicator
        and self.logicTick - self.calculationStartedTick
            >= CALCULATION_INDICATOR_DELAY_TICKS then
        self:_CreateCalculationIndicator()
    end
end

function RoutefinderUI:_PlayerScreenPosition()
    local player = self.callbacks.getPlayerEntity
        and self.callbacks.getPlayerEntity()
        or nil
    if not player or not player.isValid then return nil end
    return ScreenConvert.Vector3ToScreen(player.position)
end

function RoutefinderUI:_CreateLodestoneInstruction()
    if self.lodestoneInstruction or not self.lodestoneInstructionText then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return end
    self.lodestoneInstruction = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = self.lodestoneInstructionText,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 6,
        maxWidth = 260,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
end

function RoutefinderUI:_CreateCalculationIndicator()
    if self.calculationIndicator or not self.calculationStartedTick then return end
    if not self:_PlayerScreenPosition() then return end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return end
    self.calculationIndicator = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = CALCULATION_INDICATOR_TEXT,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 50,
        -- AnchoredTooltip measures with the regular 15pt font but renders its
        -- default text in bold 13pt. Reserve enough width for the full ellipsis.
        width = 160,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
end

function RoutefinderUI:SetPathCalculationActive(active)
    if active then
        if not self.calculationStartedTick then
            self.calculationStartedTick = self.logicTick
        end
        return
    end
    self.calculationStartedTick = nil
    if self.calculationIndicator then
        self.calculationIndicator:Destroy()
        self.calculationIndicator = nil
    end
end

function RoutefinderUI:ClearPlayerMessage()
    Event.Logic.Unsubscribe(PLAYER_MESSAGE_EVENT)
    self.playerMessageTicks = nil
    if self.playerMessage then
        self.playerMessage:Destroy()
        self.playerMessage = nil
    end
end

function RoutefinderUI:ShowPlayerMessage(text, colour)
    self:ClearPlayerMessage()
    local player = self.callbacks.getPlayerEntity
        and self.callbacks.getPlayerEntity()
        or nil
    if not player or not player.isValid then return false end
    local parent = ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
    if not parent then return false end
    self.playerMessage = prettyui.AnchoredTooltip.show({
        parent = parent,
        text = tostring(text),
        colour = colour,
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 50,
        maxWidth = 300,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    })
    if not self.playerMessage then return false end
    self.playerMessageTicks = PLAYER_MESSAGE_TICKS
    Event.Logic.Subscribe(PLAYER_MESSAGE_EVENT, function()
        if not self.playerMessage then
            Event.Logic.Unsubscribe(PLAYER_MESSAGE_EVENT)
            return
        end
        self.playerMessageTicks = self.playerMessageTicks - 1
        if self.playerMessageTicks <= 0 then
            self:ClearPlayerMessage()
        elseif self.playerMessageTicks <= PLAYER_MESSAGE_FADE_TICKS then
            self.playerMessage.root.alpha = self.playerMessageTicks
                / PLAYER_MESSAGE_FADE_TICKS
        end
    end)
    return true
end

function RoutefinderUI:ShowFailure(message)
    return self:ShowPlayerMessage(message, FAILURE_COLOUR)
end

function RoutefinderUI:ShowDestinationReached()
    return self:ShowPlayerMessage("Destination reached", SUCCESS_COLOUR)
end

function RoutefinderUI:Mount(contentPanel)
    -- Native content layers are cleared before every ready event, even when
    -- the host passes the same parent handle again.
    self:_DestroyContent()
    self.contentPanel = contentPanel
    self.view = prettyui.SimpleView.new(contentPanel, {
        categoryID = "auto",
        width = contentPanel.width,
        height = contentPanel.height,
    })

    self.tabs = self.view:AddTabs({
        { text = "Route", value = "route", scrollable = false },
        { text = "Settings", value = "settings", scrollable = false },
    }, {
        x = 0,
        y = 0,
        width = 0,
        widthAnchor = 1.0,
        height = 620,
        absolute = true,
        scrollable = false,
    })
    self.routePage = self.tabs:GetPage(1)
    self.settingsPage = self.tabs:GetPage(2)

    local function selected(getterName, default)
        local getter = self.callbacks[getterName]
        if not getter then return default end
        return getter() == true
    end

    local function addTransportToggle(field, text, value, y, getterName,
        callbackName, default, tooltip)
        self[field] = self.settingsPage:AddCheckboxButton({
            { text = text, value = value, selected = selected(getterName, default) },
        }, {
            x = 14,
            y = y,
            width = -28,
            widthAnchor = 1.0,
            absolute = true,
            tooltip = tooltip,
            onChange = function(_, values)
                local callback = self.callbacks[callbackName]
                if callback then callback(#values > 0) end
            end,
        })
    end

    self.settingsPage:AddTitle({
        text = "Teleports",
        x = 14,
        y = 8,
        width = -28,
        widthAnchor = 1.0,
        height = 28,
        absolute = true,
    })

    local minimumTeleportDistance = 0
    if self.callbacks.getMinimumTeleportDistance then
        minimumTeleportDistance = math.max(0, math.min(
            MAXIMUM_TELEPORT_DISTANCE,
            math.tointeger(tonumber(self.callbacks.getMinimumTeleportDistance()) or 0) or 0
        ))
    end
    self.teleportDistanceText = self.settingsPage:AddText({
        text = teleportDistanceLabel(minimumTeleportDistance),
        x = 14,
        y = 38,
        width = -28,
        widthAnchor = 1.0,
        height = 24,
        absolute = true,
    })
    self.teleportDistanceSlider = self.settingsPage:AddSlider({
        x = 14,
        y = 64,
        width = -28,
        widthAnchor = 1.0,
        absolute = true,
        min = 0,
        max = MAXIMUM_TELEPORT_DISTANCE,
        step = TELEPORT_DISTANCE_STEP,
        value = minimumTeleportDistance,
        tooltip = "Do not suggest teleports when the destination is within this many tiles.",
        onChange = function(_, value)
            value = math.tointeger(tonumber(value) or 0) or 0
            if self.teleportDistanceText then
                self.teleportDistanceText.content = teleportDistanceLabel(value)
            end
            if self.callbacks.onMinimumTeleportDistanceChanged then
                self.callbacks.onMinimumTeleportDistanceChanged(value)
            end
        end,
    })

    addTransportToggle("lodestoneToggle", "Use lodestones", "lodestones", 104,
        "getUseLodestones", "onLodestonesChanged", true,
        "Uses only lodestones detected as unlocked for this character.")
    addTransportToggle(
        "spellbookToggle", "Use spellbook teleports", "spellbooks", 148,
        "getUseSpellbookTeleports", "onSpellbookTeleportsChanged", true,
        "Uses teleport spells that the ability book reports as currently castable.")

    self.settingsPage:AddTitle({
        text = "Transports",
        x = 14,
        y = 200,
        width = -28,
        widthAnchor = 1.0,
        height = 28,
        absolute = true,
    })
    addTransportToggle("boatsToggle", "Use boats", "boats", 230,
        "getUseBoatTransports", "onBoatTransportsChanged", true,
        "Uses ferries, passenger boats, and other non-charter sea routes.")
    addTransportToggle("charterShipsToggle", "Use charter ships", "charters", 274,
        "getUseCharterShips", "onCharterShipsChanged", false,
        "Uses paid charter-ship routes when their quest requirements are met.")
    addTransportToggle(
        "spiritTreesToggle", "Use spirit trees", "spirit_trees", 318,
        "getUseSpiritTrees", "onSpiritTreesChanged", true,
        "Uses permanent and detected player-grown spirit trees.")
    addTransportToggle("fairyRingsToggle", "Use fairy rings", "fairy_rings", 362,
        "getUseFairyRings", "onFairyRingsChanged", true,
        "Uses fairy rings when current quest and access requirements are known.")
    addTransportToggle(
        "orthenDevicesToggle", "Use Orthen devices", "orthen_devices", 406,
        "getUseOrthenDevices", "onOrthenDevicesChanged", true,
        "Uses Orthen teleportation devices detected as unlocked for this character.")
    addTransportToggle(
        "magicCarpetsToggle", "Use magic carpets", "magic_carpets", 450,
        "getUseMagicCarpets", "onMagicCarpetsChanged", true,
        "Uses unlocked magic-carpet stations; paid journeys require coins.")
    self.routePage:AddSimpleButton("Inspect world map", function()
        self.callbacks.onInspectWorldMapMenu()
    end, { x = 14, y = 16, height = 40, absolute = true, width = 220 })
    self.routePage:AddText({
        text = "Surface map: right-click and choose Set Shortest Path destination. You can pan beyond the player pin.",
        x = 14,
        y = 70,
        width = -28,
        widthAnchor = 1.0,
        height = 64,
        absolute = true,
    })
    self.menuInspectionText = self.routePage:AddText({
        text = self.menuInspectionStatus,
        x = 14,
        y = 142,
        width = -28,
        widthAnchor = 1.0,
        height = 88,
        absolute = true,
    })
    self.selectionText = self.routePage:AddText({
        text = self.selection,
        x = 14,
        y = 248,
        width = -28,
        widthAnchor = 1.0,
        height = 40,
        absolute = true,
    })
    self.statusText = self.routePage:AddText({
        text = self.status,
        x = 14,
        y = 298,
        width = -28,
        widthAnchor = 1.0,
        height = 56,
        absolute = true,
    })
    self.routePage:AddSimpleButton("Clear route", function()
        self.callbacks.onClear()
    end, { x = 14, y = 370, absolute = true, width = 150 })

end

function RoutefinderUI:SetStatus(status)
    self.status = status
    if self.statusText then
        self.statusText.content = status
    end
end

function RoutefinderUI:SetMenuInspectionStatus(text)
    self.menuInspectionStatus = text
    if self.menuInspectionText then self.menuInspectionText.content = text end
end

function RoutefinderUI:SetLodestoneInstruction(name)
    self:SetTransportInstruction("Use the " .. tostring(name) .. " lodestone")
end

function RoutefinderUI:SetTransportInstruction(text)
    text = tostring(text)
    if self.lodestoneInstructionText == text and self.lodestoneInstruction then return end
    self.lodestoneInstructionText = text
    if self.lodestoneInstruction then
        self.lodestoneInstruction:SetText(text)
        self.lodestoneInstruction:Show()
    else
        self:_CreateLodestoneInstruction()
    end
end

function RoutefinderUI:ClearLodestoneInstruction()
    self.lodestoneInstructionText = nil
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
end

function RoutefinderUI:ClearPin()
    self.destination = nil
    self.selection = "No destination selected."
    if self.selectionText then self.selectionText.content = self.selection end
end

function RoutefinderUI:SetDestination(coordinate, adjusted)
    self.destination = coordinate
    self.selection = (adjusted and "Adjusted destination: " or "Chosen destination: ")
        .. Coordinates.Format(coordinate)
    if self.selectionText then self.selectionText.content = self.selection end
end


function RoutefinderUI:SetPlayerPosition(_coordinate)
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Update()
    elseif self.lodestoneInstructionText then
        self:_CreateLodestoneInstruction()
    end
    if self.calculationIndicator then
        self.calculationIndicator:Update()
    elseif self.calculationStartedTick
        and self.logicTick - self.calculationStartedTick
            >= CALCULATION_INDICATOR_DELAY_TICKS then
        self:_CreateCalculationIndicator()
    end
end

function RoutefinderUI:ClearPlayerPosition()
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Update()
    end
    if self.calculationIndicator then
        self.calculationIndicator:Update()
    end
end

function RoutefinderUI:_DestroyContent()
    if self.view then
        self.view:Destroy()
        self.view = nil
    end
    self.contentPanel = nil
    self.tabs = nil
    self.routePage = nil
    self.settingsPage = nil
    self.lodestoneToggle = nil
    self.spellbookToggle = nil
    self.boatsToggle = nil
    self.charterShipsToggle = nil
    self.spiritTreesToggle = nil
    self.fairyRingsToggle = nil
    self.orthenDevicesToggle = nil
    self.magicCarpetsToggle = nil
    self.teleportDistanceText = nil
    self.teleportDistanceSlider = nil
    self.selectionText = nil
    self.statusText = nil
    self.menuInspectionText = nil
end

function RoutefinderUI:Destroy()
    self:ClearLodestoneInstruction()
    self:ClearPlayerMessage()
    self:SetPathCalculationActive(false)
    self:_DestroyContent()
end

return RoutefinderUI

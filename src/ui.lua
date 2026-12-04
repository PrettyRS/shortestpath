local ItemTeleportCatalogue = require("data/curated/item_teleports")
local ItemTeleportSettings = require("src/item_teleport_settings")
local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")

local RoutefinderUI = {}
RoutefinderUI.__index = RoutefinderUI

local PLAYER_MESSAGE_EVENT = "routefinder_ephemeral_player_message"
local PLAYER_MESSAGE_TICKS = 2 * 50
local PLAYER_MESSAGE_FADE_TICKS = 0.5 * 50
local CALCULATION_INDICATOR_DELAY_TICKS = 0.6 * 50
local CALCULATION_INDICATOR_TEXT = "Still calculating..."
local FAILURE_COLOUR = 0xFF5A5AFF
local SUCCESS_COLOUR = 0xFFE066FF
local MAXIMUM_TELEPORT_DISTANCE = 250
local TELEPORT_DISTANCE_STEP = 10

local INSTRUCTION_ICON_SIZE = 32
local INSTRUCTION_ICON_GAP = 8

local function instructionText(text)
    return (text:gsub("\r\n", "<br>"):gsub("[\r\n]", "<br>"))
end

local function instructionContent(self, tooltip, content)
    local icon = ui.Sprite.new(content)
    icon:SetSize(INSTRUCTION_ICON_SIZE, INSTRUCTION_ICON_SIZE)
    icon:SetPos(0, math.floor((tooltip.contentHeight - INSTRUCTION_ICON_SIZE) / 2))
    icon.clickthrough = true
    if self.lodestoneInstructionObjectID then
        icon:SetAssociatedObject(self.lodestoneInstructionObjectID)
        icon.associatedObjectQuantityMode = ui.ObjectQuantityDisplayMode.NEVER
    else
        icon.spriteID = self.lodestoneInstructionSpriteID
    end
    local textX = INSTRUCTION_ICON_SIZE + INSTRUCTION_ICON_GAP
    local label = ui.Text.new(content)
    label:SetPos(textX, 0)
    label:SetSize(-textX, 0, 1.0, 1.0)
    label.content = tooltip.text
    label.font = id.Font.MUSEO_SANS_13PT_BOLD
    label.rgba = 0xE9E5DDFF
    label.maxLines = 0
    label.alignHorizontal = ui.AlignMode.TOPLEFT
    label.alignVertical = ui.AlignMode.CENTRE
    label.isShadowed = true
    label.clickthrough = true
    return { icon = icon, label = label }
end

function RoutefinderUI.new(callbacks)
    return setmetatable({
        callbacks = callbacks,
        menuInspectionStatus = "",
        logicTick = 0,
    }, RoutefinderUI)
end

local function teleportDistanceLabel(value)
    if value <= 0 then return "Minimum teleport distance: none" end
    return string.format("Minimum teleport distance: %d tiles", value)
end

local function characterItemSettings(self)
    if not self.callbacks.hasItemTeleportCharacter or not self.callbacks.hasItemTeleportCharacter() then return nil end
    local getter = self.callbacks.getItemTeleportSettings
    if not getter then return nil end
    local settings = getter()
    if type(settings) ~= "table" then return nil end
    return settings
end

local function jewelleryID(familyID)
    for index, choice in ipairs(ItemTeleportSettings.jewellery) do
        if choice == familyID then return index end
    end
    return 0
end

local function passageProfile(settings, index)
    return settings and settings.passages and settings.passages[index] or nil
end

function RoutefinderUI:AdvanceLogicTick(logicEvent)
    local reportedTick = logicEvent and tonumber(logicEvent.logicTick)
    self.logicTick = reportedTick or (self.logicTick + 1)
    if self.view and self.settingsPanel.visibleGlobal then
        local width, height = self.settingsPanel.width, self.settingsPanel.height
        if self.view.width ~= width or self.view.height ~= height then
            local activeTab = self.tabs:GetActiveIndex()
            local expanded = {}
            for index, editor in ipairs(self.passageEditors) do
                expanded[index] = editor.expanded
            end
            self:MountSettings(self.settingsPanel)
            self.tabs:SetActive(activeTab, false)
            for index, editor in ipairs(self.passageEditors) do
                editor.section:SetExpanded(expanded[index])
            end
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
    local options = {
        parent = parent,
        text = instructionText(self.lodestoneInstructionText),
        anchor = function() return self:_PlayerScreenPosition() end,
        offsetY = 6,
        maxWidth = 260,
        paddingX = 10,
        paddingY = 6,
        backgroundAlpha = 0.85,
        clickthrough = true,
    }
    if self.lodestoneInstructionObjectID or self.lodestoneInstructionSpriteID then
        local font = config.Font.MUSEO_SANS_13PT_BOLD
        local textX = INSTRUCTION_ICON_SIZE + INSTRUCTION_ICON_GAP
        options.width = math.min(options.maxWidth,
            font:GetStringWidth(options.text, false) + textX + options.paddingX * 2)
        local textWidth = options.width - textX - options.paddingX * 2
        local textHeight = font:GetStringHeightAndLineCount(
            options.text, textWidth, font.baseline, false, false, false)
        options.height = math.max(INSTRUCTION_ICON_SIZE, textHeight) + options.paddingY * 2
        options.buildContent = function(tooltip, content) return instructionContent(self, tooltip, content) end
    end
    self.lodestoneInstruction = prettyui.AnchoredTooltip.show(options)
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

function RoutefinderUI:MountSettings(settingsPanel)
    -- Native settings layers are cleared before every ready event, even when
    -- the host passes the same parent handle again.
    self:_DestroySettings()
    self.settingsPanel = settingsPanel
    self.view = prettyui.SimpleView.new(settingsPanel, {
        categoryID = "auto",
        width = settingsPanel.width,
        scrollable = false,
        height = settingsPanel.height,
    })
    self.tabs = self.view:AddTabs({
        { text = "Teleports" },
        { text = "Passages" },
        { text = "Transports" },
        { text = "Diagnostics" },
    }, { height = math.max(80, settingsPanel.height - 20) })
    local teleports = self.tabs:GetPage(1)
    local passages = self.tabs:GetPage(2)
    local transports = self.tabs:GetPage(3)
    local diagnostics = self.tabs:GetPage(4)

    local function selected(getterName, default)
        local getter = self.callbacks[getterName]
        if not getter then return default end
        return getter() == true
    end

    local function addTransportToggle(page, field, text, value, getterName, callbackName, default, tooltip)
        self[field] = page:AddCheckboxButton({
            { text = text, value = value, selected = selected(getterName, default) },
        }, {
            tooltip = tooltip,
            onChange = function(_, values)
                local callback = self.callbacks[callbackName]
                if callback then callback(#values > 0) end
            end,
        })
    end

    teleports:AddTitle("Teleports")

    local minimumTeleportDistance = 0
    if self.callbacks.getMinimumTeleportDistance then
        minimumTeleportDistance = math.max(0, math.min(
            MAXIMUM_TELEPORT_DISTANCE,
            math.tointeger(tonumber(self.callbacks.getMinimumTeleportDistance()) or 0) or 0
        ))
    end
    self.teleportDistanceText = teleports:AddText(teleportDistanceLabel(minimumTeleportDistance))
    self.teleportDistanceSlider = teleports:AddSlider({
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

    addTransportToggle(teleports, "lodestoneToggle", "Use lodestones", "lodestones",
        "getUseLodestones", "onLodestonesChanged", true,
        "Uses only lodestones detected as unlocked for this character.")
    addTransportToggle(teleports, "spellbookToggle", "Use spellbook teleports", "spellbooks",
        "getUseSpellbookTeleports", "onSpellbookTeleportsChanged", true,
        "Uses teleport spells that the ability book reports as currently castable.")

    addTransportToggle(teleports, "itemTeleportsToggle", "Use teleport items", "items",
        "getUseItemTeleports", "onItemTeleportsChanged", true,
        "Uses teleport items in your backpack or worn equipment.")

    teleports:AddText("Specialised equipment")
    self.equipmentToggles = {}
    local itemSettings = characterItemSettings(self)
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        if family.specialised then
            self.equipmentToggles[family.id] = teleports:AddCheckboxButton({
                { text = "Use " .. family.label, value = family.id,
                    selected = itemSettings and itemSettings.equipment[family.id] == true or false },
            }, {
                disabled = itemSettings == nil,
                onChange = function(_, values)
                    if not characterItemSettings(self) then
                        self:RefreshItemTeleportSettings()
                        return
                    end
                    local callback = self.callbacks.onSpecialisedEquipmentChanged
                    if callback then callback(family.id, #values > 0) end
                    self:RefreshItemTeleportSettings()
                end,
            })
        end
    end

    passages:AddTitle("Passage of the Abyss")
    passages:AddText("Contents are configured manually; charges are assumed available.")
    passages:AddText("Choose a different colour for each Passage of the Abyss.")
    local colours = {}
    for index, colour in ipairs(ItemTeleportSettings.colours) do
        colours[index] = { label = colour, id = index, order = index }
    end
    local jewellery = { { label = "Empty", id = 0, order = 0 } }
    local labels = {}
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        labels[family.id] = family.label
    end
    for index, familyID in ipairs(ItemTeleportSettings.jewellery) do
        jewellery[index + 1] = { label = labels[familyID], id = index, order = index }
    end
    self.passageEditors = {}
    for passageIndex = 1, 2 do
        local editor = { index = passageIndex, slotSelects = {}, expanded = false }
        editor.section = passages:AddCollapseButton("Passage of the Abyss " .. passageIndex, {
            expanded = false,
            onToggle = function(_, expanded) editor.expanded = expanded end,
        })
        editor.section:AddText("Colour")
        editor.colourSelect = editor.section:AddComboBox({
            entries = colours,
            selectedID = passageIndex,
            onChange = function(combo, selectedID)
                self:_SelectPassageColour(editor, combo, selectedID)
            end,
        })
        for slotIndex = 1, 6 do
            editor.section:AddText("Slot " .. slotIndex)
            editor.slotSelects[slotIndex] = editor.section:AddComboBox({
                entries = jewellery,
                selectedID = 0,
                onChange = function(combo, selectedID)
                    self:_SelectPassageSlot(editor, combo, slotIndex, selectedID)
                end,
            })
        end
        editor.statusText = editor.section:AddText("")
        self.passageEditors[passageIndex] = editor
    end
    self:RefreshItemTeleportSettings()

    transports:AddTitle("Transports")
    addTransportToggle(transports, "boatsToggle", "Use boats", "boats",
        "getUseBoatTransports", "onBoatTransportsChanged", true,
        "Uses ferries, passenger boats, and other non-charter sea routes.")
    addTransportToggle(transports, "charterShipsToggle", "Use charter ships", "charters",
        "getUseCharterShips", "onCharterShipsChanged", false,
        "Uses paid charter-ship routes when their quest requirements are met.")
    addTransportToggle(transports, "spiritTreesToggle", "Use spirit trees", "spirit_trees",
        "getUseSpiritTrees", "onSpiritTreesChanged", true,
        "Uses permanent and detected player-grown spirit trees.")
    addTransportToggle(transports, "fairyRingsToggle", "Use fairy rings", "fairy_rings",
        "getUseFairyRings", "onFairyRingsChanged", true,
        "Uses fairy rings when current quest and access requirements are known.")
    addTransportToggle(transports, "orthenDevicesToggle", "Use Orthen devices", "orthen_devices",
        "getUseOrthenDevices", "onOrthenDevicesChanged", true,
        "Uses Orthen teleportation devices detected as unlocked for this character.")
    addTransportToggle(transports, "magicCarpetsToggle", "Use magic carpets", "magic_carpets",
        "getUseMagicCarpets", "onMagicCarpetsChanged", true,
        "Uses unlocked magic-carpet stations; paid journeys require coins.")

    diagnostics:AddTitle("Diagnostics")
    diagnostics:AddSimpleButton("Inspect world map", function()
        self.callbacks.onInspectWorldMapMenu()
    end)
    self.menuInspectionText = diagnostics:AddText(self.menuInspectionStatus)
    diagnostics:AddSimpleButton("Measure map targeting", function()
        local callback = self.callbacks.onMeasureMapTargeting
        if callback then callback() end
    end)
    diagnostics:AddText("Arm measurement before selecting a map destination. Then close the map and walk to the tile "
        .. "you intended, not the route endpoint. Stand there and press Ctrl+Shift+F8 to log the difference. "
        .. "The sample survives route clearing; another diagnostic cancels measurement.")
    diagnostics:AddSimpleButton("Find POI sprites", function()
        local callback = self.callbacks.onFindPOISprites
        if callback then callback() end
    end)
    diagnostics:AddText("Open the map, let it settle, then press Ctrl+Shift+F8 to query supplied sprite IDs directly, "
        .. "even when unchanged.")
    diagnostics:AddText("Press again after panning or zooming. No toggling or flashing needed; "
        .. "map and outside-map matches are reported separately.")
    diagnostics:AddSimpleButton("Find POI definitions", function()
        local callback = self.callbacks.onFindPOIDefinitions
        if callback then callback() end
    end)
    diagnostics:AddText("Queries map-element configs immediately; the map need not be open. Includes IDs 526/536, "
        .. "bank/shop/store names, and supplied sprite matches.")
    diagnostics:AddText("Exact base/_RS3 name pairs are reported together ahead of standalone matches; "
        .. "names containing WORKSHOP or a QUEST token are excluded unless explicitly known IDs.")
    diagnostics:AddText("Visibility fields are raw; definitions do not identify rendered world-map pins or coordinates.")
    diagnostics:AddSimpleButton("Track flashing POIs", function()
        local callback = self.callbacks.onTrackFlashingPOIs
        if callback then callback() end
    end)
    diagnostics:AddText("Arm tracking, open the map, and let it settle. First Ctrl+Shift+F8 captures the POI baseline.")
    diagnostics:AddText("Toggle one POI type, then pan. Sampling stops after 15 seconds; "
        .. "press Ctrl+Shift+F8 again to finish early.")
    diagnostics:AddText("Map-area changes are logged; player pin and outside-map changes are summarized separately.")
    diagnostics:AddText("Snapshot filters affect captures, not targeting measurements or explicit POI queries/tracking; "
        .. "BEGIN/END headers are always retained.")
    self.diagnosticFilterToggles = {}
    for _, filter in ipairs(WorldMapDiagnosticFilters) do
        local enabled = filter.default
        if self.callbacks.getMapDiagnosticFilter then
            enabled = self.callbacks.getMapDiagnosticFilter(filter.key) == true
        end
        self.diagnosticFilterToggles[filter.key] = diagnostics:AddCheckboxButton({
            { text = filter.label, value = filter.key, selected = enabled, tooltip = filter.tooltip },
        }, {
            onChange = function(_, values)
                local callback = self.callbacks.onMapDiagnosticFilterChanged
                if callback then callback(filter.key, #values > 0) end
            end,
        })
    end
end

function RoutefinderUI:RefreshItemTeleportSettings()
    if not self.passageEditors then return end
    local settings = characterItemSettings(self)
    local enabled = settings ~= nil
    for familyID, control in pairs(self.equipmentToggles) do
        control:SetSelected(familyID, enabled and settings.equipment[familyID] == true, false)
        control:SetDisabled(not enabled)
    end

    for _, editor in ipairs(self.passageEditors) do
        local profile = passageProfile(settings, editor.index)
        editor.section:SetDisabled(not enabled)
        editor.colourSelect:SetDisabled(not enabled)
        local colourIndex = editor.index
        for index, colour in ipairs(ItemTeleportSettings.colours) do
            if profile and colour == profile.colour then colourIndex = index end
        end
        editor.colourSelect:Select(colourIndex, false)
        for slotIndex, combo in ipairs(editor.slotSelects) do
            local familyID = profile and profile.slots[slotIndex] or ""
            combo:Select(jewelleryID(familyID), false)
            combo:SetDisabled(not enabled)
        end
        editor.statusText.content = enabled and "" or "Log in to configure teleport items."
    end
end

function RoutefinderUI:_SelectPassageColour(editor, combo, selectedID)
    local settings = characterItemSettings(self)
    local profile = passageProfile(settings, editor.index)
    if not profile then
        self:RefreshItemTeleportSettings()
        return
    end
    local previousID = 1
    for index, colour in ipairs(ItemTeleportSettings.colours) do
        if colour == profile.colour then previousID = index end
    end
    local colour = ItemTeleportSettings.colours[selectedID]
    if not colour then
        combo:Select(previousID, false)
        return
    end
    for index, other in ipairs(settings.passages) do
        if index ~= editor.index and other.colour == colour then
            combo:Select(previousID, false)
            editor.statusText.content = "Each Passage must have a different colour."
            return
        end
    end
    local callback = self.callbacks.onPassageColourChanged
    if callback and callback(editor.index, colour) == false then
        combo:Select(previousID, false)
        editor.statusText.content = "Each Passage must have a different colour."
        return
    end
    editor.statusText.content = ""
    self:RefreshItemTeleportSettings()
end

function RoutefinderUI:_SelectPassageSlot(editor, combo, slotIndex, selectedID)
    local settings = characterItemSettings(self)
    local profile = passageProfile(settings, editor.index)
    if not profile then
        self:RefreshItemTeleportSettings()
        return
    end
    local familyID = selectedID == 0 and "" or ItemTeleportSettings.jewellery[selectedID]
    local previousID = jewelleryID(profile.slots[slotIndex])
    if familyID == nil then
        combo:Select(previousID, false)
        return
    end
    for index, existing in ipairs(profile.slots) do
        if index ~= slotIndex and familyID ~= "" and existing == familyID then
            combo:Select(previousID, false)
            editor.statusText.content = "Each jewellery type can appear only once per Passage."
            return
        end
    end
    local callback = self.callbacks.onPassageSlotChanged
    if callback and callback(editor.index, slotIndex, familyID) == false then
        combo:Select(previousID, false)
        editor.statusText.content = "Each jewellery type can appear only once per Passage."
        return
    end
    editor.statusText.content = ""
    self:RefreshItemTeleportSettings()
end

function RoutefinderUI:SetMenuInspectionStatus(text)
    self.menuInspectionStatus = text
    if self.menuInspectionText then self.menuInspectionText.content = text end
end

function RoutefinderUI:SetLodestoneInstruction(name, iconSpriteID)
    self:SetTransportInstruction("Use the " .. tostring(name) .. " lodestone", nil, iconSpriteID)
end

function RoutefinderUI:SetTransportInstruction(text, iconObjectID, iconSpriteID)
    text = tostring(text)
    if self.lodestoneInstructionText == text
        and self.lodestoneInstructionObjectID == iconObjectID
        and self.lodestoneInstructionSpriteID == iconSpriteID
        and self.lodestoneInstruction then return end
    local customContent = self.lodestoneInstructionObjectID or self.lodestoneInstructionSpriteID
        or iconObjectID or iconSpriteID
    self.lodestoneInstructionText = text
    self.lodestoneInstructionObjectID = iconObjectID
    self.lodestoneInstructionSpriteID = iconSpriteID
    if self.lodestoneInstruction and customContent then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
    if self.lodestoneInstruction then
        self.lodestoneInstruction:SetText(instructionText(text))
        self.lodestoneInstruction:Show()
    else
        self:_CreateLodestoneInstruction()
    end
end

function RoutefinderUI:ClearLodestoneInstruction()
    self.lodestoneInstructionText = nil
    self.lodestoneInstructionObjectID = nil
    self.lodestoneInstructionSpriteID = nil
    if self.lodestoneInstruction then
        self.lodestoneInstruction:Destroy()
        self.lodestoneInstruction = nil
    end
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

function RoutefinderUI:_DestroySettings()
    if self.view then
        self.view:Destroy()
        self.view = nil
    end
    self.settingsPanel = nil
    self.lodestoneToggle = nil
    self.spellbookToggle = nil
    self.itemTeleportsToggle = nil
    self.equipmentToggles = nil
    self.passageEditors = nil
    self.tabs = nil
    self.boatsToggle = nil
    self.charterShipsToggle = nil
    self.spiritTreesToggle = nil
    self.fairyRingsToggle = nil
    self.orthenDevicesToggle = nil
    self.magicCarpetsToggle = nil
    self.teleportDistanceText = nil
    self.teleportDistanceSlider = nil
    self.menuInspectionText = nil
    self.diagnosticFilterToggles = nil
end

function RoutefinderUI:Destroy()
    self:ClearLodestoneInstruction()
    self:ClearPlayerMessage()
    self:SetPathCalculationActive(false)
    self:_DestroySettings()
end

return RoutefinderUI

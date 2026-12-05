local ItemTeleports = require("src/ui_item_teleports")
local Diagnostics = require("src/ui_diagnostics_tab")

local Settings = {}
Settings.__index = Settings

local MAXIMUM_TELEPORT_DISTANCE = 250
local TELEPORT_DISTANCE_STEP = 10

local TELEPORT_TOGGLES = {
    {
        "Use lodestones",
        "lodestones",
        "getUseLodestones",
        "onLodestonesChanged",
        true,
        "Uses only lodestones detected as unlocked for this character.",
    },
    {
        "Use spellbook teleports",
        "spellbooks",
        "getUseSpellbookTeleports",
        "onSpellbookTeleportsChanged",
        true,
        "Uses teleport spells that the ability book reports as currently castable.",
    },
    {
        "Use teleport items",
        "items",
        "getUseItemTeleports",
        "onItemTeleportsChanged",
        true,
        "Uses teleport items in your backpack or worn equipment.",
    },
}

local TRANSPORT_TOGGLES = {
    {
        "Use boats",
        "boats",
        "getUseBoatTransports",
        "onBoatTransportsChanged",
        true,
        "Uses ferries, passenger boats, and other non-charter sea routes.",
    },
    {
        "Use charter ships",
        "charters",
        "getUseCharterShips",
        "onCharterShipsChanged",
        false,
        "Uses paid charter-ship routes when their quest requirements are met.",
    },
    {
        "Use spirit trees",
        "spirit_trees",
        "getUseSpiritTrees",
        "onSpiritTreesChanged",
        true,
        "Uses permanent and detected player-grown spirit trees.",
    },
    {
        "Use fairy rings",
        "fairy_rings",
        "getUseFairyRings",
        "onFairyRingsChanged",
        true,
        "Uses fairy rings when current quest and access requirements are known.",
    },
    {
        "Use Orthen devices",
        "orthen_devices",
        "getUseOrthenDevices",
        "onOrthenDevicesChanged",
        true,
        "Uses Orthen teleportation devices detected as unlocked for this character.",
    },
    {
        "Use magic carpets",
        "magic_carpets",
        "getUseMagicCarpets",
        "onMagicCarpetsChanged",
        true,
        "Uses unlocked magic-carpet stations; paid journeys require coins.",
    },
}

local function teleportDistanceLabel(value)
    if value <= 0 then return "Minimum teleport distance: none" end
    return string.format("Minimum teleport distance: %d tiles", value)
end

function Settings.new(callbacks)
    return setmetatable(
        { callbacks = callbacks, menuInspectionStatus = "", items = ItemTeleports.new(callbacks) },
        Settings
    )
end

function Settings:_AddToggles(page, descriptors)
    for _, toggle in ipairs(descriptors) do
        local getter = self.callbacks[toggle[3]]
        local selected = toggle[5]
        if getter then selected = getter() == true end
        page:AddCheckboxButton({
            { text = toggle[1], value = toggle[2], selected = selected },
        }, {
            tooltip = toggle[6],
            onChange = function(_, values)
                local callback = self.callbacks[toggle[4]]
                if callback then callback(#values > 0) end
            end,
        })
    end
end

function Settings:Mount(panel)
    -- Native settings layers are cleared before every ready event, even when
    -- the host passes the same parent handle again.
    self:Destroy()
    self.settingsPanel = panel
    self.view = prettyui.SimpleView.new(panel, {
        categoryID = "auto",
        width = panel.width,
        scrollable = false,
        height = panel.height,
    })
    self.tabs = self.view:AddTabs({
        { text = "Teleports" },
        { text = "Passages" },
        { text = "Transports" },
        { text = "Diagnostics" },
    }, { height = math.max(80, panel.height - 20) })
    local teleports = self.tabs:GetPage(1)
    local passages = self.tabs:GetPage(2)
    local transports = self.tabs:GetPage(3)
    local diagnostics = self.tabs:GetPage(4)

    teleports:AddTitle("Teleports")
    local minimumTeleportDistance = 0
    if self.callbacks.getMinimumTeleportDistance then
        minimumTeleportDistance = math.max(
            0,
            math.min(
                MAXIMUM_TELEPORT_DISTANCE,
                math.tointeger(tonumber(self.callbacks.getMinimumTeleportDistance()) or 0) or 0
            )
        )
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
    self:_AddToggles(teleports, TELEPORT_TOGGLES)
    self.items:AddEquipment(teleports)
    self.items:AddPassages(passages)
    transports:AddTitle("Transports")
    self:_AddToggles(transports, TRANSPORT_TOGGLES)
    local built = Diagnostics.Build(diagnostics, self.callbacks, self.menuInspectionStatus)
    self.menuInspectionText = built.statusText
    self.diagnosticFilterToggles = built.filterToggles
end

function Settings:CheckResize()
    if not self.view or not self.settingsPanel.visibleGlobal then return end
    local width, height = self.settingsPanel.width, self.settingsPanel.height
    if self.view.width == width and self.view.height == height then return end
    local activeTab = self.tabs:GetActiveIndex()
    local expanded = {}
    for index, editor in ipairs(self.items.passageEditors) do
        expanded[index] = editor.expanded
    end
    self:Mount(self.settingsPanel)
    self.tabs:SetActive(activeTab, false)
    for index, editor in ipairs(self.items.passageEditors) do
        editor.section:SetExpanded(expanded[index])
    end
end

function Settings:SetInspectionStatus(text)
    self.menuInspectionStatus = text
    if self.menuInspectionText then self.menuInspectionText.content = text end
end

function Settings:Refresh()
    self.items:Refresh()
end

function Settings:Destroy()
    if self.view then
        self.view:Destroy()
        self.view = nil
    end
    self.settingsPanel = nil
    self.items.equipmentToggles = nil
    self.items.passageEditors = nil
    self.tabs = nil
    self.teleportDistanceText = nil
    self.teleportDistanceSlider = nil
    self.menuInspectionText = nil
    self.diagnosticFilterToggles = nil
end

return Settings

local Components = require("tests/ui_fixture_components")
local ItemTeleportSettings = require("src/item_teleport_settings")
local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")

local Fixture = {}

function Fixture.new()
    local h = {
        nativeParent = {
            width = 420,
            height = 300,
            visibleGlobal = true,
            Destroy = function() error("the native parent belongs to the client") end,
        },
        buttons = {},
        settingsTitles = {},
        settingsCheckboxes = {},
        settingsCombos = {},
        settingsTexts = {},
        settingsCollapses = {},
        logicCallbacks = {},
        currentPlayerEntity = { isValid = true, position = { x = 3200.25, z = 3201.5 } },
        changedTransportSettings = {},
        savedDiagnosticFilters = {},
        changedDiagnosticFilters = {},
        changedItemSettings = {},
        activeCharacter = "A",
        characterSettings = { A = ItemTeleportSettings.Normalize(nil), B = ItemTeleportSettings.Normalize(nil) },
        inspections = 0,
        targetMeasurements = 0,
        poiTrackingStarts = 0,
        poiSpriteQueries = 0,
        poiDefinitionQueries = 0,
    }
    local flowHost, overlayComponent, addFlowComponent = Components.Install(h)
    ui = {
        Interfaces = { GetComponent = function() return {} end },
        Sprite = { new = overlayComponent },
        Text = { new = overlayComponent },
        AlignMode = { TOPLEFT = 0, CENTRE = 1 },
        ObjectQuantityDisplayMode = { NEVER = 0 },
    }
    id = { Component = { TOPLEVEL_V2__GAME_AREA = 1 }, Font = { MUSEO_SANS_13PT_BOLD = 13 } }
    local function overlayTextDimensions(text, wrapWidth)
        local width, lines = 0, 0
        for line in (text:gsub("<br>", "\n") .. "\n"):gmatch("(.-)\n") do
            local lineWidth = #line * 7
            width = math.max(width, lineWidth)
            lines = lines + (wrapWidth and math.max(1, math.ceil(lineWidth / wrapWidth)) or 1)
        end
        return width, lines * 18
    end
    config = {
        Font = {
            MUSEO_SANS_13PT_BOLD = {
                baseline = 18,
                GetStringWidth = function(_, text)
                    local width = overlayTextDimensions(text)
                    return width
                end,
                GetStringHeightAndLineCount = function(_, text, width)
                    local _, height = overlayTextDimensions(text, width)
                    return height
                end,
            },
        },
    }
    ScreenConvert = {
        Vector3ToScreen = function(position)
            h.projectedPosition = position
            return { x = position.x, y = position.z }
        end,
    }
    Event = {
        Logic = {
            Subscribe = function(name, callback) h.logicCallbacks[name] = callback end,
            Unsubscribe = function(name) h.logicCallbacks[name] = nil end,
        },
    }
    prettyui = {
        SimpleView = {
            new = function(parent, options)
                h.mountedParent = parent
                h.viewOptions = options
                h.settingsTitles = {}
                h.settingsCheckboxes = {}
                h.settingsCombos = {}
                h.settingsTexts = {}
                h.settingsCollapses = {}
                h.buttons = {}
                local instance = flowHost(options.height, options.scrollable)
                instance.width = options.width
                instance.resizes = 0
                function instance:SetSize(width, height)
                    self.width, self.height = width, height
                    self.resizes = self.resizes + 1
                end
                function instance:AddTabs(entries, tabOptions)
                    assert(#entries == 4 and tabOptions.height > 0)
                    local tabs = addFlowComponent(self, "tabs", tabOptions)
                    tabs.entries, tabs.options = entries, tabOptions
                    tabs.pages = {}
                    tabs.activeIndex = tabOptions.activeIndex or 1
                    for index = 1, #entries do
                        local page = flowHost(tabOptions.height - 40, entries[index].scrollable)
                        page.owner = tabs
                        page.visible = index == tabs.activeIndex
                        tabs.pages[index] = page
                    end
                    function tabs.GetPage(_, index) return tabs.pages[index] end
                    function tabs.GetActiveIndex(_) return tabs.activeIndex end
                    function tabs.SetActive(_, index, notify)
                        tabs.activeIndex = index
                        for pageIndex, page in ipairs(tabs.pages) do
                            page.visible = pageIndex == index
                        end
                        if notify and tabs.options.onChange then
                            tabs.options.onChange(tabs, index, tabs.entries[index], tabs.pages[index])
                        end
                    end
                    function tabs.Destroy(_)
                        tabs.destroyed = true
                        for _, page in ipairs(tabs.pages) do
                            page.destroyed = true
                            for _, section in ipairs(page.collapses) do
                                section.destroyed = true
                            end
                        end
                    end
                    self.tabs = tabs
                    return tabs
                end
                function instance:Destroy()
                    self.destroyed = true
                    if self.tabs then self.tabs:Destroy() end
                end
                h.viewInstance = instance
                return instance
            end,
        },
        AnchoredTooltip = {
            show = function(options)
                h.tooltipOptions = options
                h.tooltip = {
                    root = { alpha = 1 },
                    text = options.text,
                    SetText = function(self, text) self.text = text end,
                    Show = function(self) self.shown = true end,
                    Update = function(self) self.updated = (self.updated or 0) + 1 end,
                    Destroy = function(self) self.destroyed = true end,
                }
                if options.buildContent then
                    local content = {
                        width = options.width - options.paddingX * 2,
                        height = options.height - options.paddingY * 2,
                    }
                    h.tooltip.contentHeight = content.height
                    h.tooltip.contentResult = options.buildContent(h.tooltip, content)
                end
                return h.tooltip
            end,
        },
    }

    local function recordItemChange(kind, ...)
        h.changedItemSettings[#h.changedItemSettings + 1] = { kind, ... }
    end
    h.RoutefinderUI = require("src/ui")
    h.view = h.RoutefinderUI.new({
        getPlayerEntity = function() return h.currentPlayerEntity end,
        onInspectWorldMapMenu = function() h.inspections = h.inspections + 1 end,
        onMeasureMapTargeting = function() h.targetMeasurements = h.targetMeasurements + 1 end,
        onTrackFlashingPOIs = function() h.poiTrackingStarts = h.poiTrackingStarts + 1 end,
        onFindPOISprites = function() h.poiSpriteQueries = h.poiSpriteQueries + 1 end,
        onFindPOIDefinitions = function() h.poiDefinitionQueries = h.poiDefinitionQueries + 1 end,
        getMapDiagnosticFilter = function(key)
            local saved = h.savedDiagnosticFilters[key]
            if saved ~= nil then return saved end
            for _, filter in ipairs(WorldMapDiagnosticFilters) do
                if filter.key == key then return filter.default end
            end
            error("unknown diagnostic filter " .. key)
        end,
        onMapDiagnosticFilterChanged = function(key, enabled)
            h.changedDiagnosticFilters[#h.changedDiagnosticFilters + 1] = { key = key, enabled = enabled }
            h.savedDiagnosticFilters[key] = enabled
        end,
        getUseLodestones = function() return false end,
        onLodestonesChanged = function(value) h.changedTransportSettings.lodestones = value end,
        getUseSpellbookTeleports = function() return true end,
        onSpellbookTeleportsChanged = function(value) h.changedTransportSettings.spellbooks = value end,
        getUseBoatTransports = function() return true end,
        onBoatTransportsChanged = function(value) h.changedTransportSettings.boats = value end,
        getUseCharterShips = function() return false end,
        onCharterShipsChanged = function(value) h.changedTransportSettings.charters = value end,
        getUseSpiritTrees = function() return true end,
        onSpiritTreesChanged = function(value) h.changedTransportSettings.spirit_trees = value end,
        getUseFairyRings = function() return true end,
        onFairyRingsChanged = function(value) h.changedTransportSettings.fairy_rings = value end,
        getUseOrthenDevices = function() return true end,
        onOrthenDevicesChanged = function(value) h.changedTransportSettings.orthen_devices = value end,
        getUseMagicCarpets = function() return true end,
        onMagicCarpetsChanged = function(value) h.changedTransportSettings.magic_carpets = value end,
        getUseItemTeleports = function() return true end,
        onItemTeleportsChanged = function(value) h.changedTransportSettings.items = value end,
        hasItemTeleportCharacter = function() return h.activeCharacter ~= nil end,
        getItemTeleportSettings = function() return h.characterSettings[h.activeCharacter] end,
        onSpecialisedEquipmentChanged = function(familyID, enabled)
            recordItemChange("equipment", familyID, enabled)
            h.characterSettings[h.activeCharacter].equipment[familyID] = enabled
        end,
        onPassageColourChanged = function(index, colour)
            for otherIndex, profile in ipairs(h.characterSettings[h.activeCharacter].passages) do
                if otherIndex ~= index and profile.colour == colour then return false end
            end
            recordItemChange("colour", index, colour)
            h.characterSettings[h.activeCharacter].passages[index].colour = colour
            return true
        end,
        onPassageSlotChanged = function(index, slotIndex, familyID)
            local slots = h.characterSettings[h.activeCharacter].passages[index].slots
            for otherIndex, existing in ipairs(slots) do
                if otherIndex ~= slotIndex and familyID ~= "" and familyID == existing then return false end
            end
            recordItemChange("slot", index, slotIndex, familyID)
            slots[slotIndex] = familyID
            return true
        end,
        getMinimumTeleportDistance = function() return 100 end,
        onMinimumTeleportDistanceChanged = function(value) h.selectedTeleportDistance = value end,
    })
    return h
end

return Fixture

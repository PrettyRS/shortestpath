package.path = "./?.lua;./?/init.lua;" .. package.path

local viewOptions
local viewInstance
local mountedParent
local nativeParent = {
    width = 420, height = 300, visibleGlobal = true,
    Destroy = function() error("the native parent belongs to the client") end,
}
local buttons = {}
local settingsTitles = {}
local settingsCheckboxes = {}
local settingsCombos = {}
local settingsTexts = {}
local settingsCollapses = {}
local sliderOptions
local tooltipOptions
local tooltip
local projectedPosition
local logicCallbacks = {}

local function textComponent(options)
    local component = { text = options.text, writes = 0 }
    return setmetatable(component, {
        __index = function(self, key)
            if key == "content" then return self.text end
        end,
        __newindex = function(self, key, value)
            if key == "content" then
                self.text = value
                self.writes = self.writes + 1
            else
                rawset(self, key, value)
            end
        end,
    })
end

local function addFlowComponent(host, kind, options, text)
    options = options or {}
    assert(options.y == nil and not options.absolute, "native settings controls must remain in scrollable flow")
    local heights = { title = 34, text = 28, checkbox = 44, slider = 40, button = 44, combo = 40,
        collapse = 36, tabs = options.height }
    local component = text and textComponent({ text = text }) or {}
    component.owner = host
    component.y = host.contentHeight
    component.height = heights[kind]
    host.contentHeight = host.contentHeight + component.height
    host.scrollbarVisible = host.scrollable and host.contentHeight > host.height
    return component
end

local function flowHost(height, scrollable)
    local host = { height = height, contentHeight = 0, scrollY = 0, scrollable = scrollable ~= false,
        scrollbarVisible = false, collapses = {} }
    function host:ScrollBy(delta)
        assert(self.scrollable)
        self.scrollY = math.max(0, math.min(math.max(0, self.contentHeight - self.height), self.scrollY + delta))
    end
    function host:AddTitle(value)
        local title = type(value) == "string" and value or value.text
        local component = addFlowComponent(self, "title", type(value) == "table" and value or nil, title)
        settingsTitles[#settingsTitles + 1] = component
        return component
    end
    function host:AddText(value)
        local text = type(value) == "string" and value or value.text
        local component = addFlowComponent(self, "text", type(value) == "table" and value or nil, text)
        settingsTexts[#settingsTexts + 1] = component
        return component
    end
    function host:AddCheckboxButton(choices, options)
        local control = addFlowComponent(self, "checkbox", options)
        control.choice = choices[1]
        control.options = options
        control.disabled = options.disabled == true
        function control:SetSelected(value, selected, notify)
            assert(value == choices[1].value)
            self.choice.selected = selected
            if notify then self.options.onChange(self, selected and { value } or {}, value, selected) end
        end
        function control:SetDisabled(disabled) self.disabled = disabled end
        settingsCheckboxes[choices[1].value] = control
        return control
    end
    function host:AddComboBox(options)
        local combo = addFlowComponent(self, "combo", options)
        combo.entries = options.entries
        combo.options = options
        combo.selectedID = options.selectedID
        combo.disabled = options.disabled == true
        function combo:Select(selectedID, notify)
            for _, entry in ipairs(self.entries) do
                if entry.id == selectedID then
                    self.selectedID = selectedID
                    if notify then self.options.onChange(self, selectedID, entry.label, "selected") end
                    return true
                end
            end
            return false
        end
        function combo:SetDisabled(disabled) self.disabled = disabled end
        settingsCombos[#settingsCombos + 1] = combo
        return combo
    end
    function host:AddSlider(options)
        sliderOptions = options
        return addFlowComponent(self, "slider", options)
    end
    function host:AddSimpleButton(label, callback, options)
        local component = addFlowComponent(self, "button", options)
        buttons[label] = { callback = callback, owner = self, component = component }
        return component
    end
    function host:AddCollapseButton(label, options)
        local section = flowHost(0, false)
        section.label = label
        section.options = options
        section.owner = self
        section.expanded = options.expanded ~= false
        section.disabled = options.disabled == true
        section.header = addFlowComponent(self, "collapse", options)
        self.collapses[#self.collapses + 1] = section
        function section:SetExpanded(expanded)
            expanded = expanded == true
            if self.expanded == expanded then return end
            self.owner.contentHeight = self.owner.contentHeight + (expanded and self.contentHeight or -self.contentHeight)
            self.owner.scrollbarVisible = self.owner.contentHeight > self.owner.height
            self.expanded = expanded
            if self.options.onToggle then self.options.onToggle(self, expanded) end
        end
        function section:Toggle()
            if not self.disabled then self:SetExpanded(not self.expanded) end
        end
        function section:SetDisabled(disabled) self.disabled = disabled end
        settingsCollapses[#settingsCollapses + 1] = section
        return section
    end
    return host
end

local function overlayComponent(parent)
    local component = { parent = parent }
    function component:SetPos(x, y) self.x, self.y = x, y end
    function component:SetSize(width, height, widthMode, heightMode)
        self.width = widthMode == 1 and parent.width + width or width
        self.height = heightMode == 1 and parent.height + height or height
    end
    function component:SetAssociatedObject(objectID, ...)
        assert(select("#", ...) == 0, "item icons must omit the optional native Uint64 quantity")
        self.associatedObjectID = objectID
    end
    return component
end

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
config = { Font = { MUSEO_SANS_13PT_BOLD = {
    baseline = 18,
    GetStringWidth = function(_, text)
        local width = overlayTextDimensions(text)
        return width
    end,
    GetStringHeightAndLineCount = function(_, text, width)
        local _, height = overlayTextDimensions(text, width)
        return height
    end,
} } }
ScreenConvert = {
    Vector3ToScreen = function(position)
        projectedPosition = position
        return { x = position.x, y = position.z }
    end,
}
Event = {
    Logic = {
        Subscribe = function(name, callback) logicCallbacks[name] = callback end,
        Unsubscribe = function(name) logicCallbacks[name] = nil end,
    },
}
prettyui = {
    SimpleView = {
        new = function(parent, options)
            mountedParent = parent
            viewOptions = options
            settingsTitles = {}
            settingsCheckboxes = {}
            settingsCombos = {}
            settingsTexts = {}
            settingsCollapses = {}
            buttons = {}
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
                function tabs:GetPage(index) return self.pages[index] end
                function tabs:GetActiveIndex() return self.activeIndex end
                function tabs:SetActive(index, notify)
                    self.activeIndex = index
                    for pageIndex, page in ipairs(self.pages) do page.visible = pageIndex == index end
                    if notify and self.options.onChange then
                        self.options.onChange(self, index, self.entries[index], self.pages[index])
                    end
                end
                function tabs:Destroy()
                    self.destroyed = true
                    for _, page in ipairs(self.pages) do
                        page.destroyed = true
                        for _, section in ipairs(page.collapses) do section.destroyed = true end
                    end
                end
                self.tabs = tabs
                return tabs
            end
            function instance:Destroy()
                self.destroyed = true
                if self.tabs then self.tabs:Destroy() end
            end
            viewInstance = instance
            return instance
        end,
    },
    AnchoredTooltip = {
        show = function(options)
            tooltipOptions = options
            tooltip = {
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
                tooltip.contentHeight = content.height
                tooltip.contentResult = options.buildContent(tooltip, content)
            end
            return tooltip
        end,
    },
}

local currentPlayerEntity = { isValid = true, position = { x = 3200.25, z = 3201.5 } }
local changedTransportSettings = {}
local selectedTeleportDistance
local inspections = 0
local targetMeasurements = 0
local poiTrackingStarts = 0
local poiSpriteQueries = 0
local poiDefinitionQueries = 0
local ItemTeleportCatalogue = require("data/curated/item_teleports")
local ItemTeleportSettings = require("src/item_teleport_settings")
local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")
local savedDiagnosticFilters = {}
local changedDiagnosticFilters = {}
local activeCharacter = "A"
local characterSettings = {
    A = ItemTeleportSettings.Normalize(nil),
    B = ItemTeleportSettings.Normalize(nil),
}
local changedItemSettings = {}
local function recordItemChange(kind, ...)
    changedItemSettings[#changedItemSettings + 1] = { kind, ... }
end
local RoutefinderUI = require("src/ui")
local view = RoutefinderUI.new({
    getPlayerEntity = function() return currentPlayerEntity end,
    onInspectWorldMapMenu = function() inspections = inspections + 1 end,
    onMeasureMapTargeting = function() targetMeasurements = targetMeasurements + 1 end,
    onTrackFlashingPOIs = function() poiTrackingStarts = poiTrackingStarts + 1 end,
    onFindPOISprites = function() poiSpriteQueries = poiSpriteQueries + 1 end,
    onFindPOIDefinitions = function() poiDefinitionQueries = poiDefinitionQueries + 1 end,
    getMapDiagnosticFilter = function(key)
        local saved = savedDiagnosticFilters[key]
        if saved ~= nil then return saved end
        for _, filter in ipairs(WorldMapDiagnosticFilters) do
            if filter.key == key then return filter.default end
        end
        error("unknown diagnostic filter " .. key)
    end,
    onMapDiagnosticFilterChanged = function(key, enabled)
        changedDiagnosticFilters[#changedDiagnosticFilters + 1] = { key = key, enabled = enabled }
        savedDiagnosticFilters[key] = enabled
    end,
    getUseLodestones = function() return false end,
    onLodestonesChanged = function(value) changedTransportSettings.lodestones = value end,
    getUseSpellbookTeleports = function() return true end,
    onSpellbookTeleportsChanged = function(value) changedTransportSettings.spellbooks = value end,
    getUseBoatTransports = function() return true end,
    onBoatTransportsChanged = function(value) changedTransportSettings.boats = value end,
    getUseCharterShips = function() return false end,
    onCharterShipsChanged = function(value) changedTransportSettings.charters = value end,
    getUseSpiritTrees = function() return true end,
    onSpiritTreesChanged = function(value) changedTransportSettings.spirit_trees = value end,
    getUseFairyRings = function() return true end,
    onFairyRingsChanged = function(value) changedTransportSettings.fairy_rings = value end,
    getUseOrthenDevices = function() return true end,
    onOrthenDevicesChanged = function(value) changedTransportSettings.orthen_devices = value end,
    getUseMagicCarpets = function() return true end,
    onMagicCarpetsChanged = function(value) changedTransportSettings.magic_carpets = value end,
    getUseItemTeleports = function() return true end,
    onItemTeleportsChanged = function(value) changedTransportSettings.items = value end,
    hasItemTeleportCharacter = function() return activeCharacter ~= nil end,
    getItemTeleportSettings = function() return characterSettings[activeCharacter] end,
    onSpecialisedEquipmentChanged = function(familyID, enabled)
        recordItemChange("equipment", familyID, enabled)
        characterSettings[activeCharacter].equipment[familyID] = enabled
    end,
    onPassageColourChanged = function(index, colour)
        for otherIndex, profile in ipairs(characterSettings[activeCharacter].passages) do
            if otherIndex ~= index and profile.colour == colour then return false end
        end
        recordItemChange("colour", index, colour)
        characterSettings[activeCharacter].passages[index].colour = colour
        return true
    end,
    onPassageSlotChanged = function(index, slotIndex, familyID)
        local slots = characterSettings[activeCharacter].passages[index].slots
        for otherIndex, existing in ipairs(slots) do
            if otherIndex ~= slotIndex and familyID ~= "" and familyID == existing then return false end
        end
        recordItemChange("slot", index, slotIndex, familyID)
        slots[slotIndex] = familyID
        return true
    end,
    getMinimumTeleportDistance = function() return 100 end,
    onMinimumTeleportDistanceChanged = function(value) selectedTeleportDistance = value end,
})

local function testNativeSettings()
    view:SetMenuInspectionStatus("Capture armed")
    view:MountSettings(nativeParent)
    local original = viewInstance
    assert(mountedParent == nativeParent)
    assert(viewOptions.categoryID == "auto" and viewOptions.scrollable == false)
    assert(original.width == nativeParent.width and original.height == nativeParent.height)
    assert(original.scrollY == 0 and not original.scrollbarVisible)
    assert(view.tabs.owner == original and view.tabs.options.height <= nativeParent.height)
    assert(view.menuInspectionText.content == "Capture armed")
    view:MountSettings(nativeParent)
    assert(original.destroyed and original.tabs.destroyed and viewInstance ~= original,
        "a repeated ready event must rebuild all tab pages")
    assert(view.menuInspectionText.content == "Capture armed")
    view:AdvanceLogicTick()
    assert(viewInstance == view.view, "unchanged panel dimensions should not trigger a remount")
    view.tabs:SetActive(2, false)
    view.passageEditors[2].section:Toggle()
    local beforeResize = viewInstance
    nativeParent.width, nativeParent.height = 300, 140
    view:AdvanceLogicTick()
    assert(beforeResize.destroyed and viewInstance ~= beforeResize)
    assert(viewInstance.width == 300 and viewInstance.height == 140)
    assert(view.tabs.options.height <= 140 and view.tabs:GetActiveIndex() == 2)
    assert(view.passageEditors[2].section.expanded)
    local passagePage = view.tabs:GetPage(2)
    assert(passagePage.scrollbarVisible, "expanded Passage controls must scroll inside their tab")
    passagePage:ScrollBy(passagePage.contentHeight)
    assert(passagePage.scrollY > 0 and viewInstance.scrollY == 0)
    view.tabs:SetActive(4, false)
    local diagnosticsPage = view.tabs:GetPage(4)
    local inspectButton = buttons["Inspect world map"]
    assert(diagnosticsPage.scrollbarVisible, "diagnostic filters must scroll inside their tab")
    assert(inspectButton.owner == diagnosticsPage and inspectButton.component.y + inspectButton.component.height
        <= diagnosticsPage.height, "inspection must be reachable at the top of a small settings panel")
    local trackButton = buttons["Track flashing POIs"]
    assert(trackButton.owner == diagnosticsPage, "the flashing-POI control must share the scrolling tab")
    diagnosticsPage:ScrollBy(40)
    assert(view.menuInspectionText.y >= diagnosticsPage.scrollY
        and view.menuInspectionText.y + view.menuInspectionText.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "inspection status must remain reachable by scrolling")
    local measureButton = buttons["Measure map targeting"]
    diagnosticsPage:ScrollBy(measureButton.component.y - diagnosticsPage.scrollY)
    assert(measureButton.owner == diagnosticsPage and measureButton.component.y >= diagnosticsPage.scrollY
        and measureButton.component.y + measureButton.component.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "target measurement must be reachable inside the scrolling diagnostics tab")
    measureButton.callback()
    assert(targetMeasurements > 0, "target measurement must arm from its visible settings action")
    local findButton = buttons["Find POI sprites"]
    diagnosticsPage:ScrollBy(findButton.component.y - diagnosticsPage.scrollY)
    assert(findButton.owner == diagnosticsPage and findButton.component.y >= diagnosticsPage.scrollY
        and findButton.component.y + findButton.component.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "direct sprite query must remain reachable by scrolling a small settings panel")
    findButton.callback()
    assert(poiSpriteQueries == 1, "the scrolled direct-query control must be actionable")
    local definitionsButton = buttons["Find POI definitions"]
    diagnosticsPage:ScrollBy(definitionsButton.component.y - diagnosticsPage.scrollY)
    assert(definitionsButton.owner == diagnosticsPage
        and definitionsButton.component.y >= diagnosticsPage.scrollY
        and definitionsButton.component.y + definitionsButton.component.height <= diagnosticsPage.scrollY
            + diagnosticsPage.height,
        "the immediate definition query must remain reachable by scrolling a small settings panel")
    definitionsButton.callback()
    assert(poiDefinitionQueries == 1, "the scrolled definition-query control must be actionable")
    diagnosticsPage:ScrollBy(trackButton.component.y - diagnosticsPage.scrollY)
    assert(trackButton.component.y >= diagnosticsPage.scrollY
        and trackButton.component.y + trackButton.component.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "the flashing-POI control must remain reachable by scrolling a small settings panel")
    assert(diagnosticsPage.visible, "small-panel diagnostics must be selectable")
    trackButton.callback()
    assert(poiTrackingStarts == 1, "the scrolled flashing-POI control must be actionable")
    diagnosticsPage:ScrollBy(diagnosticsPage.contentHeight)
    local lastFilter = view.diagnosticFilterToggles[WorldMapDiagnosticFilters[#WorldMapDiagnosticFilters].key]
    assert(lastFilter.y >= diagnosticsPage.scrollY
        and lastFilter.y + lastFilter.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "the final diagnostic filter must remain reachable by scrolling")
    assert(viewInstance.scrollY == 0, "diagnostic scrolling must stay inside its tab")
    view.tabs:SetActive(2, false)
    view:AdvanceLogicTick()
    assert(viewInstance.width == 300, "a settled panel must not remount again")
    nativeParent.visibleGlobal = false
    nativeParent.width = 0
    view:AdvanceLogicTick()
    assert(viewInstance.width == 300, "a hidden native panel must not collapse its content")
    nativeParent.visibleGlobal = true
    nativeParent.width, nativeParent.height = 520, 400
    view:AdvanceLogicTick()
    assert(viewInstance.width == 520 and viewInstance.height == 400)
    assert(view.tabs.options.height <= 400 and view.tabs:GetActiveIndex() == 2)
    assert(view.passageEditors[2].section.expanded)
end

local function testSettings()
    local tabs = view.tabs
    assert(#tabs.entries == 4)
    for index, label in ipairs({ "Teleports", "Passages", "Transports", "Diagnostics" }) do
        assert(tabs.entries[index].text == label)
        assert(settingsTitles[index].content == (index == 2 and "Passage of the Abyss" or label))
        assert(settingsTitles[index].owner == tabs:GetPage(index))
        assert(tabs:GetPage(index).scrollable)
    end
    for index = 1, 4 do
        tabs:SetActive(index, false)
        for pageIndex = 1, 4 do
            assert(tabs:GetPage(pageIndex).visible == (pageIndex == index))
        end
    end
    assert(view.teleportDistanceSlider.owner == tabs:GetPage(1))
    assert(view.menuInspectionText.owner == tabs:GetPage(4))
    local expected = {
        lodestones = false,
        spellbooks = true,
        items = true,
        boats = true,
        charters = false,
        spirit_trees = true,
        fairy_rings = true,
        orthen_devices = true,
        magic_carpets = true,
    }
    for value, initial in pairs(expected) do
        local control = assert(settingsCheckboxes[value], "missing transport preference " .. value)
        local page = (value == "boats" or value == "charters" or value == "spirit_trees"
            or value == "fairy_rings" or value == "orthen_devices" or value == "magic_carpets") and 3 or 1
        assert(control.owner == tabs:GetPage(page), "transport toggle on wrong page: " .. value)
        assert(control.choice.selected == initial)
        assert(type(control.options.tooltip) == "string" and #control.options.tooltip > 0)
        control.options.onChange(nil, initial and {} or { value })
        assert(changedTransportSettings[value] == not initial, "toggle must update " .. value)
    end
    assert(sliderOptions.min == 0 and sliderOptions.max == 250)
    assert(sliderOptions.step == 10 and sliderOptions.value == 100)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: 100 tiles")
    sliderOptions.onChange(nil, 0)
    assert(selectedTeleportDistance == 0)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: none")
    sliderOptions.onChange(nil, 250)
    assert(selectedTeleportDistance == 250)
    assert(view.teleportDistanceText.content == "Minimum teleport distance: 250 tiles")
    assert(sliderOptions.tooltip == "Do not suggest teleports when the destination is within this many tiles.")
end

local function testItemSettingsControls()
    local specialised = {}
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        if family.specialised then
            specialised[#specialised + 1] = family
            local toggle = assert(settingsCheckboxes[family.id])
            assert(toggle.owner == view.tabs:GetPage(1))
            assert(toggle.choice.text == "Use " .. family.label)
            assert(toggle.choice.selected and not toggle.disabled)
        end
    end
    assert(#specialised > 1, "catalogue should offer independent specialised equipment choices")
    assert(settingsCheckboxes.items.choice.text == "Use teleport items")
    assert(settingsCheckboxes.items.options.tooltip == "Uses teleport items in your backpack or worn equipment.")
    assert(settingsCheckboxes.items.choice.selected)
    assert(#settingsTitles == 4, "settings have four tabbed sections")
    settingsCheckboxes.items.options.onChange(nil, {})
    assert(changedTransportSettings.items == false)
    local captions = {}
    for _, component in ipairs(settingsTexts) do
        captions[component.content] = component
        assert(not component.content:lower():find("ready"), "no charge confirmation control or wording")
    end
    assert(captions["Specialised equipment"].owner == view.tabs:GetPage(1))
    assert(captions["Contents are configured manually; charges are assumed available."].owner
        == view.tabs:GetPage(2))
    assert(captions["Choose a different colour for each Passage of the Abyss."].owner
        == view.tabs:GetPage(2))
    for value, control in pairs(settingsCheckboxes) do
        assert(not value:find("ready") and control.owner ~= view.tabs:GetPage(2))
    end

    local first = specialised[1].id
    local second = specialised[2].id
    settingsCheckboxes[first].options.onChange(nil, {})
    assert(characterSettings.A.equipment[first] == false)
    assert(settingsCheckboxes[first].choice.selected == false)
    assert(settingsCheckboxes[second].choice.selected == true)
    settingsCheckboxes[first].options.onChange(nil, { first })
    assert(settingsCheckboxes[first].choice.selected)
    assert(changedItemSettings[#changedItemSettings][1] == "equipment")
    return first, specialised
end

local function testPassageSettings()
    local editors = assert(view.passageEditors)
    local page = view.tabs:GetPage(2)
    assert(#settingsCollapses == 2 and #editors == 2)
    assert(#settingsCombos == 14, "two six-slot editors and two colour selectors")
    local labels = {}
    for _, family in ipairs(ItemTeleportCatalogue.families) do labels[family.id] = family.label end
    for passageIndex, editor in ipairs(editors) do
        local section = editor.section
        if section.expanded then section:Toggle() end
        assert(not section.expanded and section.owner == page)
        assert(section.label == "Passage of the Abyss " .. passageIndex)
        assert(section.options.expanded == false)
        assert(editor.index == passageIndex)
        assert(editor.colourSelect.owner == section)
        assert(editor.statusText.owner == section)
        assert(editor.colourSelect.selectedID == passageIndex and not editor.colourSelect.disabled)
        for colourIndex, colour in ipairs(ItemTeleportSettings.colours) do
            local entry = editor.colourSelect.entries[colourIndex]
            assert(entry.id == colourIndex and entry.order == colourIndex and entry.label == colour)
        end
        assert(#editor.slotSelects == 6)
        for slotIndex, combo in ipairs(editor.slotSelects) do
            assert(combo.owner == section)
            assert(combo.entries[1].id == 0 and combo.entries[1].label == "Empty")
            for choiceIndex, familyID in ipairs(ItemTeleportSettings.jewellery) do
                local choice = combo.entries[choiceIndex + 1]
                assert(choice.id == choiceIndex and choice.order == choiceIndex and choice.label == labels[familyID])
            end
            assert(combo.selectedID == 0 and not combo.disabled)
            assert(settingsCombos[(passageIndex - 1) * 7 + slotIndex + 1] == combo)
        end
        section:Toggle()
        assert(section.expanded and editor.expanded and page.scrollbarVisible)
        section:Toggle()
        assert(not section.expanded and not editor.expanded)
    end
    assert(editors[1].section ~= editors[2].section)
    assert(not settingsCheckboxes.ready and not settingsCheckboxes["Ready to use"])
end

local function testPassageInteractions()
    local first, second = view.passageEditors[1], view.passageEditors[2]
    local red, purple = characterSettings.A.passages[1], characterSettings.A.passages[2]
    assert(red.colour == "red" and purple.colour == "purple")
    local ringID = ItemTeleportSettings.jewellery[8]
    first.slotSelects[2]:Select(8, true)
    assert(red.slots[2] == ringID and red.slots[1] == "" and purple.slots[2] == "")
    assert(changedItemSettings[#changedItemSettings][4] == ringID)
    local before = #changedItemSettings
    first.slotSelects[3]:Select(8, true)
    assert(#changedItemSettings == before and first.slotSelects[3].selectedID == 0)
    assert(first.statusText.content == "Each jewellery type can appear only once per Passage.")
    first.slotSelects[3]:Select(1, true)
    assert(red.slots[3] == "amulet_of_glory" and first.statusText.content == "")
    first.slotSelects[3]:Select(8, true)
    assert(first.slotSelects[3].selectedID == 1 and red.slots[3] == "amulet_of_glory")
    assert(first.statusText.content == "Each jewellery type can appear only once per Passage.")
    first.slotSelects[3]:Select(2, true)
    assert(first.statusText.content == "")
    first.slotSelects[3]:Select(1, true)
    local slotCallback = view.callbacks.onPassageSlotChanged
    view.callbacks.onPassageSlotChanged = function() return false end
    first.slotSelects[5]:Select(3, true)
    assert(first.slotSelects[5].selectedID == 0 and red.slots[5] == "")
    view.callbacks.onPassageSlotChanged = slotCallback

    for choiceIndex = 1, #ItemTeleportSettings.jewellery do
        second.slotSelects[1]:Select(choiceIndex, true)
        assert(purple.slots[1] == ItemTeleportSettings.jewellery[choiceIndex])
        assert(second.slotSelects[1].selectedID == choiceIndex and red.slots[1] == "")
    end
    second.slotSelects[1]:Select(0, true)
    assert(purple.slots[1] == "" and #purple.slots == 6)
    second.slotSelects[4]:Select(2, true)
    assert(purple.slots[4] == "combat_bracelet" and red.slots[4] == "")

    before = #changedItemSettings
    second.colourSelect:Select(1, true)
    assert(#changedItemSettings == before and purple.colour == "purple")
    assert(second.colourSelect.selectedID == 2)
    local colourCallback = view.callbacks.onPassageColourChanged
    view.callbacks.onPassageColourChanged = function() return false end
    second.colourSelect:Select(4, true)
    assert(second.colourSelect.selectedID == 2 and purple.colour == "purple")
    view.callbacks.onPassageColourChanged = colourCallback
    assert(second.statusText.content == "Each Passage must have a different colour.")
    second.colourSelect:Select(3, true)
    assert(purple.colour == "green" and red.colour == "red")
    assert(second.statusText.content == "" and second.colourSelect.selectedID == 3)
    first.colourSelect:Select(3, true)
    assert(first.colourSelect.selectedID == 1 and red.colour == "red")
    assert(first.statusText.content == "Each Passage must have a different colour.")
    first.colourSelect:Select(4, true)
    assert(red.colour == "yellow" and first.statusText.content == "")
    assert(first.slotSelects[2].selectedID == 8 and second.slotSelects[4].selectedID == 2)
end

local function testCharacterLogout(first, specialised)
    local editors = view.passageEditors
    activeCharacter = "B"
    view:RefreshItemTeleportSettings()
    assert(editors[1].colourSelect.selectedID == 1 and editors[2].colourSelect.selectedID == 2)
    assert(editors[1].slotSelects[2].selectedID == 0 and editors[2].slotSelects[4].selectedID == 0)
    assert(settingsCheckboxes[first].choice.selected)
    editors[1].slotSelects[4]:Select(2, true)
    assert(characterSettings.B.passages[1].slots[4] == "combat_bracelet")
    assert(characterSettings.A.passages[1].slots[4] == "")
    activeCharacter = nil
    view:RefreshItemTeleportSettings()
    for _, editor in ipairs(editors) do
        assert(editor.section.disabled and editor.colourSelect.disabled)
        local expanded = editor.section.expanded
        editor.section:Toggle()
        assert(editor.section.expanded == expanded, "disabled sections cannot expand")
        assert(editor.statusText.content == "Log in to configure teleport items.")
        for _, combo in ipairs(editor.slotSelects) do assert(combo.disabled and combo.selectedID == 0) end
    end
    for _, family in ipairs(specialised) do
        assert(settingsCheckboxes[family.id].disabled and not settingsCheckboxes[family.id].choice.selected)
    end
    assert(not settingsCheckboxes.items.disabled, "global master switch stays usable")
    local before = #changedItemSettings
    editors[1].slotSelects[2]:Select(8, true)
    settingsCheckboxes[first].options.onChange(nil, {})
    editors[2].colourSelect:Select(4, true)
    assert(#changedItemSettings == before, "callbacks must not save without a character")
    assert(characterSettings.B.passages[1].slots[2] == "")
    activeCharacter = "A"
    view:RefreshItemTeleportSettings()
    assert(not editors[1].colourSelect.disabled and editors[1].colourSelect.selectedID == 4)
    assert(editors[1].slotSelects[2].selectedID == 8)
    assert(editors[2].colourSelect.selectedID == 3 and editors[2].slotSelects[4].selectedID == 2)
end

local function testDiagnostics()
    local diagnosticsPage = view.tabs:GetPage(4)
    assert(buttons["Inspect world map"].owner == diagnosticsPage)
    assert(buttons["Find POI sprites"].owner == diagnosticsPage)
    assert(buttons["Find POI definitions"].owner == diagnosticsPage)
    local inspectButton = buttons["Inspect world map"].component
    local findButton = buttons["Find POI sprites"].component
    local definitionButton = buttons["Find POI definitions"].component
    local trackButton = buttons["Track flashing POIs"].component
    local lastFilter = view.diagnosticFilterToggles[WorldMapDiagnosticFilters[#WorldMapDiagnosticFilters].key]
    assert(inspectButton.y < view.menuInspectionText.y
        and view.menuInspectionText.y < findButton.y and findButton.y < definitionButton.y
        and definitionButton.y < trackButton.y and trackButton.y < lastFilter.y,
        "snapshot status, sprite and definition queries, timed probe and filters must remain in scrollable flow")
    assert(diagnosticsPage.scrollbarVisible and lastFilter.y >= diagnosticsPage.height,
        "small settings panels must scroll to the final diagnostic filter")
    local help = {}
    for _, component in ipairs(settingsTexts) do
        if component.owner == diagnosticsPage and component.y > findButton.y and component.y < trackButton.y then
            help[#help + 1] = component.content:lower()
        end
    end
    local instructions = table.concat(help, " ")
    assert(instructions:find("ctrl+shift+f8", 1, true)
        and instructions:find("unchanged", 1, true)
        and instructions:find("pan", 1, true)
        and instructions:find("outside-map", 1, true),
        "direct-query help must explain repeatable matching and independent scopes")
    diagnosticsPage:ScrollBy(lastFilter.y)
    assert(diagnosticsPage.scrollY > 0 and lastFilter.y + lastFilter.height > diagnosticsPage.scrollY,
        "the final filter must remain reachable by scrolling")
    diagnosticsPage:ScrollBy(-diagnosticsPage.contentHeight)
    assert(diagnosticsPage.scrollY == 0 and findButton.y < diagnosticsPage.height,
        "the new action and inspection status must remain reachable near the top")
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        local control = assert(view.diagnosticFilterToggles[filter.key])
        assert(control == settingsCheckboxes[filter.key] and control.owner == diagnosticsPage)
        assert(control.choice.text == filter.label and control.choice.value == filter.key)
        assert(control.choice.tooltip == filter.tooltip and control.choice.selected == filter.default)
        control:SetSelected(filter.key, true, true)
        local change = changedDiagnosticFilters[#changedDiagnosticFilters]
        assert(change.key == filter.key and change.enabled == true and savedDiagnosticFilters[filter.key] == true,
            "enabling a category must save its own key and true")
        control:SetSelected(filter.key, false, true)
        change = changedDiagnosticFilters[#changedDiagnosticFilters]
        assert(change.key == filter.key and change.enabled == false and savedDiagnosticFilters[filter.key] == false,
            "disabling a category must save its own key and false")
        if index % 2 == 0 then control:SetSelected(filter.key, true, true) end
    end
    buttons["Inspect world map"].callback()
    assert(inspections == 1, "the inspector button should arm a capture")
    buttons["Find POI sprites"].callback()
    assert(poiSpriteQueries == 2, "the direct-query button must arm its own diagnostic session")
    buttons["Find POI definitions"].callback()
    assert(poiDefinitionQueries == 2, "the definition button must query immediately, not arm a key session")
    buttons["Track flashing POIs"].callback()
    assert(poiTrackingStarts == 2, "the flashing-POI button should start its own diagnostic session")
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        assert(savedDiagnosticFilters[filter.key] == (index % 2 == 0),
            "rearming an inspection must not reset diagnostic filters")
    end
    view:SetMenuInspectionStatus("Right-click a map tile")
    assert(view.menuInspectionText.content == "Right-click a map tile")
end

local function testTransportTooltip()
    view:SetLodestoneInstruction("Lumbridge")
    local instruction = tooltip
    local anchor = tooltipOptions.anchor
    assert(tooltipOptions.text == "Use the Lumbridge lodestone")
    assert(type(anchor) == "function")
    assert(anchor().x == currentPlayerEntity.position.x)
    assert(projectedPosition == currentPlayerEntity.position)
    view:SetTransportInstruction("Cast Varrock Teleport")
    assert(instruction.text == "Cast Varrock Teleport")
    currentPlayerEntity.position = { x = 3202.5, z = 3203.25 }
    view:SetPlayerPosition({ x = 3202, z = 3203, level = 2 })
    assert(instruction.updated == 1)
    assert(anchor().x == 3202.5)
    view:ClearPlayerPosition()
    assert(instruction.updated == 2)
    view:ClearLodestoneInstruction()
    assert(instruction.destroyed and view.lodestoneInstruction == nil)
end

local function testTransportIcons()
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 15707)
    local itemTooltip = tooltip
    local content = itemTooltip.contentResult
    assert(content.icon.associatedObjectID == 15707)
    assert(content.icon.associatedObjectQuantityMode == ui.ObjectQuantityDisplayMode.NEVER)
    assert(content.icon.width == 32 and content.icon.height == 32)
    assert(content.label.x >= content.icon.x + content.icon.width + 8)
    assert(content.label.width + content.label.x == content.label.parent.width)
    assert(content.label.content == "Use Ring of kinship to Daemonheim")
    assert(content.label.maxLines == 0 and content.label.clickthrough and content.icon.clickthrough)
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 15707)
    assert(tooltip == itemTooltip and not itemTooltip.destroyed, "unchanged instructions must reuse the tooltip")
    view:SetTransportInstruction("Use Ring of kinship to Daemonheim", 44542)
    assert(itemTooltip.destroyed and tooltip.contentResult.icon.associatedObjectID == 44542,
        "an icon change must not leave the previous object displayed")
    view:SetTransportInstruction("Cast Varrock Teleport", nil, 1001)
    local spellTooltip = tooltip
    assert(spellTooltip.contentResult.icon.spriteID == 1001)
    assert(spellTooltip.contentResult.icon.associatedObjectID == nil)
    view:SetTransportInstruction("Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars", 44542)
    assert(spellTooltip.destroyed and tooltipOptions.width == 260)
    assert(tooltip.contentResult.label.content ==
        "Use Passage of the Abyss<br><br>Slot 2: Ring of duelling to Castle Wars")
    assert(tooltip.contentResult.label.height >= 4 * 18,
        "the heading, blank line and wrapped slot details must fit without clipping")
    view:SetTransportInstruction("Use portal")
    assert(tooltipOptions.buildContent == nil, "suggestions without an icon must restore plain content")
    view:SetTransportInstruction("First line\n\nSecond line")
    assert(tooltip.text == "First line<br><br>Second line",
        "text-only instruction updates must also preserve paragraph spacing")
    view:SetLodestoneInstruction("Lumbridge", 1002)
    assert(tooltip.contentResult.icon.spriteID == 1002)
    view:ClearLodestoneInstruction()
    assert(view.lodestoneInstructionObjectID == nil and view.lodestoneInstructionSpriteID == nil)
    currentPlayerEntity.isValid = false
    view:SetTransportInstruction("Cast Varrock Teleport", nil, 1001)
    assert(view.lodestoneInstruction == nil)
    currentPlayerEntity.isValid = true
    view:SetPlayerPosition({})
    assert(tooltip.contentResult.icon.spriteID == 1001, "deferred suggestions must retain their icon")
    view:ClearLodestoneInstruction()
end

local function testCalculationIndicator()
    view:SetPathCalculationActive(true)
    for _ = 1, 29 do view:AdvanceLogicTick() end
    assert(view.calculationIndicator == nil)
    view:AdvanceLogicTick()
    local indicator = tooltip
    assert(tooltipOptions.text == "Still calculating...")
    assert(tooltipOptions.width == 160)
    assert(tooltipOptions.anchor().x == currentPlayerEntity.position.x)
    view:SetPathCalculationActive(true)
    assert(view.calculationIndicator == indicator)
    view:SetPlayerPosition({ x = 3203, z = 3204, level = 2 })
    assert(indicator.updated == 1)
    view:SetPathCalculationActive(false)
    assert(indicator.destroyed and view.calculationIndicator == nil)
end

local function testPlayerMessages()
    assert(view:ShowFailure("No route"))
    local failure = tooltip
    local anchor = tooltipOptions.anchor
    assert(tooltipOptions.text == "No route")
    assert(tooltipOptions.colour == 0xFF5A5AFF)
    currentPlayerEntity.position = { x = 3200.75, z = 3201.875 }
    assert(anchor().x == 3200.75)
    assert(projectedPosition == currentPlayerEntity.position)
    for _ = 1, 75 do logicCallbacks.routefinder_ephemeral_player_message() end
    assert(failure.root.alpha == 1)
    logicCallbacks.routefinder_ephemeral_player_message()
    assert(failure.root.alpha < 1)
    for _ = 1, 24 do logicCallbacks.routefinder_ephemeral_player_message() end
    assert(failure.destroyed and view.playerMessage == nil)
    assert(logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(view:ShowDestinationReached())
    assert(tooltipOptions.text == "Destination reached")
    assert(tooltipOptions.colour == 0xFFE066FF)
    view:ClearPlayerMessage()
    currentPlayerEntity.isValid = false
    assert(not view:ShowFailure("No route"))
    currentPlayerEntity.isValid = true
end

local function testTeardownAndRebuild()
    view:SetTransportInstruction("Use portal")
    local instruction = tooltip
    view:SetPathCalculationActive(true)
    for _ = 1, 30 do view:AdvanceLogicTick() end
    local indicator = tooltip
    view:ShowFailure("Temporary")
    local message = tooltip
    view:SetMenuInspectionStatus("Inspection remains")
    local oldSettings = viewInstance
    view:MountSettings(nativeParent)
    assert(oldSettings.destroyed and not instruction.destroyed
        and not indicator.destroyed and not message.destroyed,
        "remounting native settings must not dismiss player-anchored route feedback")
    assert(view.menuInspectionText.content == "Inspection remains")
    buttons["Track flashing POIs"].callback()
    assert(poiTrackingStarts == 3, "the flashing-POI action must remain usable after settings remount")
    buttons["Find POI sprites"].callback()
    assert(poiSpriteQueries == 3, "the direct-query action must remain usable after settings remount")
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        local control = view.diagnosticFilterToggles[filter.key]
        assert(control == settingsCheckboxes[filter.key] and control.choice.selected == (index % 2 == 0),
            "remounting must restore each saved diagnostic filter")
    end
    assert(#settingsCombos == 14 and #settingsCollapses == 2)
    assert(view.passageEditors[1].slotSelects[2].selectedID == 8)
    assert(view.passageEditors[2].slotSelects[4].selectedID == 2)
    assert(view.passageEditors[1].colourSelect.selectedID == 4)
    local settings = viewInstance
    local tabs = view.tabs
    local sections = settingsCollapses
    buttons["Find POI definitions"].callback()
    assert(poiDefinitionQueries == 3, "the definition action must remain usable after settings remount")
    local beforeMeasurement = targetMeasurements
    buttons["Measure map targeting"].callback()
    assert(targetMeasurements == beforeMeasurement + 1, "target measurement must survive settings remount")
    view:Destroy()
    assert(instruction.destroyed and indicator.destroyed and message.destroyed)
    assert(logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(settings.destroyed and tabs.destroyed and sections[1].destroyed and sections[2].destroyed)
    assert(view.view == nil and view.settingsPanel == nil and view.tabs == nil)
    assert(view.menuInspectionText == nil, "teardown should discard the diagnostic status component")
    assert(view.diagnosticFilterToggles == nil, "teardown should discard retained diagnostic controls")
    assert(view.passageEditors == nil and view.equipmentToggles == nil,
        "teardown should discard the retained teleport controls")
    local later = RoutefinderUI.new({})
    later:SetMenuInspectionStatus("Capture armed before opening")
    later:MountSettings(nativeParent)
    assert(later.menuInspectionText.content == "Capture armed before opening")
    buttons["Track flashing POIs"].callback()
    buttons["Find POI sprites"].callback()
    assert(poiSpriteQueries == 3, "a UI without the optional query callback must not invoke a stale action")
    assert(poiTrackingStarts == 3, "a UI without the optional tracking callback must not invoke a stale action")
    buttons["Find POI definitions"].callback()
    assert(poiDefinitionQueries == 3, "a UI without the optional definition callback must not invoke a stale action")
    beforeMeasurement = targetMeasurements
    buttons["Measure map targeting"].callback()
    assert(targetMeasurements == beforeMeasurement, "missing measurement callbacks must not invoke a stale action")
    for _, filter in ipairs(WorldMapDiagnosticFilters) do
        assert(later.diagnosticFilterToggles[filter.key].choice.selected == filter.default,
            "UI without a diagnostic getter must use schema defaults")
    end
    later:Destroy()
end

testNativeSettings()
testSettings()
local firstSpecialised, specialisedFamilies = testItemSettingsControls()
testPassageSettings()
testPassageInteractions()
testCharacterLogout(firstSpecialised, specialisedFamilies)
testDiagnostics()
testTransportTooltip()
testTransportIcons()
testCalculationIndicator()
testPlayerMessages()
testTeardownAndRebuild()
print("ui settings tests passed")

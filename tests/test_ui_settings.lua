package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui_fixture").new()
local view = h.view
local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")

local function testNativeSettings()
    view:SetMenuInspectionStatus("Capture armed")
    view:MountSettings(h.nativeParent)
    local original = h.viewInstance
    assert(h.mountedParent == h.nativeParent)
    assert(h.viewOptions.categoryID == "auto" and h.viewOptions.scrollable == false)
    assert(original.width == h.nativeParent.width and original.height == h.nativeParent.height)
    assert(original.scrollY == 0 and not original.scrollbarVisible)
    assert(view.settings.tabs.owner == original and view.settings.tabs.options.height <= h.nativeParent.height)
    assert(view.settings.menuInspectionText.content == "Capture armed")
    view:MountSettings(h.nativeParent)
    assert(
        original.destroyed and original.tabs.destroyed and h.viewInstance ~= original,
        "a repeated ready event must rebuild all tab pages"
    )
    assert(view.settings.menuInspectionText.content == "Capture armed")
    view:AdvanceLogicTick()
    assert(h.viewInstance == view.settings.view, "unchanged panel dimensions should not trigger a remount")
    view.settings.tabs:SetActive(2, false)
    view.settings.items.passageEditors[2].section:Toggle()
    local beforeResize = h.viewInstance
    h.nativeParent.width, h.nativeParent.height = 300, 140
    view:AdvanceLogicTick()
    assert(beforeResize.destroyed and h.viewInstance ~= beforeResize)
    assert(h.viewInstance.width == 300 and h.viewInstance.height == 140)
    assert(view.settings.tabs.options.height <= 140 and view.settings.tabs:GetActiveIndex() == 2)
    assert(view.settings.items.passageEditors[2].section.expanded)
    local passagePage = view.settings.tabs:GetPage(2)
    assert(passagePage.scrollbarVisible, "expanded Passage controls must scroll inside their tab")
    passagePage:ScrollBy(passagePage.contentHeight)
    assert(passagePage.scrollY > 0 and h.viewInstance.scrollY == 0)
    view.settings.tabs:SetActive(4, false)
    local diagnosticsPage = view.settings.tabs:GetPage(4)
    local inspectButton = h.buttons["Inspect world map"]
    assert(diagnosticsPage.scrollbarVisible, "diagnostic filters must scroll inside their tab")
    assert(
        inspectButton.owner == diagnosticsPage
            and inspectButton.component.y + inspectButton.component.height <= diagnosticsPage.height,
        "inspection must be reachable at the top of a small settings panel"
    )
    local trackButton = h.buttons["Track flashing POIs"]
    assert(trackButton.owner == diagnosticsPage, "the flashing-POI control must share the scrolling tab")
    diagnosticsPage:ScrollBy(40)
    assert(
        view.settings.menuInspectionText.y >= diagnosticsPage.scrollY
            and view.settings.menuInspectionText.y + view.settings.menuInspectionText.height
                <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "inspection status must remain reachable by scrolling"
    )
    local measureButton = h.buttons["Measure map targeting"]
    diagnosticsPage:ScrollBy(measureButton.component.y - diagnosticsPage.scrollY)
    assert(
        measureButton.owner == diagnosticsPage
            and measureButton.component.y >= diagnosticsPage.scrollY
            and measureButton.component.y + measureButton.component.height
                <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "target measurement must be reachable inside the scrolling diagnostics tab"
    )
    measureButton.callback()
    assert(h.targetMeasurements > 0, "target measurement must arm from its visible settings action")
    local findButton = h.buttons["Find POI sprites"]
    diagnosticsPage:ScrollBy(findButton.component.y - diagnosticsPage.scrollY)
    assert(
        findButton.owner == diagnosticsPage
            and findButton.component.y >= diagnosticsPage.scrollY
            and findButton.component.y + findButton.component.height
                <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "direct sprite query must remain reachable by scrolling a small settings panel"
    )
    findButton.callback()
    assert(h.poiSpriteQueries == 1, "the scrolled direct-query control must be actionable")
    local definitionsButton = h.buttons["Find POI definitions"]
    diagnosticsPage:ScrollBy(definitionsButton.component.y - diagnosticsPage.scrollY)
    assert(
        definitionsButton.owner == diagnosticsPage
            and definitionsButton.component.y >= diagnosticsPage.scrollY
            and definitionsButton.component.y + definitionsButton.component.height
                <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "the immediate definition query must remain reachable by scrolling a small settings panel"
    )
    definitionsButton.callback()
    assert(h.poiDefinitionQueries == 1, "the scrolled definition-query control must be actionable")
    diagnosticsPage:ScrollBy(trackButton.component.y - diagnosticsPage.scrollY)
    assert(
        trackButton.component.y >= diagnosticsPage.scrollY
            and trackButton.component.y + trackButton.component.height
                <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "the flashing-POI control must remain reachable by scrolling a small settings panel"
    )
    assert(diagnosticsPage.visible, "small-panel diagnostics must be selectable")
    trackButton.callback()
    assert(h.poiTrackingStarts == 1, "the scrolled flashing-POI control must be actionable")
    diagnosticsPage:ScrollBy(diagnosticsPage.contentHeight)
    local lastFilter = view.settings.diagnosticFilterToggles[WorldMapDiagnosticFilters[#WorldMapDiagnosticFilters].key]
    assert(
        lastFilter.y >= diagnosticsPage.scrollY
            and lastFilter.y + lastFilter.height <= diagnosticsPage.scrollY + diagnosticsPage.height,
        "the final diagnostic filter must remain reachable by scrolling"
    )
    assert(h.viewInstance.scrollY == 0, "diagnostic scrolling must stay inside its tab")
    view.settings.tabs:SetActive(2, false)
    view:AdvanceLogicTick()
    assert(h.viewInstance.width == 300, "a settled panel must not remount again")
    h.nativeParent.visibleGlobal = false
    h.nativeParent.width = 0
    view:AdvanceLogicTick()
    assert(h.viewInstance.width == 300, "a hidden native panel must not collapse its content")
    h.nativeParent.visibleGlobal = true
    h.nativeParent.width, h.nativeParent.height = 520, 400
    view:AdvanceLogicTick()
    assert(h.viewInstance.width == 520 and h.viewInstance.height == 400)
    assert(view.settings.tabs.options.height <= 400 and view.settings.tabs:GetActiveIndex() == 2)
    assert(view.settings.items.passageEditors[2].section.expanded)
end

local function testSettings()
    local tabs = view.settings.tabs
    assert(#tabs.entries == 4)
    for index, label in ipairs({ "Teleports", "Passages", "Transports", "Diagnostics" }) do
        assert(tabs.entries[index].text == label)
        assert(h.settingsTitles[index].content == (index == 2 and "Passage of the Abyss" or label))
        assert(h.settingsTitles[index].owner == tabs:GetPage(index))
        assert(tabs:GetPage(index).scrollable)
    end
    for index = 1, 4 do
        tabs:SetActive(index, false)
        for pageIndex = 1, 4 do
            assert(tabs:GetPage(pageIndex).visible == (pageIndex == index))
        end
    end
    assert(view.settings.teleportDistanceSlider.owner == tabs:GetPage(1))
    assert(view.settings.menuInspectionText.owner == tabs:GetPage(4))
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
        local control = assert(h.settingsCheckboxes[value], "missing transport preference " .. value)
        local page = (
            value == "boats"
            or value == "charters"
            or value == "spirit_trees"
            or value == "fairy_rings"
            or value == "orthen_devices"
            or value == "magic_carpets"
        )
                and 3
            or 1
        assert(control.owner == tabs:GetPage(page), "transport toggle on wrong page: " .. value)
        assert(control.choice.selected == initial)
        assert(type(control.options.tooltip) == "string" and #control.options.tooltip > 0)
        control.options.onChange(nil, initial and {} or { value })
        assert(h.changedTransportSettings[value] == not initial, "toggle must update " .. value)
    end
    assert(h.sliderOptions.min == 0 and h.sliderOptions.max == 250)
    assert(h.sliderOptions.step == 10 and h.sliderOptions.value == 100)
    assert(view.settings.teleportDistanceText.content == "Minimum teleport distance: 100 tiles")
    h.sliderOptions.onChange(nil, 0)
    assert(h.selectedTeleportDistance == 0)
    assert(view.settings.teleportDistanceText.content == "Minimum teleport distance: none")
    h.sliderOptions.onChange(nil, 250)
    assert(h.selectedTeleportDistance == 250)
    assert(view.settings.teleportDistanceText.content == "Minimum teleport distance: 250 tiles")
    assert(h.sliderOptions.tooltip == "Do not suggest teleports when the destination is within this many tiles.")
end
local function testDiagnostics()
    local diagnosticsPage = view.settings.tabs:GetPage(4)
    assert(h.buttons["Inspect world map"].owner == diagnosticsPage)
    assert(h.buttons["Find POI sprites"].owner == diagnosticsPage)
    assert(h.buttons["Find POI definitions"].owner == diagnosticsPage)
    local inspectButton = h.buttons["Inspect world map"].component
    local findButton = h.buttons["Find POI sprites"].component
    local definitionButton = h.buttons["Find POI definitions"].component
    local trackButton = h.buttons["Track flashing POIs"].component
    local lastFilter = view.settings.diagnosticFilterToggles[WorldMapDiagnosticFilters[#WorldMapDiagnosticFilters].key]
    assert(
        inspectButton.y < view.settings.menuInspectionText.y
            and view.settings.menuInspectionText.y < findButton.y
            and findButton.y < definitionButton.y
            and definitionButton.y < trackButton.y
            and trackButton.y < lastFilter.y,
        "snapshot status, sprite and definition queries, timed probe and filters must remain in scrollable flow"
    )
    assert(
        diagnosticsPage.scrollbarVisible and lastFilter.y >= diagnosticsPage.height,
        "small settings panels must scroll to the final diagnostic filter"
    )
    local help = {}
    for _, component in ipairs(h.settingsTexts) do
        if component.owner == diagnosticsPage and component.y > findButton.y and component.y < trackButton.y then
            help[#help + 1] = component.content:lower()
        end
    end
    local instructions = table.concat(help, " ")
    assert(
        instructions:find("ctrl+shift+f8", 1, true)
            and instructions:find("unchanged", 1, true)
            and instructions:find("pan", 1, true)
            and instructions:find("outside-map", 1, true),
        "direct-query help must explain repeatable matching and independent scopes"
    )
    diagnosticsPage:ScrollBy(lastFilter.y)
    assert(
        diagnosticsPage.scrollY > 0 and lastFilter.y + lastFilter.height > diagnosticsPage.scrollY,
        "the final filter must remain reachable by scrolling"
    )
    diagnosticsPage:ScrollBy(-diagnosticsPage.contentHeight)
    assert(
        diagnosticsPage.scrollY == 0 and findButton.y < diagnosticsPage.height,
        "the new action and inspection status must remain reachable near the top"
    )
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        local control = assert(view.settings.diagnosticFilterToggles[filter.key])
        assert(control == h.settingsCheckboxes[filter.key] and control.owner == diagnosticsPage)
        assert(control.choice.text == filter.label and control.choice.value == filter.key)
        assert(control.choice.tooltip == filter.tooltip and control.choice.selected == filter.default)
        control:SetSelected(filter.key, true, true)
        local change = h.changedDiagnosticFilters[#h.changedDiagnosticFilters]
        assert(
            change.key == filter.key and change.enabled == true and h.savedDiagnosticFilters[filter.key] == true,
            "enabling a category must save its own key and true"
        )
        control:SetSelected(filter.key, false, true)
        change = h.changedDiagnosticFilters[#h.changedDiagnosticFilters]
        assert(
            change.key == filter.key and change.enabled == false and h.savedDiagnosticFilters[filter.key] == false,
            "disabling a category must save its own key and false"
        )
        if index % 2 == 0 then control:SetSelected(filter.key, true, true) end
    end
    h.buttons["Inspect world map"].callback()
    assert(h.inspections == 1, "the inspector button should arm a capture")
    h.buttons["Find POI sprites"].callback()
    assert(h.poiSpriteQueries == 2, "the direct-query button must arm its own diagnostic session")
    h.buttons["Find POI definitions"].callback()
    assert(h.poiDefinitionQueries == 2, "the definition button must query immediately, not arm a key session")
    h.buttons["Track flashing POIs"].callback()
    assert(h.poiTrackingStarts == 2, "the flashing-POI button should start its own diagnostic session")
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        assert(
            h.savedDiagnosticFilters[filter.key] == (index % 2 == 0),
            "rearming an inspection must not reset diagnostic filters"
        )
    end
    view:SetMenuInspectionStatus("Right-click a map tile")
    assert(view.settings.menuInspectionText.content == "Right-click a map tile")
end

testNativeSettings()
testSettings()
testDiagnostics()
print("ui settings tests passed")

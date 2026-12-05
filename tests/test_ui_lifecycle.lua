package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui_fixture").new()
local view = h.view
local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")

local function testTeardownAndRebuild()
    view:SetTransportInstruction("Use portal")
    local instruction = h.tooltip
    view:SetPathCalculationActive(true)
    for _ = 1, 30 do
        view:AdvanceLogicTick()
    end
    local indicator = h.tooltip
    view:ShowFailure("Temporary")
    local message = h.tooltip
    view:SetMenuInspectionStatus("Inspection remains")
    local oldSettings = h.viewInstance
    view:MountSettings(h.nativeParent)
    assert(
        oldSettings.destroyed and not instruction.destroyed and not indicator.destroyed and not message.destroyed,
        "remounting native settings must not dismiss player-anchored route feedback"
    )
    assert(view.settings.menuInspectionText.content == "Inspection remains")
    h.buttons["Track flashing POIs"].callback()
    assert(h.poiTrackingStarts == 3, "the flashing-POI action must remain usable after settings remount")
    h.buttons["Find POI sprites"].callback()
    assert(h.poiSpriteQueries == 3, "the direct-query action must remain usable after settings remount")
    for index, filter in ipairs(WorldMapDiagnosticFilters) do
        local control = view.settings.diagnosticFilterToggles[filter.key]
        assert(
            control == h.settingsCheckboxes[filter.key] and control.choice.selected == (index % 2 == 0),
            "remounting must restore each saved diagnostic filter"
        )
    end
    assert(#h.settingsCombos == 14 and #h.settingsCollapses == 2)
    assert(view.settings.items.passageEditors[1].slotSelects[2].selectedID == 8)
    assert(view.settings.items.passageEditors[2].slotSelects[4].selectedID == 2)
    assert(view.settings.items.passageEditors[1].colourSelect.selectedID == 4)
    local settings = h.viewInstance
    local tabs = view.settings.tabs
    local sections = h.settingsCollapses
    h.buttons["Find POI definitions"].callback()
    assert(h.poiDefinitionQueries == 3, "the definition action must remain usable after settings remount")
    local beforeMeasurement = h.targetMeasurements
    h.buttons["Measure map targeting"].callback()
    assert(h.targetMeasurements == beforeMeasurement + 1, "target measurement must survive settings remount")
    view:Destroy()
    assert(instruction.destroyed and indicator.destroyed and message.destroyed)
    assert(h.logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(settings.destroyed and tabs.destroyed and sections[1].destroyed and sections[2].destroyed)
    assert(view.settings.view == nil and view.settings.settingsPanel == nil and view.settings.tabs == nil)
    assert(view.settings.menuInspectionText == nil, "teardown should discard the diagnostic status component")
    assert(view.settings.diagnosticFilterToggles == nil, "teardown should discard retained diagnostic controls")
    assert(
        view.settings.items.passageEditors == nil and view.settings.items.equipmentToggles == nil,
        "teardown should discard the retained teleport controls"
    )
    local later = h.RoutefinderUI.new({})
    later:SetMenuInspectionStatus("Capture armed before opening")
    later:MountSettings(h.nativeParent)
    assert(later.settings.menuInspectionText.content == "Capture armed before opening")
    h.buttons["Track flashing POIs"].callback()
    h.buttons["Find POI sprites"].callback()
    assert(h.poiSpriteQueries == 3, "a UI without the optional query callback must not invoke a stale action")
    assert(h.poiTrackingStarts == 3, "a UI without the optional tracking callback must not invoke a stale action")
    h.buttons["Find POI definitions"].callback()
    assert(h.poiDefinitionQueries == 3, "a UI without the optional definition callback must not invoke a stale action")
    beforeMeasurement = h.targetMeasurements
    h.buttons["Measure map targeting"].callback()
    assert(h.targetMeasurements == beforeMeasurement, "missing measurement callbacks must not invoke a stale action")
    for _, filter in ipairs(WorldMapDiagnosticFilters) do
        assert(
            later.settings.diagnosticFilterToggles[filter.key].choice.selected == filter.default,
            "UI without a diagnostic getter must use schema defaults"
        )
    end
    later:Destroy()
end

h.nativeParent.width, h.nativeParent.height = 520, 400
view:MountSettings(h.nativeParent)
for index, filter in ipairs(WorldMapDiagnosticFilters) do
    view.settings.diagnosticFilterToggles[filter.key]:SetSelected(filter.key, index % 2 == 0, true)
end
view.settings.items.passageEditors[1].slotSelects[2]:Select(8, true)
view.settings.items.passageEditors[2].slotSelects[4]:Select(2, true)
view.settings.items.passageEditors[1].colourSelect:Select(4, true)
for _ = 1, 2 do
    h.buttons["Track flashing POIs"].callback()
    h.buttons["Find POI sprites"].callback()
    h.buttons["Find POI definitions"].callback()
end
testTeardownAndRebuild()
print("ui lifecycle tests passed")

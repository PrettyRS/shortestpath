package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui/ui_fixture").new()
local view = h.view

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
    local oldSettings = h.viewInstance
    view:MountSettings(h.nativeParent)
    assert(
        oldSettings.destroyed and not instruction.destroyed and not indicator.destroyed and not message.destroyed,
        "remounting native settings must not dismiss player-anchored route feedback"
    )
    assert(#h.settingsCombos == 14 and #h.settingsCollapses == 2)
    assert(view.settings.items.passageEditors[1].slotSelects[2].selectedID == 8)
    assert(view.settings.items.passageEditors[2].slotSelects[4].selectedID == 2)
    assert(view.settings.items.passageEditors[1].colourSelect.selectedID == 4)
    local settings = h.viewInstance
    local tabs = view.settings.tabs
    local sections = h.settingsCollapses
    view:Destroy()
    assert(instruction.destroyed and indicator.destroyed and message.destroyed)
    assert(h.logicCallbacks.routefinder_ephemeral_player_message == nil)
    assert(settings.destroyed and tabs.destroyed and sections[1].destroyed and sections[2].destroyed)
    assert(view.settings.view == nil and view.settings.settingsPanel == nil and view.settings.tabs == nil)
    assert(
        view.settings.items.passageEditors == nil and view.settings.items.equipmentToggles == nil,
        "teardown should discard the retained teleport controls"
    )
    local later = h.RoutefinderUI.new({})
    later:MountSettings(h.nativeParent)
    assert(#later.settings.tabs.entries == 3)
    later:Destroy()
end

h.nativeParent.width, h.nativeParent.height = 520, 400
view:MountSettings(h.nativeParent)
view.settings.items.passageEditors[1].slotSelects[2]:Select(8, true)
view.settings.items.passageEditors[2].slotSelects[4]:Select(2, true)
view.settings.items.passageEditors[1].colourSelect:Select(4, true)
testTeardownAndRebuild()
print("ui lifecycle tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui/ui_fixture").new()
local view = h.view

local function testNativeSettings()
    view:MountSettings(h.nativeParent)
    local original = h.viewInstance
    assert(h.mountedParent == h.nativeParent)
    assert(h.viewOptions.categoryID == "auto" and h.viewOptions.scrollable == false)
    assert(original.width == h.nativeParent.width and original.height == h.nativeParent.height)
    assert(original.scrollY == 0 and not original.scrollbarVisible)
    assert(view.settings.tabs.owner == original and view.settings.tabs.options.height <= h.nativeParent.height)
    view:MountSettings(h.nativeParent)
    assert(
        original.destroyed and original.tabs.destroyed and h.viewInstance ~= original,
        "a repeated ready event must rebuild all tab pages"
    )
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
    assert(#tabs.entries == 3)
    for index, label in ipairs({ "Teleports", "Passages", "Transports" }) do
        assert(tabs.entries[index].text == label)
        assert(h.settingsTitles[index].content == (index == 2 and "Passage of the Abyss" or label))
        assert(h.settingsTitles[index].owner == tabs:GetPage(index))
        assert(tabs:GetPage(index).scrollable)
    end
    for index = 1, 3 do
        tabs:SetActive(index, false)
        for pageIndex = 1, 3 do
            assert(tabs:GetPage(pageIndex).visible == (pageIndex == index))
        end
    end
    assert(view.settings.teleportDistanceSlider.owner == tabs:GetPage(1))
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

testNativeSettings()
testSettings()
print("ui settings tests passed")

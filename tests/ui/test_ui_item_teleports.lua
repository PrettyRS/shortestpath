package.path = "./?.lua;./?/init.lua;" .. package.path

local h = require("tests/ui/ui_fixture").new()
local view = h.view
local ItemTeleportCatalogue = require("data/curated/item_teleports")
local ItemTeleportSettings = require("src/settings/item_teleports")

view:MountSettings(h.nativeParent)

local function testItemSettingsControls()
    local specialised = {}
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        if family.specialised then
            specialised[#specialised + 1] = family
            local toggle = assert(h.settingsCheckboxes[family.id])
            assert(toggle.owner == view.settings.tabs:GetPage(1))
            assert(toggle.choice.text == "Use " .. family.label)
            assert(toggle.choice.selected and not toggle.disabled)
        end
    end
    assert(#specialised > 1, "catalogue should offer independent specialised equipment choices")
    assert(h.settingsCheckboxes.items.choice.text == "Use teleport items")
    assert(h.settingsCheckboxes.items.options.tooltip == "Uses teleport items in your backpack or worn equipment.")
    assert(h.settingsCheckboxes.items.choice.selected)
    assert(#h.settingsTitles == 3, "settings have three tabbed sections")
    h.settingsCheckboxes.items.options.onChange(nil, {})
    assert(h.changedTransportSettings.items == false)
    local captions = {}
    for _, component in ipairs(h.settingsTexts) do
        captions[component.content] = component
        assert(not component.content:lower():find("ready"), "no charge confirmation control or wording")
    end
    assert(captions["Specialised equipment"].owner == view.settings.tabs:GetPage(1))
    assert(
        captions["Contents are configured manually; charges are assumed available."].owner
            == view.settings.tabs:GetPage(2)
    )
    assert(captions["Choose a different colour for each Passage of the Abyss."].owner == view.settings.tabs:GetPage(2))
    for value, control in pairs(h.settingsCheckboxes) do
        assert(not value:find("ready") and control.owner ~= view.settings.tabs:GetPage(2))
    end

    local first = specialised[1].id
    local second = specialised[2].id
    h.settingsCheckboxes[first].options.onChange(nil, {})
    assert(h.characterSettings.A.equipment[first] == false)
    assert(h.settingsCheckboxes[first].choice.selected == false)
    assert(h.settingsCheckboxes[second].choice.selected == true)
    h.settingsCheckboxes[first].options.onChange(nil, { first })
    assert(h.settingsCheckboxes[first].choice.selected)
    assert(h.changedItemSettings[#h.changedItemSettings][1] == "equipment")
    return first, specialised
end

local function testPassageSettings()
    local editors = assert(view.settings.items.passageEditors)
    local page = view.settings.tabs:GetPage(2)
    assert(#h.settingsCollapses == 2 and #editors == 2)
    assert(#h.settingsCombos == 14, "two six-slot editors and two colour selectors")
    local labels = {}
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        labels[family.id] = family.label
    end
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
            assert(h.settingsCombos[(passageIndex - 1) * 7 + slotIndex + 1] == combo)
        end
        section:Toggle()
        assert(section.expanded and editor.expanded and page.scrollbarVisible)
        section:Toggle()
        assert(not section.expanded and not editor.expanded)
    end
    assert(editors[1].section ~= editors[2].section)
    assert(not h.settingsCheckboxes.ready and not h.settingsCheckboxes["Ready to use"])
end

local function testPassageInteractions()
    local first, second = view.settings.items.passageEditors[1], view.settings.items.passageEditors[2]
    local red, purple = h.characterSettings.A.passages[1], h.characterSettings.A.passages[2]
    assert(red.colour == "red" and purple.colour == "purple")
    local ringID = ItemTeleportSettings.jewellery[8]
    first.slotSelects[2]:Select(8, true)
    assert(red.slots[2] == ringID and red.slots[1] == "" and purple.slots[2] == "")
    assert(h.changedItemSettings[#h.changedItemSettings][4] == ringID)
    local before = #h.changedItemSettings
    first.slotSelects[3]:Select(8, true)
    assert(#h.changedItemSettings == before and first.slotSelects[3].selectedID == 0)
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

    before = #h.changedItemSettings
    second.colourSelect:Select(1, true)
    assert(#h.changedItemSettings == before and purple.colour == "purple")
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
    local editors = view.settings.items.passageEditors
    h.activeCharacter = "B"
    view:RefreshItemTeleportSettings()
    assert(editors[1].colourSelect.selectedID == 1 and editors[2].colourSelect.selectedID == 2)
    assert(editors[1].slotSelects[2].selectedID == 0 and editors[2].slotSelects[4].selectedID == 0)
    assert(h.settingsCheckboxes[first].choice.selected)
    editors[1].slotSelects[4]:Select(2, true)
    assert(h.characterSettings.B.passages[1].slots[4] == "combat_bracelet")
    assert(h.characterSettings.A.passages[1].slots[4] == "")
    h.activeCharacter = nil
    view:RefreshItemTeleportSettings()
    for _, editor in ipairs(editors) do
        assert(editor.section.disabled and editor.colourSelect.disabled)
        local expanded = editor.section.expanded
        editor.section:Toggle()
        assert(editor.section.expanded == expanded, "disabled sections cannot expand")
        assert(editor.statusText.content == "Log in to configure teleport items.")
        for _, combo in ipairs(editor.slotSelects) do
            assert(combo.disabled and combo.selectedID == 0)
        end
    end
    for _, family in ipairs(specialised) do
        assert(h.settingsCheckboxes[family.id].disabled and not h.settingsCheckboxes[family.id].choice.selected)
    end
    assert(not h.settingsCheckboxes.items.disabled, "global master switch stays usable")
    local before = #h.changedItemSettings
    editors[1].slotSelects[2]:Select(8, true)
    h.settingsCheckboxes[first].options.onChange(nil, {})
    editors[2].colourSelect:Select(4, true)
    assert(#h.changedItemSettings == before, "callbacks must not save without a character")
    assert(h.characterSettings.B.passages[1].slots[2] == "")
    h.activeCharacter = "A"
    view:RefreshItemTeleportSettings()
    assert(not editors[1].colourSelect.disabled and editors[1].colourSelect.selectedID == 4)
    assert(editors[1].slotSelects[2].selectedID == 8)
    assert(editors[2].colourSelect.selectedID == 3 and editors[2].slotSelects[4].selectedID == 2)
end

local firstSpecialised, specialisedFamilies = testItemSettingsControls()
testPassageSettings()
testPassageInteractions()
testCharacterLogout(firstSpecialised, specialisedFamilies)
print("ui item teleport tests passed")

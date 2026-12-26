local ItemTeleportCatalogue = require("data/curated/item_teleports")
local ItemTeleportSettings = require("src/settings/item_teleports")

local ItemTeleports = {}
ItemTeleports.__index = ItemTeleports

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

function ItemTeleports.new(callbacks)
    return setmetatable({ callbacks = callbacks }, ItemTeleports)
end

function ItemTeleports:AddEquipment(page)
    page:AddText("Specialised equipment")
    self.equipmentToggles = {}
    local itemSettings = characterItemSettings(self)
    for _, family in ipairs(ItemTeleportCatalogue.families) do
        if family.specialised then
            self.equipmentToggles[family.id] = page:AddCheckboxButton({
                {
                    text = "Use " .. family.label,
                    value = family.id,
                    selected = itemSettings and itemSettings.equipment[family.id] == true or false,
                },
            }, {
                disabled = itemSettings == nil,
                onChange = function(_, values)
                    if not characterItemSettings(self) then
                        self:Refresh()
                        return
                    end
                    local callback = self.callbacks.onSpecialisedEquipmentChanged
                    if callback then callback(family.id, #values > 0) end
                    self:Refresh()
                end,
            })
        end
    end
end

function ItemTeleports:AddPassages(page)
    page:AddTitle("Passage of the Abyss")
    page:AddText("Contents are configured manually; charges are assumed available.")
    page:AddText("Choose a different colour for each Passage of the Abyss.")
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
        editor.section = page:AddCollapseButton("Passage of the Abyss " .. passageIndex, {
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
    self:Refresh()
end

function ItemTeleports:Refresh()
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

function ItemTeleports:_SelectPassageColour(editor, combo, selectedID)
    local settings = characterItemSettings(self)
    local profile = passageProfile(settings, editor.index)
    if not profile then
        self:Refresh()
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
    self:Refresh()
end

function ItemTeleports:_SelectPassageSlot(editor, combo, slotIndex, selectedID)
    local settings = characterItemSettings(self)
    local profile = passageProfile(settings, editor.index)
    if not profile then
        self:Refresh()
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
    self:Refresh()
end

return ItemTeleports

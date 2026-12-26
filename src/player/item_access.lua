local ItemTeleports = require("src/transports/item_teleports")
local ItemTeleportSettings = require("src/settings/item_teleports")
local ItemAccess = {}
ItemAccess.__index = ItemAccess

function ItemAccess.new()
    return setmetatable({
        characterName = nil,
        settings = ItemTeleportSettings.Normalize(nil),
        available = {},
        applied = {},
        dirty = true,
    }, ItemAccess)
end

function ItemAccess:SetCharacter(name)
    if name == self.characterName then return false end
    self.characterName = name
    self.settings =
        ItemTeleportSettings.Normalize(name and PersistentDB:GetStructuredData("itemTeleportSettings:" .. name) or nil)
    self.available = {}
    self.dirty = true
    return true
end

function ItemAccess:Refresh(force, enabled)
    if not force and not self.dirty then return end
    self.dirty = false
    self.available = self.characterName and enabled and ItemTeleports.ReadAvailable(nil, nil, nil, nil, self.settings)
        or {}
end

function ItemAccess:Save()
    if not self.characterName then return end
    self.settings = ItemTeleportSettings.Normalize(self.settings)
    PersistentDB:SetStructuredData("itemTeleportSettings:" .. self.characterName, self.settings)
    self.dirty = true
end

function ItemAccess:SetEquipment(familyID, enabled)
    if not self.characterName then return end
    self.settings.equipment[familyID] = enabled
    self:Save()
end

function ItemAccess:SetPassageColour(index, colour)
    local profile = self.characterName and self.settings.passages[index]
    if not profile then return false end
    local validColour = false
    for _, candidate in ipairs(ItemTeleportSettings.colours) do
        if candidate == colour then validColour = true end
    end
    if not validColour then return false end
    for otherIndex, other in ipairs(self.settings.passages) do
        if otherIndex ~= index and other.colour == colour then return false end
    end
    profile.colour = colour
    self:Save()
    return true
end

function ItemAccess:SetPassageSlot(index, slot, familyID)
    local profile = self.characterName and self.settings.passages[index]
    if not profile or slot < 1 or slot > 6 then return end
    for otherIndex, value in ipairs(profile.slots) do
        if familyID ~= "" and value == familyID and otherIndex ~= slot then return false end
    end
    profile.slots[slot] = familyID
    self:Save()
    return true
end

function ItemAccess:MarkDirty() self.dirty = true end
function ItemAccess:MarkApplied() self.applied = self.available end

function ItemAccess:OnInventoryEvent(event)
    local backpack, worn = ItemTeleports.ContainerIDs()
    local containerID = event and event.inv and event.inv.id
    if containerID and (containerID == backpack or containerID == worn) then self.dirty = true end
end

function ItemAccess:Shutdown()
    self.characterName = nil
    self.settings = {}
    self.available = {}
    self.applied = {}
    self.dirty = true
end

return ItemAccess

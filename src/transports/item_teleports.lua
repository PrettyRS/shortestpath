local catalogue = require("data/curated/item_teleports")
local Settings = require("src/settings/item_teleports")
local Requirements = require("src/transports/requirements")

local ItemTeleports = {
    id = "item_teleports",
    defaultTravelTime = 1,
    families = catalogue.families,
    destinations = {},
}

local byItemID, byFamilyID = {}, {}
for _, family in ipairs(ItemTeleports.families) do
    local destinations = {}
    byFamilyID[family.id] = { family = family, destinations = destinations }
    for _, itemID in ipairs(family.itemIDs) do
        local matches = byItemID[itemID]
        if not matches then
            matches = {}
            byItemID[itemID] = matches
        end
        matches[#matches + 1] = family
    end
    for _, destination in ipairs(family.destinations) do
        destinations[destination.id] = destination
        ItemTeleports.destinations[#ItemTeleports.destinations + 1] = destination
    end
end

local passageIDs = { red = 44542, purple = 44543, green = 44544, yellow = 44545 }
local passageByID = {}
for colour, itemID in pairs(passageIDs) do
    passageByID[itemID] = colour
end

local wornConfigID

function ItemTeleports.ContainerIDs(configNamespaces)
    configNamespaces = configNamespaces or config
    local inventoryConfigs = configNamespaces and configNamespaces.Inv
    if not inventoryConfigs then return nil, nil end
    local backpack = inventoryConfigs.INV
    local backpackID = backpack and backpack.id
    if configNamespaces == config and wornConfigID then
        return backpackID, wornConfigID
    end
    local wornID
    for _, inventoryConfig in pairs(inventoryConfigs) do
        if type(inventoryConfig.configName) == "string" and inventoryConfig.configName:upper() == "WORN" then
            wornID = inventoryConfig.id
            break
        end
    end
    if configNamespaces == config then wornConfigID = wornID end
    return backpackID, wornID
end

function ItemTeleports.ClearCachedContainerIDs()
    wornConfigID = nil
end

local function scanContainer(inventoryAPI, containerID, worn, present, passages, backpackIDs)
    if not containerID or not inventoryAPI or not inventoryAPI.Find then return end
    local inventory = inventoryAPI.Find(containerID)
    if not inventory or not inventory.isValid then return end
    for index = 1, inventory.slotCount do
        local slot = inventory:GetSlot(index)
        if slot and slot.obj and type(slot.count) == "number" and slot.count > 0 then
            local itemID = slot.obj.id
            if not worn then backpackIDs[itemID] = true end
            local colour = passageByID[itemID]
            if colour then passages[colour] = true end
            local matches = byItemID[itemID]
            if matches then
                for _, family in ipairs(matches) do
                    if worn or not family.equippedOnly then present[family.id] = true end
                end
            end
        end
    end
    return true
end

local function questOptionsFor(configNamespaces, options)
    if not configNamespaces or configNamespaces == config then return options or {} end
    options = options or {}
    local completed, started, achievements = {}, {}, {}
    if configNamespaces.Quest then
        for _, quest in pairs(configNamespaces.Quest) do
            local ok, name, hasStarted, hasFinished = pcall(
                function()
                    return quest.name, quest.hasStartedQuest, quest.hasFinishedQuest
                end
            )
            if ok and type(name) == "string" then
                completed[name] = hasFinished == true
                started[name] = hasStarted == true or hasFinished == true
            end
        end
    end
    if configNamespaces.Achievement then
        for _, achievement in pairs(configNamespaces.Achievement) do
            local ok, name, progress = pcall(
                function()
                    return achievement.name, achievement.progress
                end
            )
            if ok and type(name) == "string" then
                achievements[name] = progress == -2
            end
        end
    end
    return {
        completedQuests = options.completedQuests or completed,
        startedQuests = options.startedQuests or started,
        completedAchievements = options.completedAchievements or achievements,
    }
end

function ItemTeleports.ReadAvailable(inventoryAPI, configNamespaces, worldAPI, playerAPI, settings, options)
    inventoryAPI = inventoryAPI or Inventory
    configNamespaces = configNamespaces or config
    worldAPI = worldAPI or World
    playerAPI = playerAPI or Player
    local backpackID, wornID = ItemTeleports.ContainerIDs(configNamespaces)
    local present, passages, backpackIDs = {}, {}, {}
    local backpackValid = scanContainer(inventoryAPI, backpackID, false, present, passages, backpackIDs)
    if wornID ~= backpackID then
        scanContainer(inventoryAPI, wornID, true, present, passages, backpackIDs)
    end
    local profiles = Settings.Normalize(settings)
    local relevant, activePassages = {}, {}
    for _, family in ipairs(ItemTeleports.families) do
        if present[family.id] and (not family.specialised or profiles.equipment[family.id]) then
            relevant[family.id] = true
        end
    end
    for _, profile in ipairs(profiles.passages) do
        if passages[profile.colour] then
            activePassages[#activePassages + 1] = profile
            for _, familyID in ipairs(profile.slots) do
                if familyID ~= "" then relevant[familyID] = true end
            end
        end
    end
    if not next(relevant) then return {} end

    local members, completed, started, achievements, combatLevel
    local skillLevels = {}
    local requirementsOptions
    local useDirectConfigLookup = not configNamespaces or configNamespaces == config
    local function meets(record)
        if record.members then
            if members == nil then
                local ok, value = pcall(worldAPI.IsMembers)
                members = ok and value == true
            end
            if not members then return false end
        end
        if record.requiredQuests or record.requiredStartedQuests or record.requiredAchievements then
            requirementsOptions = requirementsOptions or questOptionsFor(configNamespaces, options)
        end
        if record.requiredQuests then
            if useDirectConfigLookup and type(requirementsOptions.completedQuests) ~= "table" then
                for _, quest in ipairs(record.requiredQuests) do
                    local _, isCompleted = Requirements.QuestStatus(quest, requirementsOptions)
                    if not isCompleted then return false end
                end
            else
                completed = completed or Requirements.CompletedQuests(requirementsOptions)
                for _, quest in ipairs(record.requiredQuests) do
                    if not Requirements.Has(completed, quest) then return false end
                end
            end
        end
        if record.requiredStartedQuests then
            if
                useDirectConfigLookup
                and type(requirementsOptions.completedQuests) ~= "table"
                and type(requirementsOptions.startedQuests) ~= "table"
            then
                for _, quest in ipairs(record.requiredStartedQuests) do
                    local isStarted = Requirements.QuestStatus(quest, requirementsOptions)
                    if not isStarted then return false end
                end
            else
                completed = completed or Requirements.CompletedQuests(requirementsOptions)
                started = started or Requirements.StartedQuests(requirementsOptions, completed)
                for _, quest in ipairs(record.requiredStartedQuests) do
                    if not Requirements.Has(started, quest) then return false end
                end
            end
        end
        if record.requiredAchievements then
            if useDirectConfigLookup and type(requirementsOptions.completedAchievements) ~= "table" then
                for _, achievement in ipairs(record.requiredAchievements) do
                    if not Requirements.AchievementCompleted(achievement, requirementsOptions) then return false end
                end
            else
                achievements = achievements or Requirements.CompletedAchievements(requirementsOptions)
                for _, achievement in ipairs(record.requiredAchievements) do
                    if not Requirements.Has(achievements, achievement) then return false end
                end
            end
        end
        if record.requiredSkills then
            local skillTypes = options and options.skillTypes or SkillType
            for skill, minimum in pairs(record.requiredSkills) do
                local level = skillLevels[skill]
                if level == nil then
                    local skillType = skillTypes and skillTypes[skill]
                    local ok, value = false, nil
                    if skillType ~= nil and playerAPI and playerAPI.GetLevelUncapped then
                        ok, value = pcall(playerAPI.GetLevelUncapped, skillType)
                    end
                    level = ok and type(value) == "number" and value or false
                    skillLevels[skill] = level
                end
                if not level or level < minimum then return false end
            end
        end
        if record.requiredCombatLevel then
            if combatLevel == nil then
                local ok, value = false, nil
                if playerAPI and playerAPI.GetCombatLevel then
                    ok, value = pcall(playerAPI.GetCombatLevel)
                end
                combatLevel = ok and type(value) == "number" and value or false
            end
            if not combatLevel or combatLevel < record.requiredCombatLevel then
                return false
            end
        end
        if record.forbiddenInventoryIDs then
            if not backpackValid then return false end
            for _, itemID in ipairs(record.forbiddenInventoryIDs) do
                if backpackIDs[itemID] then return false end
            end
        end
        return true
    end

    local available = {}
    for _, family in ipairs(ItemTeleports.families) do
        if relevant[family.id] and meets(family) then
            local loose = present[family.id] and (not family.specialised or profiles.equipment[family.id])
            for _, destination in ipairs(family.destinations) do
                if meets(destination) then
                    if loose then
                        available["item:" .. family.id .. ":" .. destination.id] = true
                    end
                    for _, profile in ipairs(activePassages) do
                        for slotIndex, familyID in ipairs(profile.slots) do
                            if familyID == family.id then
                                local key = table.concat(
                                    { "passage", profile.colour, slotIndex, family.id, destination.id },
                                    ":"
                                )
                                available[key] = true
                            end
                        end
                    end
                end
            end
        end
    end
    return available
end

function ItemTeleports.IsEnabled(context)
    local options = context.options or {}
    return options.useItemTeleports == true
        and type(options.availableItemTeleports) == "table"
        and context.directDistance > context.minimumTransportDistance
end

function ItemTeleports.GetSources(context)
    local options = context.options or {}
    local available = options.availableItemTeleports
    if options.useItemTeleports ~= true or type(available) ~= "table" then
        return {}
    end
    local keys = {}
    for key, enabled in pairs(available) do
        if enabled == true and type(key) == "string" then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    local travelTime = (options.transportTimes or {})[ItemTeleports.id] or ItemTeleports.defaultTravelTime
    local sources = {}
    for _, key in ipairs(keys) do
        local familyID, destinationID = key:match("^item:([^:]+):([^:]+)$")
        local colour, slot
        if not familyID then
            colour, slot, familyID, destinationID = key:match("^passage:([^:]+):([1-6]):([^:]+):([^:]+)$")
        end
        local entry = byFamilyID[familyID]
        local destination = entry and entry.destinations[destinationID]
        if destination and (not colour or passageIDs[colour]) then
            local family = entry.family
            local instruction
            if colour then
                instruction = "Use Passage of the Abyss\n\nSlot "
                    .. slot
                    .. ": "
                    .. family.label
                    .. " to "
                    .. destination.name
            else
                instruction = destination.action .. " " .. family.label .. " to " .. destination.name
            end
            sources[#sources + 1] = {
                x = destination.x,
                z = destination.z,
                level = destination.level,
                cost = travelTime,
                transport = {
                    id = ItemTeleports.id,
                    kind = "Item teleport",
                    name = destination.name,
                    instruction = instruction,
                    iconObjectID = colour and passageIDs[colour] or family.itemIDs[1],
                    itemTeleportKey = key,
                },
            }
        end
    end
    return sources
end

return ItemTeleports

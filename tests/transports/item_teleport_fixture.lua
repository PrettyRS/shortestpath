local Fixture = {}

function Fixture.new(state)
    local catalogueName = "data/curated/item_teleports"
    local settingsName = "src/settings/item_teleports"
    local providerName = "src/transports/item_teleports"
    local originalCatalogue = package.loaded[catalogueName]
    local originalSettings = package.loaded[settingsName]
    local originalProvider = package.loaded[providerName]

    local fixture = {
        families = {
            {
                id = "lumbridge_teleport",
                label = "Lumbridge teleport",
                itemIDs = { 8008 },
                members = false,
                specialised = false,
                equippedOnly = false,
                destinations = {
                    {
                        id = "lumbridge",
                        name = "Lumbridge",
                        x = 3219,
                        z = 3248,
                        level = 0,
                        action = "Break",
                    },
                },
            },
            {
                id = "amulet_of_glory",
                label = "Amulet of glory",
                itemIDs = { 1712, 1706 },
                members = true,
                specialised = false,
                equippedOnly = false,
                destinations = {
                    { id = "edgeville", name = "Edgeville", x = 3087, z = 3496, level = 0, action = "Use" },
                },
            },
            {
                id = "ring_of_duelling",
                label = "Ring of duelling",
                itemIDs = { 2552 },
                members = true,
                specialised = false,
                equippedOnly = false,
                destinations = {
                    {
                        id = "castle_wars",
                        name = "Castle Wars",
                        x = 2442,
                        z = 3089,
                        level = 0,
                        action = "Use",
                    },
                },
            },
            {
                id = "ring_of_kinship",
                label = "Ring of kinship",
                itemIDs = { 15707 },
                members = false,
                specialised = true,
                equippedOnly = false,
                destinations = {
                    {
                        id = "daemonheim",
                        name = "Daemonheim",
                        x = 3442,
                        z = 3694,
                        level = 0,
                        action = "Use",
                    },
                },
            },
            {
                id = "worn_only",
                label = "Worn only",
                itemIDs = { 9000 },
                members = false,
                specialised = true,
                equippedOnly = true,
                destinations = {
                    { id = "worn", name = "Worn landing", x = 3000, z = 3000, level = 0, action = "Use" },
                },
            },
            {
                id = "gated",
                label = "Gated",
                itemIDs = { 9999 },
                members = true,
                specialised = true,
                equippedOnly = false,
                requiredQuests = { "Completed quest" },
                requiredStartedQuests = { "Started quest" },
                requiredAchievements = { "Completed achievement" },
                requiredSkills = { MAGIC = 50 },
                requiredCombatLevel = 70,
                destinations = {
                    {
                        id = "accessible",
                        name = "Accessible",
                        x = 3010,
                        z = 3010,
                        level = 0,
                        action = "Use",
                    },
                    {
                        id = "blocked",
                        name = "Blocked",
                        x = 3011,
                        z = 3011,
                        level = 0,
                        action = "Use",
                        forbiddenInventoryIDs = { 42 },
                    },
                    {
                        id = "advanced",
                        name = "Advanced",
                        x = 3012,
                        z = 3012,
                        level = 0,
                        action = "Use",
                        requiredSkills = { MAGIC = 70 },
                    },
                },
            },
        },
    }
    package.loaded[catalogueName] = fixture
    package.loaded[settingsName] = nil
    package.loaded[providerName] = nil
    local Settings = require(settingsName)
    local ItemTeleports = require(providerName)

    local inventoryConfig = { id = 10, configName = "INV" }
    local wornConfig = { id = 20, configName = "WoRn" }
    local bankConfig = { id = 30, configName = "BANK" }
    local cfg = { Inv = { INV = inventoryConfig, [20] = wornConfig, BANK = bankConfig }, Quest = {}, Achievement = {} }

    local containers = {}
    local calls = {}
    local function container(slots, valid)
        return {
            isValid = valid ~= false,
            slotCount = #slots,
            GetSlot = function(_, index)
                assert(index >= 1 and index <= #slots and index == math.floor(index))
                return slots[index]
            end,
        }
    end
    local inventoryAPI = {
        Find = function(id)
            calls[#calls + 1] = id
            return containers[id]
        end,
    }
    local function replaceContainers()
        local backpack, worn, bank = state()
        containers[10] = container(backpack)
        containers[20] = container(worn)
        containers[30] = container(bank)
        calls = {}
    end
    local worldAPI = {
        IsMembers = function()
            local _, _, _, members = state()
            return members
        end,
    }
    local playerAPI = {
        GetLevelUncapped = function(skill)
            assert(skill == "magic")
            local _, _, _, _, magic = state()
            return magic
        end,
        GetCombatLevel = function()
            local _, _, _, _, _, combat = state()
            return combat
        end,
    }
    local function item(itemID, count)
        return { obj = { id = itemID }, count = count or 1 }
    end
    local function read(settings, options)
        replaceContainers()
        local available = ItemTeleports.ReadAvailable(
            inventoryAPI,
            cfg,
            worldAPI,
            playerAPI,
            settings,
            options or { skillTypes = { MAGIC = "magic" } }
        )
        for _, id in ipairs(calls) do
            assert(id ~= 30, "bank inventory must never be scanned")
        end
        return available
    end
    return {
        fixture = fixture,
        Settings = Settings,
        ItemTeleports = ItemTeleports,
        inventoryConfig = inventoryConfig,
        cfg = cfg,
        containers = containers,
        container = container,
        inventoryAPI = inventoryAPI,
        worldAPI = worldAPI,
        playerAPI = playerAPI,
        item = item,
        ReplaceContainers = replaceContainers,
        Read = function(_, settings, options) return read(settings, options) end,
        Restore = function()
            package.loaded[providerName] = originalProvider
            package.loaded[settingsName] = originalSettings
            package.loaded[catalogueName] = originalCatalogue
        end,
        catalogueName = catalogueName,
        settingsName = settingsName,
        providerName = providerName,
        originalCatalogue = originalCatalogue,
    }
end

return Fixture

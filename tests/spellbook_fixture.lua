package.path = "./?.lua;./?/init.lua;" .. package.path

local Fixture = {}

function Fixture.New()
    local abilityLayerID = "component:magic-abilities"
    local castableAbilityEntry = {
        categoryID = 2,
        dynamicID = 7,
        type = 3,
        hidden = false,
        enabled = true,
        rgba = 0xFFFFFFFF,
        spriteID = 123,
        content = nil,
        opConfig = {
            opBaseName = "Varrock Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
            TestOpIsHidden = function() return false end,
        },
    }
    local unavailableAbilityEntry = {
        rgba = 0x333333FF,
        opConfig = {
            opBaseName = "Lumbridge Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
    local lockedSkeletalHorrorEntry = {
        rgba = 0xFFFFFFFF,
        spriteID = 36148,
        opConfig = {
            opBaseName = "Skeletal Horror Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
    local lockedMaxGuildEntry = {
        rgba = 0xFFFFFFFF,
        spriteID = 36147,
        opConfig = {
            opBaseName = "Max Guild Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
    local kandarinAbilityEntry = {
        rgba = 0xFFFFFFFF,
        opConfig = {
            -- The client uses a lower-case "monastery" here. Destination matching
            -- must not depend on that presentation detail.
            opBaseName = "Kandarin monastery Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
    local warsRetreatAbilityEntry = {
        rgba = 0xFFFFFFFF,
        opConfig = {
            opBaseName = "War's Retreat Teleport",
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
    local abilityLayer = {
        visible = true,
        IterateDynamicComponents = function(_, callback)
            callback(castableAbilityEntry, false)
            callback(unavailableAbilityEntry, true)
            callback(lockedSkeletalHorrorEntry, true)
            callback(lockedMaxGuildEntry, true)
            callback(kandarinAbilityEntry, true)
            callback(warsRetreatAbilityEntry, true)
        end,
    }
    return {
        abilityLayerID = abilityLayerID,
        castableAbilityEntry = castableAbilityEntry,
        unavailableAbilityEntry = unavailableAbilityEntry,
        lockedSkeletalHorrorEntry = lockedSkeletalHorrorEntry,
        lockedMaxGuildEntry = lockedMaxGuildEntry,
        kandarinAbilityEntry = kandarinAbilityEntry,
        warsRetreatAbilityEntry = warsRetreatAbilityEntry,
        abilityLayer = abilityLayer,
    }
end

return Fixture

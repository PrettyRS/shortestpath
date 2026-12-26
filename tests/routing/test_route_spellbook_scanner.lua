package.path = "./?.lua;./?/init.lua;" .. package.path

local RoutePlanner = require("src/routing/planner")
local StandardSpellbook = require("src/transports/standard_spellbook")
local AncientSpellbook = require("src/transports/ancient_spellbook")
local LunarSpellbook = require("src/transports/lunar_spellbook")
local SpellbookScanner = require("src/transports/spellbook_scanner")
local spellbookFixture = require("tests/transports/spellbook_fixture").New()
local abilityLayerID = spellbookFixture.abilityLayerID
local kandarinAbilityEntry = spellbookFixture.kandarinAbilityEntry
local abilityLayer = spellbookFixture.abilityLayer

local allSpellbookDestinations = {}
for _, provider in ipairs({
    StandardSpellbook,
    AncientSpellbook,
    LunarSpellbook,
}) do
    for _, destination in ipairs(provider.destinations) do
        allSpellbookDestinations[#allSpellbookDestinations + 1] = destination
    end
end
local mixedSpellbookLayer = {
    visible = true,
    IterateDynamicComponents = function(_, callback)
        for _, spell in ipairs({
            { "Kharyrll Teleport", 0xFFFFFFFF },
            { "Moonclan Teleport", 0xFFFFFFFF },
            { "Ghorrock Teleport", 0x333333FF },
        }) do
            callback({
                rgba = spell[2],
                opConfig = {
                    opBaseName = spell[1],
                    GetOpName = function(_, index)
                        return index == 0 and "Cast" or ""
                    end,
                },
            }, false)
        end
    end,
}
local mixedSpells, mixedSpellState = SpellbookScanner.ReadCastable(allSpellbookDestinations, {
    GetComponent = function(_, componentID)
        return componentID == abilityLayerID and mixedSpellbookLayer or nil
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
    },
})
assert(
    mixedSpellState == "live"
        and mixedSpells["Kharyrll Teleport"]
        and mixedSpells["Moonclan Teleport"]
        and not mixedSpells["Ghorrock Teleport"],
    "the shared scanner must detect castable spells across every spellbook"
)
local liveSpells, liveSpellState = StandardSpellbook.ReadCastable({
    GetComponent = function(_, componentID)
        return componentID == abilityLayerID and abilityLayer or nil
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
    },
    Sprite = {
        FromID = function(spriteID)
            if spriteID == 36148 then
                return "SPELL_ICON_TELEPORT_SKELETAL_HORROR_LOCKED"
            end
            if spriteID == 36147 then
                return "SPELL_ICON_TELEPORT_MAX_GUILD_LOCKED"
            end
            return spriteID == 123 and "VARROCK_TELEPORT_ICON" or nil
        end,
    },
})
assert(
    liveSpellState == "live"
        and liveSpells["Varrock Teleport"]
        and liveSpells["Kandarin Monastery Teleport"]
        and liveSpells["War's Retreat Teleport"]
        and not liveSpells["Lumbridge Teleport"]
        and not liveSpells["Skeletal Horror Teleport"]
        and not liveSpells["Max Guild Teleport"],
    "live spell availability must reject dimmed and explicitly locked spell icons"
)

local staleAbilityLayer = {
    IterateDynamicComponents = function() end,
}
local liveSpellsAfterStaleLayer, liveSpellsAfterStaleLayerState = StandardSpellbook.ReadCastable({
    GetComponent = function(_, componentID)
        if componentID == "component:stale-magic-abilities" then
            return staleAbilityLayer
        end
        return componentID == abilityLayerID and abilityLayer or nil
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = "component:stale-magic-abilities",
        TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
    },
})
assert(
    liveSpellsAfterStaleLayerState == "live"
        and liveSpellsAfterStaleLayer["Camelot Teleport"] == nil
        and liveSpellsAfterStaleLayer["Kandarin Monastery Teleport"],
    "an empty stale ability layer must not hide a populated live layer"
)

local missingSpells, missingSpellState = StandardSpellbook.ReadCastable(
    { GetComponent = function() return nil end },
    { Component = {} }
)
assert(
    missingSpells == nil and missingSpellState == "unavailable",
    "a temporarily unloaded ability book must not look like a valid empty scan"
)

local grayKandarinLayer = {
    visible = false,
    IterateDynamicComponents = function(_, callback)
        callback({
            rgba = 0x333333FF,
            opConfig = {
                opBaseName = "Kandarin monastery Teleport",
                GetOpName = function(_, index)
                    return index == 0 and "Cast" or ""
                end,
            },
        }, false)
    end,
}
local whiteKandarinLayer = {
    visible = false,
    IterateDynamicComponents = function(_, callback)
        callback(kandarinAbilityEntry, false)
    end,
}
local spellsFromCompetingLayers = StandardSpellbook.ReadCastable({
    GetComponent = function(_, componentID)
        if componentID == "component:gray-magic-abilities" then
            return grayKandarinLayer
        end
        if componentID == "component:white-magic-abilities" then
            return whiteKandarinLayer
        end
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = "component:gray-magic-abilities",
        TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = "component:white-magic-abilities",
    },
})
assert(
    spellsFromCompetingLayers["Kandarin Monastery Teleport"],
    "equivalent hidden layouts must prefer the copy with live castable entries"
)

local nestedAbilityLayer = {
    visible = true,
    IterateDynamicComponents = function() end,
    IterateStaticComponents = function(_, callback)
        callback({
            IterateStaticComponents = function() end,
            IterateDynamicComponents = function(_, nestedCallback)
                nestedCallback(kandarinAbilityEntry, false)
            end,
        }, true)
    end,
}
local nestedSpells, nestedSpellState, nestedDetails = StandardSpellbook.ReadCastable({
    GetComponent = function(_, componentID)
        return componentID == abilityLayerID and nestedAbilityLayer or nil
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
    },
})
assert(
    nestedSpellState == "live" and nestedSpells["Kandarin Monastery Teleport"] and nestedDetails.visited == 3,
    "spell discovery must traverse nested static and dynamic ability containers"
)

local callbackActive = false
local callbackScopedEntry = setmetatable({}, {
    __index = function(_, key)
        if not callbackActive then return nil end
        if key == "rgba" then return 0xFFFFFFFF end
        if key == "opConfig" then
            return {
                opBaseName = "<col=ffffff>Camelot\194\160Teleport</col>",
                GetOpName = function(_, index)
                    return index == 0 and "Cast" or ""
                end,
            }
        end
    end,
})
local callbackScopedLayer = {
    IterateStaticComponents = function() end,
    IterateDynamicComponents = function(_, callback)
        callbackActive = true
        callback(callbackScopedEntry, false)
        callbackActive = false
    end,
}
local callbackScopedSpells = StandardSpellbook.ReadCastable({
    GetComponent = function(_, componentID)
        return componentID == abilityLayerID and callbackScopedLayer or nil
    end,
}, {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = abilityLayerID,
    },
})
assert(
    callbackScopedSpells["Camelot Teleport"],
    "spell operation metadata must be consumed inside the iterator callback"
)

local kandarinSources = StandardSpellbook.GetSources({
    options = {
        availableSpellbookTeleports = liveSpells,
    },
})
local foundKandarinSource = false
for _, source in ipairs(kandarinSources) do
    if source.transport.name == "Kandarin Monastery Teleport" then
        foundKandarinSource = source.x == 2606 and source.z == 3219 and source.level == 0
    end
end
assert(foundKandarinSource, "an available Kandarin Monastery Teleport must become a route source")

local kandarinJob = assert(RoutePlanner.Start(3000, 3000, 0, 2607, 3222, 0, {
    useLodestones = false,
    useSpellbookTeleports = true,
    availableSpellbookTeleports = liveSpells,
    neighborMask = function() return 0xFF end,
}))
assert(
    kandarinJob.transport and kandarinJob.transport.name == "Kandarin Monastery Teleport",
    "the route planner should suggest an available Kandarin Monastery Teleport"
)

print("route spellbook_scanner tests passed")

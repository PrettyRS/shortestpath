package.path = "./?.lua;./?/init.lua;" .. package.path

local Scanner = require("src/transports/spellbook_scanner")
local Standard = require("src/transports/standard_spellbook")
local Ancient = require("src/transports/ancient_spellbook")
local Lunar = require("src/transports/lunar_spellbook")
local Lodestones = require("src/transports/lodestones")

local spellNames = {
    "Varrock Teleport",
    "Falador Teleport",
    "Ardougne Teleport",
    "Lumbridge Teleport",
    "Camelot Teleport",
    "Home Teleport",
    "Moonclan Teleport",
    "Kharyrll Teleport",
    "Taverley Teleport",
}
local destinations = {}
for _, name in ipairs(spellNames) do
    destinations[#destinations + 1] = { name = name }
end

local ids = {
    Component = {
        TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = 1,
        TOPLEVEL_V2_PARENT_SUBOVERLAY_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = 2,
    },
    Sprite = {
        FromID = function(spriteID)
            if spriteID == 99 then return "SPELL_ICON_TELEPORT_LOCKED" end
            return "SPELL_ICON_TELEPORT"
        end,
    },
}

local function entry(name, spriteID, rgba)
    return {
        spriteID = spriteID,
        rgba = rgba or 0xFFFFFFFF,
        opConfig = {
            opBaseName = name,
            GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
        },
    }
end

local function layer(entries, visible)
    return {
        visible = visible,
        IterateDynamicComponents = function(_, callback)
            for _, component in ipairs(entries) do
                callback(component, true)
            end
        end,
    }
end

local function scan(layers)
    return Scanner.ReadCastable(destinations, {
        GetComponent = function(_, componentID) return layers[componentID] end,
    }, ids)
end

local function sourceNamed(sources, name)
    for _, source in ipairs(sources) do
        if source.transport.name == name then return source end
    end
    return nil
end

local function testScannerSelection()
    local hidden = layer({
        entry("Varrock Teleport", 11),
        entry("Falador Teleport", 12),
        entry("Ardougne Teleport", 13),
        entry("Lumbridge Teleport", 14),
        entry("Camelot Teleport", 15),
        entry("Home Teleport", 16),
        entry("Moonclan Teleport", 17),
        entry("Kharyrll Teleport", 18),
    }, false)
    local visible = layer({
        entry("Varrock Teleport", 21),
        entry("Camelot Teleport", 99),
        entry("Lumbridge Teleport", 0),
        entry("Home Teleport"),
        entry("Moonclan Teleport", 88, 0x333333FF),
        entry("Kharyrll Teleport", -1),
        entry("Ardougne Teleport", "not a sprite ID"),
    }, true)
    local available, state, diagnostics = scan({ hidden, visible })
    assert(
        state == "live" and diagnostics.layers == 2 and diagnostics.recognized == 7,
        "the visible layer must win even when a hidden layer has more recognized spells"
    )
    assert(
        available["Varrock Teleport"] == true and diagnostics.sprites["Varrock Teleport"] == 21,
        "sprite metadata and availability must come from the same selected layer"
    )
    assert(
        available["Lumbridge Teleport"] == true and diagnostics.sprites["Lumbridge Teleport"] == 0,
        "sprite ID zero is valid"
    )
    assert(
        available["Home Teleport"] == true and diagnostics.sprites["Home Teleport"] == nil,
        "a castable spell without a sprite remains available"
    )
    assert(
        available["Camelot Teleport"] == nil and diagnostics.sprites["Camelot Teleport"] == nil,
        "locked spell sprites must not be copied"
    )
    assert(
        available["Moonclan Teleport"] == nil and diagnostics.sprites["Moonclan Teleport"] == nil,
        "dimmed spell sprites must not be copied"
    )
    assert(
        available["Kharyrll Teleport"] == true and diagnostics.sprites["Kharyrll Teleport"] == nil,
        "negative sprite IDs must not be published"
    )
    assert(
        available["Ardougne Teleport"] == true and diagnostics.sprites["Ardougne Teleport"] == nil,
        "non-numeric sprite IDs must not be published"
    )
    assert(
        available["Falador Teleport"] == nil and diagnostics.sprites["Falador Teleport"] == nil,
        "sprite metadata from the discarded layer must not leak"
    )
end

local function testTransientSpriteAndMissingLayers()
    local active = false
    local scoped = setmetatable({}, {
        __index = function(_, key)
            if not active then error("component handle has expired") end
            if key == "spriteID" then return 42 end
            if key == "rgba" then return 0xFFFFFFFF end
            if key == "opConfig" then
                return {
                    opBaseName = "Varrock Teleport",
                    GetOpName = function(_, index) return index == 0 and "Cast" or "" end,
                }
            end
        end,
    })
    local scopedLayer = {
        visible = true,
        IterateDynamicComponents = function(_, callback)
            active = true
            callback(scoped, true)
            active = false
        end,
    }
    local available, state, diagnostics = scan({ scopedLayer })
    assert(
        state == "live" and available["Varrock Teleport"] == true and diagnostics.sprites["Varrock Teleport"] == 42,
        "sprite IDs must be captured while transient ability components are valid"
    )

    local missing, missingState, missingDetails = scan({})
    assert(
        missing == nil and missingState == "unavailable" and next(missingDetails.sprites) == nil,
        "unloaded ability layers have no sprite metadata"
    )
    local notReady, notReadyState, notReadyDetails = scan({ layer({}, true) })
    assert(
        notReady == nil and notReadyState == "not_ready" and next(notReadyDetails.sprites) == nil,
        "unrecognized ability layers have no sprite metadata"
    )
end

local function testStandardSources()
    local options = {
        availableSpellbookTeleports = {
            ["Varrock Teleport"] = true,
            ["Wendlewick Teleport"] = true,
            ["Max Guild Teleport"] = true,
            ["Taverley Teleport"] = true,
            ["Falador Teleport"] = false,
        },
        spellbookSprites = {
            ["Varrock Teleport"] = 71,
            ["Wendlewick Teleport"] = 72,
            ["Max Guild Teleport"] = 73,
            ["Falador Teleport"] = 74,
        },
        completedQuests = { ["Wiz Kid"] = true },
        maxGuildTeleportToggle = 1,
    }
    local sources = Standard.GetSources({ options = options })
    assert(
        sourceNamed(sources, "Varrock Teleport").transport.iconSpriteID == 71,
        "ordinary standard teleports use their scanned spell sprite"
    )
    local farm = assert(sourceNamed(sources, "Wendlewick Teleport (Marigold Farm)"))
    assert(
        farm.transport.iconSpriteID == 72 and farm.x == 3562 and farm.z == 1488,
        "aliased destinations use the casting spell's sprite without changing their landing tile"
    )
    assert(
        sourceNamed(sources, "Wendlewick Teleport").transport.iconSpriteID == 72,
        "a spell's normal and alternate landings share its icon"
    )
    local guild = assert(sourceNamed(sources, "Max Guild Teleport"))
    assert(
        guild.transport.iconSpriteID == 73 and guild.x == 2276 and guild.z == 3313 and guild.level == 1,
        "Max Guild's tower destination retains its sprite after coordinate resolution"
    )
    options.maxGuildTeleportToggle = 0
    guild = assert(sourceNamed(Standard.GetSources({ options = options }), "Max Guild Teleport"))
    assert(
        guild.transport.iconSpriteID == 73 and guild.x == 2276 and guild.z == 3327,
        "Max Guild's garden destination retains its sprite after coordinate resolution"
    )
    assert(
        sourceNamed(sources, "Taverley Teleport").transport.iconSpriteID == nil,
        "missing sprite metadata does not invent an icon"
    )
    assert(
        sourceNamed(sources, "Falador Teleport") == nil,
        "sprite metadata must not turn unavailable spells into route sources"
    )
end

local function testOtherSources()
    local ancientSources = Ancient.GetSources({
        options = {
            availableSpellbookTeleports = { ["Kharyrll Teleport"] = true },
            spellbookSprites = { ["Kharyrll Teleport"] = 81, ["Ghorrock Teleport"] = 82 },
        },
    })
    assert(
        sourceNamed(ancientSources, "Kharyrll Teleport").transport.iconSpriteID == 81,
        "Ancient Magicks transports carry their scanned sprite"
    )
    assert(
        sourceNamed(ancientSources, "Ghorrock Teleport") == nil,
        "uncastable Ancient Magicks remain unavailable despite scanned sprite metadata"
    )

    local lunarSources = Lunar.GetSources({
        options = {
            availableSpellbookTeleports = { ["Moonclan Teleport"] = true },
            spellbookSprites = { ["Moonclan Teleport"] = 91 },
        },
    })
    assert(
        sourceNamed(lunarSources, "Moonclan Teleport").transport.iconSpriteID == 91,
        "Lunar transports carry their scanned sprite"
    )

    local lodestoneOptions = {
        lodestones = {
            { name = "Varrock", x = 3213, z = 3376, level = 0 },
            { name = "Falador", x = 2966, z = 3403, level = 0 },
        },
        unlockedLodestones = { Varrock = true, Falador = true },
        spellbookSprites = { ["Home Teleport"] = 101, Varrock = 102 },
    }
    local lodestoneSources = Lodestones.GetSources({ options = lodestoneOptions })
    assert(
        sourceNamed(lodestoneSources, "Varrock").transport.iconSpriteID == 101
            and sourceNamed(lodestoneSources, "Falador").transport.iconSpriteID == 101,
        "all lodestones use the Home Teleport sprite, not a destination-specific icon"
    )
    lodestoneOptions.spellbookSprites = nil
    assert(
        sourceNamed(Lodestones.GetSources({ options = lodestoneOptions }), "Varrock").transport.iconSpriteID == nil,
        "lodestones without a scanned Home Teleport sprite remain iconless"
    )
end

testScannerSelection()
testTransientSpriteAndMissingLayers()
testStandardSources()
testOtherSources()

print("Spellbook scanner and transport sprite metadata passed")

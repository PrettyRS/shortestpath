package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/poi_definitions_fixture").new()
-- Exact terminal suffixes pair the observed base artwork with the newer RS3 artwork,
-- irrespective of the native namespace's enumeration order or sprite availability.
do
    local rows = {
        { id = 3402, configName = "THIGUI_CRAFTINGSHOPICON_RS3", spriteID = 22384 },
        { id = 1938, configName = "WILDERNESS_DUNGEONS_MAGE_BANK_RS3", spriteID = 20903 },
        { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1 },
        { id = 68, configName = "WILDERNESS_DUNGEONS_MAGE_BANK", spriteID = -1 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(
        result.visited == 4
            and result.matchedScanned == 4
            and result.matches == 4
            and result.pairsFound == 2
            and result.pairsReported == 2
            and result.counterparts == 0
    )
    h.assertIDs({ 68, 1938, 88, 3402 })
    assert(
        h.lineFor(68):find("sprite=-1 spriteName=nil", 1, true)
            and h.lineFor(1938):find("sprite=20903", 1, true)
            and h.lineFor(68):find("pair=68:1938 variant=base pairState=complete", 1, true)
            and h.lineFor(1938):find("pair=68:1938 variant=rs3 pairState=complete", 1, true)
    )
    assert(
        h.lineFor(88):find("pair=88:3402 variant=base pairState=complete", 1, true)
            and h.lineFor(3402):find("pair=88:3402 variant=rs3 pairState=complete", 1, true)
    )
end

-- A single selected member brings its exact unselected companion along, in
-- either direction; a near-name is not a family, even when it contains RS3.
do
    local rows = {
        { id = 800, configName = "STAR_CRAFT_RS3", spriteID = -1, showOnMiniMap = false },
        { id = 3100, configName = "DUNGEON_GLOW_RS3", spriteID = 22336 },
        { id = 801, configName = "STAR_CRAFT", spriteID = 22336 },
        { id = 3000, configName = "DUNGEON_GLOW", spriteID = -1 },
        { id = 3200, configName = "DUNGEON_GLOW_RS3_EXTRA", spriteID = 22336 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(
        result.matchedScanned == 3
            and result.matches == 5
            and result.reported == 5
            and result.pairsFound == 2
            and result.pairsReported == 2
            and result.counterparts == 2
    )
    h.assertIDs({ 801, 800, 3000, 3100, 3200 })
    assert(
        h.lineFor(800):find("selection=counterpart", 1, true)
            and h.lineFor(800):find("showOnMiniMap=false", 1, true)
            and h.lineFor(3000):find("selection=counterpart", 1, true)
            and h.lineFor(3200):find("pair=3200:nil variant=base pairState=unpaired", 1, true)
    )
    assert(h.metadataReads.category == 5, "only reported companions may read metadata")
end

-- Duplicate names are ambiguous rather than silently selecting one numeric
-- definition; missing names have no invented base or RS3 identity.
do
    local rows = {
        { id = 8, configName = "BANK_MARKER", spriteID = -1 },
        { id = 9, configName = "bank_marker", spriteID = -1 },
        { id = 10, configName = "BANK_MARKER_RS3", spriteID = -1 },
        { id = 11, configName = "SHOP_MARKER", spriteID = -1 },
        { id = 12, configName = "SHOP_MARKER_rs3", spriteID = -1 },
        { id = 13, configName = "SHOP_MARKER_RS3", spriteID = -1 },
        { id = 14, configName = "", spriteID = 22336 },
        { id = 15, spriteID = 22336 },
        { id = 16, configName = "_RS3", spriteID = 22336 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(result.matches == 9 and result.pairsFound == 0 and result.pairsReported == 0 and result.counterparts == 0)
    assert(
        h.lineFor(8):find("pair=8:nil variant=base pairState=ambiguous-name", 1, true)
            and h.lineFor(10):find("pair=nil:10 variant=rs3 pairState=ambiguous-name", 1, true)
            and h.lineFor(11):find("pair=11:nil variant=base pairState=ambiguous-name", 1, true)
            and h.lineFor(12):find("pair=nil:12 variant=rs3 pairState=ambiguous-name", 1, true)
            and h.lineFor(14):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true)
            and h.lineFor(15):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true)
            and h.lineFor(16):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true)
    )
end

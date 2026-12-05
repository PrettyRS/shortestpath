package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/poi_definitions_fixture").new()
-- Artwork alone cannot promote workshop or QUEST-token noise, including
-- misleading name hits; CONQUEST is not the QUEST token.
do
    local rows = {
        { id = 1, configName = "THIGUI_WORKSHOP_SHOP", spriteID = 22336 },
        { id = 2, configName = "ME_QUEST_START", spriteID = 22336 },
        { id = 3, configName = "CONQUEST_BANK", spriteID = -1 },
        { id = 4, configName = "BANK_WORKSHOP_RS3", spriteID = 22336 },
        { id = 5, configName = "BANK_WORKSHOP", spriteID = 22336 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(result.matches == 1 and result.pairsFound == 0)
    h.assertIDs({ 3 })
end

-- Fixed-ID lookups survive missing enumeration and carry exact partners even
-- when neither partner independently satisfies the discovery predicate.
do
    local knownRows = {
        [526] = { id = 526, configName = "DUNGEON_ENTRANCE_A", spriteID = -1 },
        [536] = { id = 536, configName = "DUNGEON_ENTRANCE_B_RS3", spriteID = -1 },
    }
    local rows = {
        { id = 1700, configName = "DUNGEON_ENTRANCE_B", spriteID = -1 },
        { id = 1600, configName = "DUNGEON_ENTRANCE_A_RS3", spriteID = -1 },
        knownRows[526],
    }
    local result = h.run(#rows, function(index) return rows[index] end, knownRows)
    assert(
        result.knownLookups == 2
            and result.knownFound == 2
            and result.matchedScanned == 1
            and result.matches == 4
            and result.pairsFound == 2
            and result.pairsReported == 2
            and result.counterparts == 2
    )
    h.assertIDs({ 526, 1600, 1700, 536 })
    assert(
        h.lineFor(526):find("selection=known-id", 1, true)
            and h.lineFor(536):find("selection=known-id", 1, true)
            and h.lineFor(1600):find("selection=counterpart", 1, true)
            and h.lineFor(1700):find("selection=counterpart", 1, true)
    )
end

-- Complete high-ID families outrank low-ID legacy matches, regardless of
-- enumeration order or the individual variant sprite IDs.
do
    local rows = {}
    for index = 1, 70 do
        local elementID = 100 + index
        rows[#rows + 1] = { id = elementID, configName = "BANK_" .. elementID, spriteID = -1 }
    end
    rows[#rows + 1] = { id = 3402, configName = "THIGUI_CRAFTINGSHOPICON_RS3", spriteID = 22384 }
    rows[#rows + 1] = { id = 1938, configName = "WILDERNESS_DUNGEONS_MAGE_BANK_RS3", spriteID = 20903 }
    rows[#rows + 1] = { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1 }
    rows[#rows + 1] = { id = 68, configName = "WILDERNESS_DUNGEONS_MAGE_BANK", spriteID = -1 }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(
        result.matches == 74
            and result.reported == 64
            and result.outputLimit == "definitions"
            and result.pairsFound == 2
            and result.pairsReported == 2
    )
    local ids = h.matchIDs()
    assert(ids[1] == 68 and ids[2] == 1938 and ids[3] == 88 and ids[4] == 3402)
    assert(not h.lineFor(170), "standalone matches must not displace complete families")
end

-- With one slot left, a complete pair is skipped, never cut in half; a lower
-- priority singleton can still use the remaining definition line.
do
    local known = { [526] = { id = 526, configName = "KNOWN_ENTRANCE", spriteID = -1 } }
    local rows = {}
    for index = 1, 32 do
        rows[#rows + 1] = { id = 100 + index, configName = "FAMILY_" .. index, spriteID = 22336 }
        rows[#rows + 1] = { id = 4000 + index, configName = "FAMILY_" .. index .. "_RS3", spriteID = -1 }
    end
    rows[#rows + 1] = { id = 9000, configName = "LAST_RS3", spriteID = 22336 }
    local result = h.run(#rows, function(index) return rows[index] end, known)
    assert(
        result.matches == 66
            and result.reported == 64
            and result.pairsFound == 32
            and result.pairsReported == 31
            and result.counterparts == 32
            and result.outputLimit == "definitions"
    )
    assert(h.lineFor(526) and h.lineFor(9000) and h.lineFor(131) and h.lineFor(4031))
    assert(not h.lineFor(132) and not h.lineFor(4032))
end

-- The 8192nd record is inspected; an unseen suffix beyond that boundary is
-- unobserved rather than falsely declared absent. A full scan can confirm it.
do
    local function row(index)
        if index == 8191 then return { id = 9001, configName = "END_BANK", spriteID = -1 } end
        if index == 8192 then return { id = 9002, configName = "END_BANK_RS3", spriteID = -1 } end
        return { id = index + 10000, spriteID = -1 }
    end
    local exact = h.run(8192, row)
    assert(exact.limit == "none" and exact.matches == 2 and exact.pairsFound == 1 and exact.pairsReported == 1)
    h.assertIDs({ 9001, 9002 })

    local partial = h.run(8193, function(index)
        if index == 8192 then return { id = 9001, configName = "END_BANK", spriteID = -1 } end
        if index == 8193 then return { id = 9002, configName = "END_BANK_RS3", spriteID = -1 } end
        return { id = index + 10000, spriteID = -1 }
    end)
    assert(
        partial.limit == "definitions"
            and partial.matches == nil
            and partial.matchedScanned == 1
            and partial.pairsFound == 0
            and partial.pairsReported == 0
    )
    h.assertIDs({ 9001 })
    assert(h.lineFor(9001):find("pair=9001:nil variant=base pairState=unobserved", 1, true))
end

-- Naming, not category or proximity, determines families; case-insensitive
-- exact suffix pairing beats RS3 singles, named bases, and sprite-only singles.
do
    local rows = {
        { id = 100, configName = "RELIC_STORE", spriteID = -1 },
        { id = 60, configName = "ARTIFACT_RS3", spriteID = 22336 },
        { id = 70, configName = "RUNE_BOX", spriteID = 22336 },
        { id = 130, configName = "DORMANT", spriteID = -1 },
        { id = 131, configName = "dormant_rs3", spriteID = -1 },
        { id = 80, configName = "CRYSTAL_SHOP_rs3", spriteID = -1 },
        { id = 90, configName = "crystal_shop", spriteID = -1 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(
        result.matchedScanned == 5
            and result.matches == 5
            and result.pairsFound == 1
            and result.pairsReported == 1
            and result.counterparts == 0
    )
    h.assertIDs({ 90, 80, 60, 100, 70 })
    assert(
        h.lineFor(90):find("pair=90:80 variant=base pairState=complete", 1, true)
            and h.lineFor(80):find("pair=90:80 variant=rs3 pairState=complete", 1, true)
    )
    assert(not h.lineFor(130) and not h.lineFor(131))
end

-- A repeated version suffix must not reuse one definition in two reported pairs.
do
    local rows = {
        { id = 1, configName = "BANK_MARKER", spriteID = -1 },
        { id = 2, configName = "BANK_MARKER_RS3", spriteID = -1 },
        { id = 3, configName = "BANK_MARKER_RS3_RS3", spriteID = -1 },
    }
    local result = h.run(#rows, function(index) return rows[index] end)
    assert(result.matches == 3 and result.reported == 3 and result.pairsFound == 1 and result.pairsReported == 1)
    h.assertIDs({ 1, 2, 3 })
    assert(
        h.lineFor(3):find("pair=nil:nil variant=unknown", 1, true),
        "ambiguous version chains must not manufacture overlapping families"
    )
end

print("world map element inspector tests passed")

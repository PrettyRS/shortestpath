package.path = "./?.lua;./?/init.lua;" .. package.path

local logs = {}
log = function(line)
    assert(type(line) == "string" and #line <= 1024 and not line:find("[%c]"),
        "each console observation must be bounded and line-safe")
    logs[#logs + 1] = line
end

-- A definition lookup must not need a visible map or any of the UI/gameplay APIs.
ui, id, Event, var, Mouse, Player = nil, nil, nil, nil, nil, nil
config = nil
local Inspector = require("src/world_map_element_inspector")
assert(type(Inspector.Run) == "function" and #logs == 0)

local allowed = {
    id = true, configName = true, category = true, spriteID = true,
    spriteMouseOverID = true, text = true, subjectText = true,
    isMultiMapElement = true, listable = true, showOnMiniMap = true, minimapIconScale = true,
}
local metadataReads
local function proxy(row)
    return setmetatable({}, { __index = function(_, field)
        assert(allowed[field], "undocumented MapElement property: " .. tostring(field))
        if field ~= "spriteID" and field ~= "spriteMouseOverID" then
            metadataReads[field] = (metadataReads[field] or 0) + 1
        end
        return row[field]
    end })
end
local function definitions(length, rowAt, knownRows)
    local rows, byID = {}, {}
    for index = 1, length do
        local row = rowAt(index)
        rows[index], byID[row.id] = row, row
    end
    return setmetatable({
        FromID = function(elementID)
            local row = knownRows and knownRows[elementID] or byID[elementID]
            return row and proxy(row)
        end,
    }, {
        __index = function(_, property)
            error("unexpected namespace access: " .. tostring(property))
        end,
        __pairs = function()
            local position = 0
            return function()
                position = position + 1
                local row = rows[position]
                if not row then return nil end
                return row.id, proxy(row)
            end
        end,
    })
end
local function run(length, rowAt, knownRows)
    logs, metadataReads = {}, {}
    config = { MapElement = definitions(length, rowAt, knownRows) }
    local result = Inspector.Run()
    config = nil
    for field, value in pairs(result) do
        assert(type(value) == "number" or type(value) == "string",
            "summary must not retain native config proxies: " .. field)
    end
    assert(logs[#logs]:find("poi-definition-summary ", 1, true))
    return result
end
local function lineFor(elementID)
    for _, line in ipairs(logs) do
        if line:find("poi-definition-match element=" .. elementID .. " ", 1, true) then
            return line
        end
    end
end
local function matchIDs()
    local ids = {}
    for _, line in ipairs(logs) do
        local elementID = line:match("poi%-definition%-match element=(%d+) ")
        if elementID then ids[#ids + 1] = tonumber(elementID) end
    end
    return ids
end
local function assertIDs(expected)
    local actual = matchIDs()
    assert(#actual == #expected, "unexpected number of reported definitions")
    for index, value in ipairs(expected) do
        assert(actual[index] == value, "definitions must prioritize known pairs, complete pairs, RS3 singles, names, then sprites")
    end
end

-- An absent native namespace is not evidence that no matching definitions exist.
do
    logs = {}
    local missing = Inspector.Run()
    assert(missing.visited == 0 and missing.matchedScanned == 0 and missing.matches == nil
        and missing.reported == 0 and missing.limit == "unavailable"
        and missing.outputLimit == "none" and missing.pairsFound == 0
        and missing.pairsReported == 0 and missing.counterparts == 0)
    assert(#logs == 1 and logs[1]:find("matches=unavailable", 1, true)
        and logs[1]:find("coordinates=not-exposed", 1, true)
        and logs[1]:find("pairsFound=0 pairsReported=0 counterparts=0 pairing=exact-name-_RS3", 1, true))
    config = {}
    logs = {}
    local absent = Inspector.Run()
    assert(absent.limit == "unavailable" and absent.matches == nil and #logs == 1)
    config = nil
end

-- Namespace iteration uses numeric keys, not ipairs or a contiguous numeric array.
-- Matching through either field is independent; two definitions can use one sprite.
do
    local rows = {
        { id = 90, configName = "Raid\n\r\0marker", category = 8, spriteID = 22336,
            spriteMouseOverID = 900, text = string.rep("Q", 200) .. "\nLEAK",
            subjectText = "hover\nsubject", isMultiMapElement = false, listable = true },
        { id = 9, configName = "Unknown", spriteID = 22343, spriteMouseOverID = 99999 },
        { id = 70, configName = "Another raid", category = 2, spriteID = 22336,
            text = "Second place", subjectText = "Raid", isMultiMapElement = true, listable = false },
        { id = 40, configName = "Both", category = 4, spriteID = 22340,
            spriteMouseOverID = 22345, text = "Tutorial", subjectText = "", listable = true },
        { id = 5, configName = "Hover only", category = 3, spriteID = 888,
            spriteMouseOverID = 22337, text = "Demon", subjectText = "Raid" },
        { id = 200, configName = "Unmatched", spriteID = 0, spriteMouseOverID = 0 },
    }
    local result = run(#rows, function(position) return rows[position] end)
    assert(result.visited == 6 and result.matchedScanned == 4 and result.matches == 4
        and result.reported == 4 and result.limit == "none" and result.outputLimit == "none")
    assertIDs({ 5, 40, 70, 90 })
    assert(lineFor(5):find("sprite=888 spriteName=nil hover=22337 hoverName=\"DEMON_RAID_SITE\" matched=hover", 1, true))
    assert(lineFor(40):find("sprite=22340 spriteName=\"COOKING_TUTOR\" hover=22345 hoverName=\"PRAYER_TUTOR\" matched=both", 1, true))
    assert(lineFor(70):find("spriteName=\"GOBLIN_RAID_SITE\"", 1, true)
        and lineFor(90):find("spriteName=\"GOBLIN_RAID_SITE\"", 1, true),
        "a repeated sprite must retain each map-element ID")
    assert(lineFor(70):find("multi=true listable=false", 1, true))
    assert(lineFor(90):find("name=\"Raid   marker\" category=8", 1, true)
        and lineFor(90):find("<truncated>", 1, true)
        and not lineFor(90):find("LEAK", 1, true), "metadata must be line-safe and capped")
    assert(not lineFor(9) and not lineFor(200), "catalog gaps and unrecognized sprites must be excluded")
    assert(logs[#logs]:find("coordinates=not-exposed source=config-definitions-only", 1, true))
    assert(metadataReads.configName == 6 and metadataReads.category == 4,
        "name filtering must not copy other metadata for unmatched definitions")
end

-- Byte-limited metadata must not split UTF-8 characters in the copied console dump.
do
    for _, sample in ipairs({
        { string.rep("A", 79) .. "界Z", string.rep("A", 79) },
        { string.rep("A", 78) .. "é界", string.rep("A", 78) .. "é" },
    }) do
        run(1, function()
            return { id = 1, configName = "Unicode", spriteID = 22360, text = sample[1] }
        end)
        local line = assert(lineFor(1))
        assert(utf8.len(line) and line:find("text=\"" .. sample[2] .. "<truncated>\"", 1, true),
            "metadata truncation must preserve complete UTF-8 characters")
    end
end

-- Names are inspected for selection, but other metadata is limited to reported definitions.
do
    local result = run(70, function(index)
        return { id = index, configName = "Definition " .. index, category = index,
            spriteID = 22336, spriteMouseOverID = -1 }
    end)
    assert(result.visited == 70 and result.matchedScanned == 70 and result.matches == 70
        and result.reported == 64 and result.limit == "none" and result.outputLimit == "definitions")
    local expected = {}
    for elementID = 1, 64 do expected[elementID] = elementID end
    assertIDs(expected)
    assert(not lineFor(65) and not lineFor(70) and metadataReads.category == 64)
    assert(logs[#logs]:find("matches=70 reported=64 limit=none outputLimit=definitions", 1, true))
end

-- An unordered iterator must not let its first 64 IDs hide a lower late match.
do
    local result = run(66, function(index)
        local elementID = index <= 64 and 1000 + index or index - 1
        return { id = elementID, configName = "Candidate", spriteID = 22337 }
    end)
    assert(result.matches == 66 and result.reported == 64)
    local expected = { 64, 65 }
    for elementID = 1001, 1062 do expected[#expected + 1] = elementID end
    assertIDs(expected)
    assert(metadataReads.category == 64, "evicted candidates must not read unreported metadata")
end

-- The exact scan boundary is complete; one additional definition makes counts partial,
-- including when the scanned prefix has zero matches.
do
    local exact = run(8192, function(index)
        return { id = 10000 + index, spriteID = index == 8192 and 22336 or -1 }
    end)
    assert(exact.visited == 8192 and exact.matchedScanned == 1 and exact.matches == 1
        and exact.reported == 1 and exact.limit == "none" and exact.outputLimit == "none")
    assertIDs({ 18192 })

    local partial = run(8193, function(index)
        return { id = 10000 + index, spriteID = index == 8193 and 22336 or -1 }
    end)
    assert(partial.visited == 8192 and partial.matchedScanned == 0 and partial.matches == nil
        and partial.reported == 0 and partial.limit == "definitions"
        and partial.outputLimit == "none")
    assertIDs({})
    assert(logs[#logs]:find("matchedScanned=0 matches=unavailable reported=0 limit=definitions", 1, true))

    local empty = run(0, function() error("empty namespace must not yield") end)
    assert(empty.visited == 0 and empty.matchedScanned == 0 and empty.matches == 0
        and empty.limit == "none" and logs[#logs]:find("matches=0", 1, true))
end

-- Known map links bypass artwork filtering and are not double-counted during enumeration.
do
    local rows = {
        { id = 1, configName = "MiXeD_BaNk_icon", spriteID = 99999,
            showOnMiniMap = false, minimapIconScale = 16 },
        { id = 526, configName = "DUNGEON_ENTRANCE_A", spriteID = -1, showOnMiniMap = true },
        { id = 536, configName = "DUNGEON_ENTRANCE_B", spriteID = 99999 },
        { id = 2, configName = "MAGIC_SHOP_ICON", spriteID = -1, showOnMiniMap = true },
        { id = 3, configName = "GENERAL_STORE_ICON", spriteID = 99999 },
        { id = 4, configName = "OTHER_ICON", spriteID = -1, text = "Bank" },
    }
    local knownRows = { [526] = rows[2], [536] = rows[3] }
    local result = run(#rows, function(index) return rows[index] end, knownRows)
    assert(result.matches == 5 and result.matchedScanned == 5 and result.knownFound == 2
        and result.knownLookups == 2 and result.knownMissing == "none")
    assertIDs({ 526, 536, 1, 2, 3 })
    assert(lineFor(526):find("selection=known-id apiID=526 showOnMiniMap=true", 1, true))
    assert(lineFor(1):find("matched=none", 1, true)
        and lineFor(1):find("selection=name:bank apiID=1 showOnMiniMap=false minimapIconScale=16", 1, true))
    assert(lineFor(2):find("selection=name:shop", 1, true)
        and lineFor(3):find("selection=name:store", 1, true))
    assert(lineFor(536):find("showOnMiniMap=nil minimapIconScale=nil", 1, true)
        and logs[#logs]:find("visibility=unclassified", 1, true),
        "missing or ambiguous visibility getters must not classify a marker's rendering scope")
    assert(not lineFor(4), "name probing must inspect config names, not infer names from display text")
end

-- A crowded report reserves its first slots for known links, then name-selected definitions.
do
    local knownRows = {
        [526] = { id = 526, configName = "DUNGEON_A", spriteID = -1 },
        [536] = { id = 536, configName = "DUNGEON_B", spriteID = -1 },
    }
    local result = run(71, function(index)
        if index == 1 then return { id = 1, configName = "Other", spriteID = 22360 } end
        local elementID = 10000 + 72 - index
        return { id = elementID, configName = "bank_" .. elementID, spriteID = 99999 }
    end, knownRows)
    assert(result.matches == 73 and result.reported == 64 and result.outputLimit == "definitions")
    local expected = { 526, 536 }
    for elementID = 10001, 10062 do expected[#expected + 1] = elementID end
    assertIDs(expected)
    assert(not lineFor(1), "sprite-only matches must not crowd out targeted name matches")

    local partial = run(8193, function(index)
        return { id = 10000 + index, spriteID = -1 }
    end, knownRows)
    assert(partial.limit == "definitions" and partial.matches == nil and partial.matchedScanned == 0
        and partial.knownFound == 2 and partial.reported == 2)
    assertIDs({ 526, 536 })
    local missing = run(0, function() error("empty iterator") end)
    assert(missing.matches == 0 and missing.knownFound == 0 and missing.knownMissing == "526,536"
        and logs[#logs]:find("knownMissing=526,536", 1, true),
        "failed fixed-ID lookups must be explicit, not fabricated definitions")
end

-- Exact terminal suffixes pair the observed base artwork with the newer RS3 artwork,
-- irrespective of the native namespace's enumeration order or sprite availability.
do
    local rows = {
        { id = 3402, configName = "THIGUI_CRAFTINGSHOPICON_RS3", spriteID = 22384 },
        { id = 1938, configName = "WILDERNESS_DUNGEONS_MAGE_BANK_RS3", spriteID = 20903 },
        { id = 88, configName = "THIGUI_CRAFTINGSHOPICON", spriteID = -1 },
        { id = 68, configName = "WILDERNESS_DUNGEONS_MAGE_BANK", spriteID = -1 },
    }
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.visited == 4 and result.matchedScanned == 4 and result.matches == 4
        and result.pairsFound == 2 and result.pairsReported == 2 and result.counterparts == 0)
    assertIDs({ 68, 1938, 88, 3402 })
    assert(lineFor(68):find("sprite=-1 spriteName=nil", 1, true)
        and lineFor(1938):find("sprite=20903", 1, true)
        and lineFor(68):find("pair=68:1938 variant=base pairState=complete", 1, true)
        and lineFor(1938):find("pair=68:1938 variant=rs3 pairState=complete", 1, true))
    assert(lineFor(88):find("pair=88:3402 variant=base pairState=complete", 1, true)
        and lineFor(3402):find("pair=88:3402 variant=rs3 pairState=complete", 1, true))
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
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matchedScanned == 3 and result.matches == 5 and result.reported == 5
        and result.pairsFound == 2 and result.pairsReported == 2 and result.counterparts == 2)
    assertIDs({ 801, 800, 3000, 3100, 3200 })
    assert(lineFor(800):find("selection=counterpart", 1, true)
        and lineFor(800):find("showOnMiniMap=false", 1, true)
        and lineFor(3000):find("selection=counterpart", 1, true)
        and lineFor(3200):find("pair=3200:nil variant=base pairState=unpaired", 1, true))
    assert(metadataReads.category == 5, "only reported companions may read metadata")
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
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matches == 9 and result.pairsFound == 0 and result.pairsReported == 0
        and result.counterparts == 0)
    assert(lineFor(8):find("pair=8:nil variant=base pairState=ambiguous-name", 1, true)
        and lineFor(10):find("pair=nil:10 variant=rs3 pairState=ambiguous-name", 1, true)
        and lineFor(11):find("pair=11:nil variant=base pairState=ambiguous-name", 1, true)
        and lineFor(12):find("pair=nil:12 variant=rs3 pairState=ambiguous-name", 1, true)
        and lineFor(14):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true)
        and lineFor(15):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true)
        and lineFor(16):find("pair=nil:nil variant=unknown pairState=unpaired", 1, true))
end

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
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matches == 1 and result.pairsFound == 0)
    assertIDs({ 3 })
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
    local result = run(#rows, function(index) return rows[index] end, knownRows)
    assert(result.knownLookups == 2 and result.knownFound == 2 and result.matchedScanned == 1
        and result.matches == 4 and result.pairsFound == 2 and result.pairsReported == 2
        and result.counterparts == 2)
    assertIDs({ 526, 1600, 1700, 536 })
    assert(lineFor(526):find("selection=known-id", 1, true)
        and lineFor(536):find("selection=known-id", 1, true)
        and lineFor(1600):find("selection=counterpart", 1, true)
        and lineFor(1700):find("selection=counterpart", 1, true))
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
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matches == 74 and result.reported == 64 and result.outputLimit == "definitions"
        and result.pairsFound == 2 and result.pairsReported == 2)
    local ids = matchIDs()
    assert(ids[1] == 68 and ids[2] == 1938 and ids[3] == 88 and ids[4] == 3402)
    assert(not lineFor(170), "standalone matches must not displace complete families")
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
    local result = run(#rows, function(index) return rows[index] end, known)
    assert(result.matches == 66 and result.reported == 64 and result.pairsFound == 32
        and result.pairsReported == 31 and result.counterparts == 32
        and result.outputLimit == "definitions")
    assert(lineFor(526) and lineFor(9000) and lineFor(131) and lineFor(4031))
    assert(not lineFor(132) and not lineFor(4032))
end

-- The 8192nd record is inspected; an unseen suffix beyond that boundary is
-- unobserved rather than falsely declared absent. A full scan can confirm it.
do
    local function row(index)
        if index == 8191 then return { id = 9001, configName = "END_BANK", spriteID = -1 } end
        if index == 8192 then return { id = 9002, configName = "END_BANK_RS3", spriteID = -1 } end
        return { id = index + 10000, spriteID = -1 }
    end
    local exact = run(8192, row)
    assert(exact.limit == "none" and exact.matches == 2 and exact.pairsFound == 1
        and exact.pairsReported == 1)
    assertIDs({ 9001, 9002 })

    local partial = run(8193, function(index)
        if index == 8192 then return { id = 9001, configName = "END_BANK", spriteID = -1 } end
        if index == 8193 then return { id = 9002, configName = "END_BANK_RS3", spriteID = -1 } end
        return { id = index + 10000, spriteID = -1 }
    end)
    assert(partial.limit == "definitions" and partial.matches == nil
        and partial.matchedScanned == 1 and partial.pairsFound == 0 and partial.pairsReported == 0)
    assertIDs({ 9001 })
    assert(lineFor(9001):find("pair=9001:nil variant=base pairState=unobserved", 1, true))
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
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matchedScanned == 5 and result.matches == 5
        and result.pairsFound == 1 and result.pairsReported == 1 and result.counterparts == 0)
    assertIDs({ 90, 80, 60, 100, 70 })
    assert(lineFor(90):find("pair=90:80 variant=base pairState=complete", 1, true)
        and lineFor(80):find("pair=90:80 variant=rs3 pairState=complete", 1, true))
    assert(not lineFor(130) and not lineFor(131))
end

-- A repeated version suffix must not reuse one definition in two reported pairs.
do
    local rows = {
        { id = 1, configName = "BANK_MARKER", spriteID = -1 },
        { id = 2, configName = "BANK_MARKER_RS3", spriteID = -1 },
        { id = 3, configName = "BANK_MARKER_RS3_RS3", spriteID = -1 },
    }
    local result = run(#rows, function(index) return rows[index] end)
    assert(result.matches == 3 and result.reported == 3 and result.pairsFound == 1
        and result.pairsReported == 1)
    assertIDs({ 1, 2, 3 })
    assert(lineFor(3):find("pair=nil:nil variant=unknown", 1, true),
        "ambiguous version chains must not manufacture overlapping families")
end

print("world map element inspector tests passed")

package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/poi_definitions_fixture").new()
assert(type(h.Inspector.Run) == "function" and #h.logs == 0)
-- An absent native namespace is not evidence that no matching definitions exist.
do
    h.logs = {}
    local missing = h.Inspector.Run()
    assert(
        missing.visited == 0
            and missing.matchedScanned == 0
            and missing.matches == nil
            and missing.reported == 0
            and missing.limit == "unavailable"
            and missing.outputLimit == "none"
            and missing.pairsFound == 0
            and missing.pairsReported == 0
            and missing.counterparts == 0
    )
    assert(
        #h.logs == 1
            and h.logs[1]:find("matches=unavailable", 1, true)
            and h.logs[1]:find("coordinates=not-exposed", 1, true)
            and h.logs[1]:find("pairsFound=0 pairsReported=0 counterparts=0 pairing=exact-name-_RS3", 1, true)
    )
    config = {}
    h.logs = {}
    local absent = h.Inspector.Run()
    assert(absent.limit == "unavailable" and absent.matches == nil and #h.logs == 1)
    config = nil
end

-- Namespace iteration uses numeric keys, not ipairs or a contiguous numeric array.
-- Matching through either field is independent; two definitions can use one sprite.
do
    local rows = {
        {
            id = 90,
            configName = "Raid\n\r\0marker",
            category = 8,
            spriteID = 22336,
            spriteMouseOverID = 900,
            text = string.rep("Q", 200) .. "\nLEAK",
            subjectText = "hover\nsubject",
            isMultiMapElement = false,
            listable = true,
        },
        { id = 9, configName = "Unknown", spriteID = 22343, spriteMouseOverID = 99999 },
        {
            id = 70,
            configName = "Another raid",
            category = 2,
            spriteID = 22336,
            text = "Second place",
            subjectText = "Raid",
            isMultiMapElement = true,
            listable = false,
        },
        {
            id = 40,
            configName = "Both",
            category = 4,
            spriteID = 22340,
            spriteMouseOverID = 22345,
            text = "Tutorial",
            subjectText = "",
            listable = true,
        },
        {
            id = 5,
            configName = "Hover only",
            category = 3,
            spriteID = 888,
            spriteMouseOverID = 22337,
            text = "Demon",
            subjectText = "Raid",
        },
        { id = 200, configName = "Unmatched", spriteID = 0, spriteMouseOverID = 0 },
    }
    local result = h.run(#rows, function(position) return rows[position] end)
    assert(
        result.visited == 6
            and result.matchedScanned == 4
            and result.matches == 4
            and result.reported == 4
            and result.limit == "none"
            and result.outputLimit == "none"
    )
    h.assertIDs({ 5, 40, 70, 90 })
    assert(
        h.lineFor(5):find('sprite=888 spriteName=nil hover=22337 hoverName="DEMON_RAID_SITE" matched=hover', 1, true)
    )
    assert(
        h.lineFor(40)
            :find('sprite=22340 spriteName="COOKING_TUTOR" hover=22345 hoverName="PRAYER_TUTOR" matched=both', 1, true)
    )
    assert(
        h.lineFor(70):find('spriteName="GOBLIN_RAID_SITE"', 1, true)
            and h.lineFor(90):find('spriteName="GOBLIN_RAID_SITE"', 1, true),
        "a repeated sprite must retain each map-element ID"
    )
    assert(h.lineFor(70):find("multi=true listable=false", 1, true))
    assert(
        h.lineFor(90):find('name="Raid   marker" category=8', 1, true)
            and h.lineFor(90):find("<truncated>", 1, true)
            and not h.lineFor(90):find("LEAK", 1, true),
        "metadata must be line-safe and capped"
    )
    assert(not h.lineFor(9) and not h.lineFor(200), "catalog gaps and unrecognized sprites must be excluded")
    assert(h.logs[#h.logs]:find("coordinates=not-exposed source=config-definitions-only", 1, true))
    assert(
        h.metadataReads.configName == 6 and h.metadataReads.category == 4,
        "name filtering must not copy other metadata for unmatched definitions"
    )
end

-- Byte-limited metadata must not split UTF-8 characters in the copied console dump.
do
    for _, sample in ipairs({
        { string.rep("A", 79) .. "界Z", string.rep("A", 79) },
        { string.rep("A", 78) .. "é界", string.rep("A", 78) .. "é" },
    }) do
        h.run(
            1,
            function()
                return { id = 1, configName = "Unicode", spriteID = 22360, text = sample[1] }
            end
        )
        local line = assert(h.lineFor(1))
        assert(
            utf8.len(line) and line:find('text="' .. sample[2] .. '<truncated>"', 1, true),
            "metadata truncation must preserve complete UTF-8 characters"
        )
    end
end

-- Names are inspected for selection, but other metadata is limited to reported definitions.
do
    local result = h.run(
        70,
        function(index)
            return {
                id = index,
                configName = "Definition " .. index,
                category = index,
                spriteID = 22336,
                spriteMouseOverID = -1,
            }
        end
    )
    assert(
        result.visited == 70
            and result.matchedScanned == 70
            and result.matches == 70
            and result.reported == 64
            and result.limit == "none"
            and result.outputLimit == "definitions"
    )
    local expected = {}
    for elementID = 1, 64 do
        expected[elementID] = elementID
    end
    h.assertIDs(expected)
    assert(not h.lineFor(65) and not h.lineFor(70) and h.metadataReads.category == 64)
    assert(h.logs[#h.logs]:find("matches=70 reported=64 limit=none outputLimit=definitions", 1, true))
end

-- An unordered iterator must not let its first 64 IDs hide a lower late match.
do
    local result = h.run(66, function(index)
        local elementID = index <= 64 and 1000 + index or index - 1
        return { id = elementID, configName = "Candidate", spriteID = 22337 }
    end)
    assert(result.matches == 66 and result.reported == 64)
    local expected = { 64, 65 }
    for elementID = 1001, 1062 do
        expected[#expected + 1] = elementID
    end
    h.assertIDs(expected)
    assert(h.metadataReads.category == 64, "evicted candidates must not read unreported metadata")
end

-- The exact scan boundary is complete; one additional definition makes counts partial,
-- including when the scanned prefix has zero matches.
do
    local exact = h.run(
        8192,
        function(index)
            return { id = 10000 + index, spriteID = index == 8192 and 22336 or -1 }
        end
    )
    assert(
        exact.visited == 8192
            and exact.matchedScanned == 1
            and exact.matches == 1
            and exact.reported == 1
            and exact.limit == "none"
            and exact.outputLimit == "none"
    )
    h.assertIDs({ 18192 })

    local partial = h.run(
        8193,
        function(index)
            return { id = 10000 + index, spriteID = index == 8193 and 22336 or -1 }
        end
    )
    assert(
        partial.visited == 8192
            and partial.matchedScanned == 0
            and partial.matches == nil
            and partial.reported == 0
            and partial.limit == "definitions"
            and partial.outputLimit == "none"
    )
    h.assertIDs({})
    assert(h.logs[#h.logs]:find("matchedScanned=0 matches=unavailable reported=0 limit=definitions", 1, true))

    local empty = h.run(0, function() error("empty namespace must not yield") end)
    assert(
        empty.visited == 0
            and empty.matchedScanned == 0
            and empty.matches == 0
            and empty.limit == "none"
            and h.logs[#h.logs]:find("matches=0", 1, true)
    )
end

-- Known map links bypass artwork filtering and are not double-counted during enumeration.
do
    local rows = {
        {
            id = 1,
            configName = "MiXeD_BaNk_icon",
            spriteID = 99999,
            showOnMiniMap = false,
            minimapIconScale = 16,
        },
        { id = 526, configName = "DUNGEON_ENTRANCE_A", spriteID = -1, showOnMiniMap = true },
        { id = 536, configName = "DUNGEON_ENTRANCE_B", spriteID = 99999 },
        { id = 2, configName = "MAGIC_SHOP_ICON", spriteID = -1, showOnMiniMap = true },
        { id = 3, configName = "GENERAL_STORE_ICON", spriteID = 99999 },
        { id = 4, configName = "OTHER_ICON", spriteID = -1, text = "Bank" },
    }
    local knownRows = { [526] = rows[2], [536] = rows[3] }
    local result = h.run(#rows, function(index) return rows[index] end, knownRows)
    assert(
        result.matches == 5
            and result.matchedScanned == 5
            and result.knownFound == 2
            and result.knownLookups == 2
            and result.knownMissing == "none"
    )
    h.assertIDs({ 526, 536, 1, 2, 3 })
    assert(h.lineFor(526):find("selection=known-id apiID=526 showOnMiniMap=true", 1, true))
    assert(
        h.lineFor(1):find("matched=none", 1, true)
            and h.lineFor(1):find("selection=name:bank apiID=1 showOnMiniMap=false minimapIconScale=16", 1, true)
    )
    assert(h.lineFor(2):find("selection=name:shop", 1, true) and h.lineFor(3):find("selection=name:store", 1, true))
    assert(
        h.lineFor(536):find("showOnMiniMap=nil minimapIconScale=nil", 1, true)
            and h.logs[#h.logs]:find("visibility=unclassified", 1, true),
        "missing or ambiguous visibility getters must not classify a marker's rendering scope"
    )
    assert(not h.lineFor(4), "name probing must inspect config names, not infer names from display text")
end

-- A crowded report reserves its first slots for known links, then name-selected definitions.
do
    local knownRows = {
        [526] = { id = 526, configName = "DUNGEON_A", spriteID = -1 },
        [536] = { id = 536, configName = "DUNGEON_B", spriteID = -1 },
    }
    local result = h.run(71, function(index)
        if index == 1 then return { id = 1, configName = "Other", spriteID = 22360 } end
        local elementID = 10000 + 72 - index
        return { id = elementID, configName = "bank_" .. elementID, spriteID = 99999 }
    end, knownRows)
    assert(result.matches == 73 and result.reported == 64 and result.outputLimit == "definitions")
    local expected = { 526, 536 }
    for elementID = 10001, 10062 do
        expected[#expected + 1] = elementID
    end
    h.assertIDs(expected)
    assert(not h.lineFor(1), "sprite-only matches must not crowd out targeted name matches")

    local partial = h.run(8193, function(index)
        return { id = 10000 + index, spriteID = -1 }
    end, knownRows)
    assert(
        partial.limit == "definitions"
            and partial.matches == nil
            and partial.matchedScanned == 0
            and partial.knownFound == 2
            and partial.reported == 2
    )
    h.assertIDs({ 526, 536 })
    local missing = h.run(0, function() error("empty iterator") end)
    assert(
        missing.matches == 0
            and missing.knownFound == 0
            and missing.knownMissing == "526,536"
            and h.logs[#h.logs]:find("knownMissing=526,536", 1, true),
        "failed fixed-ID lookups must be explicit, not fabricated definitions"
    )
end

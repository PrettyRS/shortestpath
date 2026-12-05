local Fixture = {}
function Fixture.new()
    local host =
        { log = true, ui = true, id = true, Event = true, var = true, Mouse = true, Player = true, config = true }
    local h = setmetatable({}, {
        __index = _G,
        __newindex = function(t, k, v)
            if host[k] then
                rawset(_G, k, v)
            else
                rawset(t, k, v)
            end
        end,
    })
    h.logs = {}
    log = function(line)
        assert(
            type(line) == "string" and #line <= 1024 and not line:find("[%c]"),
            "each console observation must be bounded and line-safe"
        )
        h.logs[#h.logs + 1] = line
    end

    -- A definition lookup must not need a visible map or any of the UI/gameplay APIs.
    ui, id, Event, var, Mouse, Player = nil, nil, nil, nil, nil, nil
    config = nil
    h.Inspector = require("src/world_map_element_inspector")

    h.allowed = {
        id = true,
        configName = true,
        category = true,
        spriteID = true,
        spriteMouseOverID = true,
        text = true,
        subjectText = true,
        isMultiMapElement = true,
        listable = true,
        showOnMiniMap = true,
        minimapIconScale = true,
    }
    h.metadataReads = nil
    function h.proxy(row)
        return setmetatable({}, {
            __index = function(_, field)
                assert(h.allowed[field], "undocumented MapElement property: " .. tostring(field))
                if field ~= "spriteID" and field ~= "spriteMouseOverID" then
                    h.metadataReads[field] = (h.metadataReads[field] or 0) + 1
                end
                return row[field]
            end,
        })
    end
    function h.definitions(length, rowAt, knownRows)
        local rows, byID = {}, {}
        for index = 1, length do
            local row = rowAt(index)
            rows[index], byID[row.id] = row, row
        end
        return setmetatable({
            FromID = function(elementID)
                local row = knownRows and knownRows[elementID] or byID[elementID]
                return row and h.proxy(row)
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
                    return row.id, h.proxy(row)
                end
            end,
        })
    end
    function h.run(length, rowAt, knownRows)
        h.logs, h.metadataReads = {}, {}
        config = { MapElement = h.definitions(length, rowAt, knownRows) }
        local result = h.Inspector.Run()
        config = nil
        for field, value in pairs(result) do
            assert(
                type(value) == "number" or type(value) == "string",
                "summary must not retain native config proxies: " .. field
            )
        end
        assert(h.logs[#h.logs]:find("poi-definition-summary ", 1, true))
        return result
    end
    function h.lineFor(elementID)
        for _, line in ipairs(h.logs) do
            if line:find("poi-definition-match element=" .. elementID .. " ", 1, true) then
                return line
            end
        end
    end
    function h.matchIDs()
        local ids = {}
        for _, line in ipairs(h.logs) do
            local elementID = line:match("poi%-definition%-match element=(%d+) ")
            if elementID then ids[#ids + 1] = tonumber(elementID) end
        end
        return ids
    end
    function h.assertIDs(expected)
        local actual = h.matchIDs()
        assert(#actual == #expected, "unexpected number of reported definitions")
        for index, value in ipairs(expected) do
            assert(
                actual[index] == value,
                "definitions must prioritize known pairs, complete pairs, RS3 singles, names, then sprites"
            )
        end
    end

    return h
end
return Fixture

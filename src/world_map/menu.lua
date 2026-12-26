local WorldMapMenu = {}
WorldMapMenu.__index = WorldMapMenu

local EVENT_ID = "shortestpath_world_map_clear_route"
local CLEAR_LABEL = "Clear Shortest Path route"

local function textMatches(value, expected)
    if type(value) ~= "string" then return false end
    local plainText = value:gsub("<.->", ""):match("^%s*(.-)%s*$")
    return plainText:lower() == expected
end

local function entryMatches(entry, expected)
    return textMatches(entry.overrideText, expected)
        or textMatches(entry.fullText, expected)
        or textMatches(entry.verbText, expected)
end

function WorldMapMenu:_Ready(event)
    if self.destroyed then return end
    local menu = event.miniMenu
    local worldMapEntry = false
    for _, entry in ipairs(menu.entries) do
        if entryMatches(entry, "clear shortest path route") then return end
        if entryMatches(entry, "world map") then worldMapEntry = true end
    end
    if not worldMapEntry or not self.hasRoute() then return end

    local insertionIndex = menu.entryCount >= 2 and 2 or 1
    menu:Add(CLEAR_LABEL, function()
        if not self.destroyed and self.hasRoute() then self.onClear() end
    end)

    -- Add's position varies by client and menu fixture; locate the new entry
    -- before moving it without disturbing any other entries' relative order.
    for index, entry in ipairs(menu.entries) do
        if entryMatches(entry, "clear shortest path route") then
            while index > insertionIndex do
                menu:Swap(index, index - 1)
                index = index - 1
            end
            while index < insertionIndex do
                menu:Swap(index, index + 1)
                index = index + 1
            end
            return
        end
    end
end

function WorldMapMenu.new(onClear, hasRoute)
    local self = setmetatable({ onClear = onClear, hasRoute = hasRoute }, WorldMapMenu)
    Event.MiniMenuReady.Subscribe(EVENT_ID, function(event) self:_Ready(event) end)
    return self
end

function WorldMapMenu:Destroy()
    if self.destroyed then return end
    self.destroyed = true
    Event.MiniMenuReady.Unsubscribe(EVENT_ID)
end

return WorldMapMenu

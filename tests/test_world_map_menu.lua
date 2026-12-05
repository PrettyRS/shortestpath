package.path = "./?.lua;./?/init.lua;" .. package.path

local listener
local unsubscribeCount = 0
local subscriptionID
Event = {
    MiniMenuReady = {
        Subscribe = function(id, callback)
            assert(listener == nil, "previous listener must be removed")
            subscriptionID, listener = id, callback
        end,
        Unsubscribe = function(id)
            assert(id == subscriptionID, "must unsubscribe only its own event slot")
            unsubscribeCount = unsubscribeCount + 1
            listener = nil
        end,
    },
}

local WorldMapMenu = require("src/world_map_menu")
local clearLabel = "Clear Shortest Path route"
local function entryText(entry)
    return entry.overrideText or entry.fullText or entry.verbText
end

local function menuWith(entries, insertion, addedField, rebuild)
    local menu = { entries = entries, entryCount = #entries, added = 0, swaps = 0 }
    function menu:Add(label, callback)
        assert(label == clearLabel, "only the requested action may be added")
        self.added = self.added + 1
        local item = { action = callback, [addedField or "overrideText"] = label }
        local index = insertion == "prepend" and 1 or #self.entries + 1
        table.insert(self.entries, index, item)
        if rebuild then self.entries = { table.unpack(self.entries) } end
        self.entryCount = #self.entries
    end
    function menu:Swap(left, right)
        assert(self.entries[left] and self.entries[right], "swaps must stay in bounds")
        self.swaps = self.swaps + 1
        self.entries[left], self.entries[right] = self.entries[right], self.entries[left]
    end
    return menu
end

local function count(menu, label)
    local total, result = 0, nil
    for index, entry in ipairs(menu.entries) do
        if entryText(entry) == label then
            total = total + 1
            result = index
        end
    end
    return total, result
end

local active, clears = true, 0
local function start()
    return WorldMapMenu.new(function()
        clears = clears + 1
        active = false
    end, function() return active end)
end
local function ready(menu)
    assert(listener, "menu-ready subscriber is present")
    listener({ miniMenu = menu })
end
local function finish(instance)
    local previous = unsubscribeCount
    instance:Destroy()
    instance:Destroy()
    assert(unsubscribeCount == previous + 1 and listener == nil, "Destroy must unsubscribe exactly once")
end

local instance = start()
assert(
    type(subscriptionID) == "string" and subscriptionID:find("shortestpath", 1, true),
    "subscription has a shortestpath-owned ID"
)
local empty = menuWith({}, "append")
ready(empty)
assert(empty.added == 0 and empty.entryCount == 0, "empty menus receive no custom action")
for _, unrelated in ipairs({
    { overrideText = "Open World Map" },
    { fullText = "World Mapper" },
    { verbText = "World Map settings" },
    { fullText = "<col=FFFFFF>World Map</col> entries" },
}) do
    local menu = menuWith({ { fullText = "Cancel" }, unrelated }, "append")
    ready(menu)
    assert(menu.added == 0 and menu.swaps == 0, "unrelated labels remain untouched")
end
active = false
local noRoute = menuWith({ { fullText = "Cancel" }, { fullText = "World Map" } }, "append")
ready(noRoute)
assert(noRoute.added == 0, "inactive routes have no clear action")
finish(instance)

for _, field in ipairs({ "overrideText", "fullText", "verbText" }) do
    for _, insertion in ipairs({ "append", "prepend" }) do
        active = true
        local owner = start()
        local cancel = { fullText = "Cancel" }
        local native = { [field] = " \t<col=ffcb00> wOrLd mAp </col> \n" }
        local menu = menuWith({ cancel, native }, insertion, field, true)
        ready(menu)
        local found, position = count(menu, clearLabel)
        assert(found == 1 and position == 2, field .. " / " .. insertion .. ": clear is above Cancel")
        assert(
            menu.entries[1] == cancel and menu.entries[#menu.entries] == native,
            "native default and Cancel retain their positions"
        )
        ready(menu)
        assert(
            menu.added == 1 and count(menu, clearLabel) == 1,
            "reprocessing the same menu does not duplicate its action"
        )
        menu.entries[position].action()
        assert(not active, "action clears the active route")
        local cleared = clears
        menu.entries[position].action()
        assert(clears == cleared, "stale action cannot clear a route twice")
        finish(owner)
    end
end

for _, insertion in ipairs({ "append", "prepend" }) do
    active = true
    local owner = start()
    local native = { verbText = "WORLD MAP" }
    local menu = menuWith({ native }, insertion)
    ready(menu)
    assert(
        menu.added == 1 and menu.entries[1].overrideText == clearLabel and menu.entries[2] == native,
        "one native action remains the left-click default with clear at index 1"
    )
    finish(owner)
end

for _, insertion in ipairs({ "append", "prepend" }) do
    active = true
    local owner = start()
    local cancel = { fullText = "Cancel" }
    local tileClear = { overrideText = "Clear Visible Tilemarkers" }
    local tilePreset = { overrideText = "New Preset from Visible Markers" }
    local tileImport = { overrideText = "Import Tilemarkers Preset" }
    local mapSettings = { fullText = "Open map settings" }
    local mapButton = { fullText = "World Map" }
    local mapDuplicate = { verbText = "<col=aaaaaa> World Map </col>" }
    local menu = menuWith(
        { cancel, tileClear, tilePreset, tileImport, mapSettings, mapButton, mapDuplicate },
        insertion,
        "overrideText",
        true
    )
    ready(menu)
    local found, position = count(menu, clearLabel)
    assert(found == 1 and position == 2 and menu.added == 1, "multiple World Map entries still add one clear action")
    for index, original in ipairs({
        cancel,
        tileClear,
        tilePreset,
        tileImport,
        mapSettings,
        mapButton,
        mapDuplicate,
    }) do
        local finalIndex = index == 1 and 1 or index + 1
        assert(menu.entries[finalIndex] == original, "native and tilemarkers entries retain relative order")
    end
    assert(menu.entries[#menu.entries] == mapDuplicate, "the native left-click action remains highest priority")
    ready(menu)
    assert(menu.added == 1, "repeated ready event keeps one custom action")
    finish(owner)
end

active = true
local owner = start()
local menu = menuWith({ { fullText = "Cancel" }, { fullText = "World Map" } }, "append")
local staleReady = listener
ready(menu)
local oldAction = menu.entries[2].action
owner:Destroy()
local previous = unsubscribeCount
owner:Destroy()
assert(unsubscribeCount == previous, "repeated destruction does not unsubscribe twice")
oldAction()
staleReady({ miniMenu = menuWith({ { fullText = "World Map" } }, "append") })
assert(active and menu.added == 1, "callbacks retained after destruction are inert")
assert(clears == 6, "only six user selections cleared a route")

print("world map menu tests passed")

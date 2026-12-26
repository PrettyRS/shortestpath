package.path = "./?.lua;./?/init.lua;" .. package.path
local h = require("tests/world_map/world_map_fixture").new()
require("tests/world_map/world_map_actions").new(h)
h.Open(1436, 507)
do
    local destination = { x = 3210, z = 3400, level = 0 }
    local route = {}
    for x = 3200, 3210 do
        route[#route + 1] = { x = x, z = 3400, level = 0 }
    end
    h.plugin:SetPath(destination, route, nil, 1)
    local overlayCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
    local marker = overlayCanvas.items[#overlayCanvas.items]
    assert(
        marker.kind == "sprite"
            and marker.spriteID == 21039
            and math.abs(h.viewport.xyGlobal.x + marker.x + marker.width / 2 - h.plugin.projection.pinX - 30) <= 0.5,
        "the requested destination sprite must share the native map's targeting projection"
    )
    assert(
        overlayCanvas.items[1].kind == "triangle",
        "the active walking route must appear beneath the destination sprite"
    )
    local clears = overlayCanvas.clears
    Event.Logic.Fire()
    assert(overlayCanvas.clears == clears, "stable map frames must retain their canvas draw commands")
    h.playerAvailable = false
    Event.Logic.Fire()
    assert(overlayCanvas.hidden, "logout must not leave the map overlay visible")
    h.playerAvailable = true
    Event.Logic.Fire()
    assert(not overlayCanvas.hidden, "a verified logged-in map must regain the active overlay")
    h.viewport.visibleGlobal = false
    Event.Logic.Fire()
    assert(overlayCanvas.destroyed, "closing the map must remove its owned canvas")
    h.viewport.visibleGlobal = true
    Event.Logic.Fire()
    local reopenedCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
    assert(
        reopenedCanvas ~= overlayCanvas and not reopenedCanvas.hidden,
        "reopening the map must reconstruct the active route and destination sprite"
    )
    local reusedCategory, reusedDynamic = h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID
    local reusedKey = reusedCategory .. ":" .. reusedDynamic
    local foreign = h.component({ type = ui.ComponentType.SPRITE })
    h.viewport.widgets[reusedKey] = foreign
    Event.Logic.Fire()
    local reconstructedCanvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
    assert(
        h.viewport.widgets[reusedKey] == foreign
            and reconstructedCanvas ~= reopenedCanvas
            and reconstructedCanvas.items[#reconstructedCanvas.items].spriteID == 21039,
        "a reused native child ID must not replace the live route or destroy a foreign sprite"
    )
    h.expectTarget(1492, 532, 3210, 3400)
    local categoryID, dynamicID = h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID
    h.plugin:SetPath(nil)
    assert(
        reconstructedCanvas.destroyed and not h.viewport:GetChild(categoryID, dynamicID),
        "clearing the route must remove the map drawables immediately"
    )
    h.plugin:SetPath(destination, route, nil, 1)
end

do
    local previousPlayer = var.VarClient.WORLDMAP_PLAYER_COORD.value
    local previousZoom = var.VarClient.WORLDMAP_ZOOM.value
    local destination, route = h.plugin.overlay.destination, h.plugin.overlay.route
    var.VarClient.WORLDMAP_ZOOM.value = 75
    for _, case in ipairs({
        { 4000, 3311, 4164, 3311, 3460, 1519, 4000, 3311 },
        { 3460, 1519, 4091, 3322, 3387, 1530, 4164, 3311 },
        { 4164, 3311, 4091, 3322, 3387, 1530, 4164, 3311 },
    }) do
        var.VarClient.WORLDMAP_PLAYER_COORD.value = { x = case[1], z = case[2], level = 0 }
        Event.Logic.Fire()
        local x = h.plugin.projection.pinX + (case[3] - case[7]) * 3
        local y = h.plugin.projection.pinY - (case[4] - case[8]) * 3
        h.hoverAt(x, y)
        local entry = h.request(1).entries[1]
        assert(
            entry.label == ("Set Shortest Path destination (%d, %d)"):format(case[3], case[4])
                and entry.args[2].x == case[5]
                and entry.args[2].z == case[6],
            "map picks must use source coordinates whether the player is on the mainland or in Havenhythe"
        )
        h.selectEntry(entry)
        assert(
            h.selected[#h.selected].x == case[5] and h.selected[#h.selected].z == case[6],
            "the destination callback must receive source coordinates"
        )
        h.plugin:SetPath(entry.args[2])
        local canvas = assert(h.viewport:GetChild(h.plugin.overlay.categoryID, h.plugin.overlay.dynamicID))
        local marker = canvas.items[#canvas.items]
        assert(
            marker.kind == "sprite"
                and math.abs(h.viewport.xyGlobal.x + marker.x + marker.width / 2 - x) <= 0.5
                and math.abs(h.viewport.xyGlobal.y + marker.y + marker.height / 2 - y) <= 0.5,
            "a picked Havenhythe tile must be marked at the exact clicked location"
        )
    end
    var.VarClient.WORLDMAP_PLAYER_COORD.value = previousPlayer
    var.VarClient.WORLDMAP_ZOOM.value = previousZoom
    h.plugin:SetPath(destination, route)
    Event.Logic.Fire()
end

print("overlay_integration passed")

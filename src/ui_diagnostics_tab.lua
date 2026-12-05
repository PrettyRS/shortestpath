local WorldMapDiagnosticFilters = require("src/world_map_diagnostic_filters")

local Diagnostics = {}

function Diagnostics.Build(page, callbacks, statusText)
    page:AddTitle("Diagnostics")
    page:AddSimpleButton("Inspect world map", function()
        callbacks.onInspectWorldMapMenu()
    end)
    local inspectionText = page:AddText(statusText)
    page:AddSimpleButton("Measure map targeting", function()
        local callback = callbacks.onMeasureMapTargeting
        if callback then callback() end
    end)
    page:AddText(
        "Arm measurement before selecting a map destination. Then close the map and walk to the tile "
            .. "you intended, not the route endpoint. Stand there and press Ctrl+Shift+F8 to log the difference. "
            .. "The sample survives route clearing; another diagnostic cancels measurement."
    )
    page:AddSimpleButton("Find POI sprites", function()
        local callback = callbacks.onFindPOISprites
        if callback then callback() end
    end)
    page:AddText(
        "Open the map, let it settle, then press Ctrl+Shift+F8 to query supplied sprite IDs directly, "
            .. "even when unchanged."
    )
    page:AddText(
        "Press again after panning or zooming. No toggling or flashing needed; "
            .. "map and outside-map matches are reported separately."
    )
    page:AddSimpleButton("Find POI definitions", function()
        local callback = callbacks.onFindPOIDefinitions
        if callback then callback() end
    end)
    page:AddText(
        "Queries map-element configs immediately; the map need not be open. Includes IDs 526/536, "
            .. "bank/shop/store names, and supplied sprite matches."
    )
    page:AddText(
        "Exact base/_RS3 name pairs are reported together ahead of standalone matches; "
            .. "names containing WORKSHOP or a QUEST token are excluded unless explicitly known IDs."
    )
    page:AddText("Visibility fields are raw; definitions do not identify rendered world-map pins or coordinates.")
    page:AddSimpleButton("Track flashing POIs", function()
        local callback = callbacks.onTrackFlashingPOIs
        if callback then callback() end
    end)
    page:AddText("Arm tracking, open the map, and let it settle. First Ctrl+Shift+F8 captures the POI baseline.")
    page:AddText(
        "Toggle one POI type, then pan. Sampling stops after 15 seconds; "
            .. "press Ctrl+Shift+F8 again to finish early."
    )
    page:AddText("Map-area changes are logged; player pin and outside-map changes are summarized separately.")
    page:AddText(
        "Snapshot filters affect captures, not targeting measurements or explicit POI queries/tracking; "
            .. "BEGIN/END headers are always retained."
    )
    local toggles = {}
    for _, filter in ipairs(WorldMapDiagnosticFilters) do
        local enabled = filter.default
        if callbacks.getMapDiagnosticFilter then
            enabled = callbacks.getMapDiagnosticFilter(filter.key) == true
        end
        toggles[filter.key] = page:AddCheckboxButton({
            { text = filter.label, value = filter.key, selected = enabled, tooltip = filter.tooltip },
        }, {
            onChange = function(_, values)
                local callback = callbacks.onMapDiagnosticFilterChanged
                if callback then callback(filter.key, #values > 0) end
            end,
        })
    end
    return { statusText = inspectionText, filterToggles = toggles }
end

return Diagnostics

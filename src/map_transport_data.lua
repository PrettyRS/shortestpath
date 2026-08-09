local MapTransportData = {}

MapTransportData.modules = {
    "data/generated/map_transports",
    "data/curated/physical_links",
}

function MapTransportData.Load(loader)
    loader = loader or require
    local combined = {}
    for _, moduleName in ipairs(MapTransportData.modules) do
        local loaded, rows = pcall(loader, moduleName)
        if loaded and type(rows) == "table" then
            for _, row in ipairs(rows) do
                combined[#combined + 1] = row
            end
        end
    end
    return combined
end

return MapTransportData

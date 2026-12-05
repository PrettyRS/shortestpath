local Probe = {}
Probe.PREFIX = "[ShortestPath map inspect] "

function Probe.Emit(format, ...)
    log(Probe.PREFIX .. string.format(format, ...))
end

function Probe.ComponentKey(component)
    return string.format(
        "%d:%d:%d:%d",
        component.interfaceID,
        component.staticID,
        component.categoryID,
        component.dynamicID
    )
end

local COLLECTION_TYPES = { "LAYER", "PANEL", "GRID", "PAGED_LAYER", "PAGED_CAROUSEL", "GROUP_BOX" }
local collections
function Probe.IsCollection(kind)
    if not collections then
        collections = {}
        for _, name in ipairs(COLLECTION_TYPES) do
            local componentType = ui.ComponentType[name]
            if componentType ~= nil then collections[componentType] = true end
        end
    end
    return collections[kind] == true
end

function Probe.MapOpen()
    local viewport = ui.Interfaces:GetComponent(id.Component.WORLDMAP_V2__GAME_WORLD)
    return viewport ~= nil and viewport.visibleGlobal and viewport.width > 0 and viewport.height > 0
end

return Probe

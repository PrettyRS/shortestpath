local RoutefinderUI = require("src/ui")
local Breadcrumb = require("src/breadcrumb")
local DestinationHint = require("src/destination_hint")
local ItemTeleports = require("src/transports/item_teleports")
local WorldMap = require("src/world_map")
local WorldMapMenu = require("src/world_map_menu")
local WorldMapInspector = require("src/world_map_inspector")
local Settings = require("src/runtime/settings")
local Debug = require("src/runtime/route_debug")
local PlayerSpace = require("src/runtime/player_space")
local Availability = require("src/runtime/availability")
local Presentation = require("src/runtime/route_presentation")
local NativeRoute = require("src/runtime/native_route")
local ApiRoute = require("src/runtime/api_route")
local PublicEvents = require("src/runtime/public_events")
local Events = require("src/runtime/events")
local Navigation = require("src/navigation")

local app = {}
app.settings = Settings.new()
app.navigation = Navigation.new(app.settings)
app.debug = Debug.new()
app.space = PlayerSpace.new()
app.availability = Availability.new(function()
    if app.ui then app.ui:RefreshItemTeleportSettings() end
end)
app.publicEvents = PublicEvents.new()
app.ui = RoutefinderUI.new(Settings.Callbacks(app))
app.worldMap = WorldMap.new(function(coordinate)
    app.menuInspector:RecordDestination(coordinate)
    app.native:Find(coordinate)
end)
app.worldMapMenu = WorldMapMenu.new(
    function() app.native:Clear() end,
    function() return app.native:HasDestination() end
)
app.menuInspector = WorldMapInspector.new(
    function(index)
        app.ui:SetMenuInspectionStatus(
            string.format(
                "Captured map state #%d. Keep the map open; Ctrl+Shift+F8 captures again. Copy the console log.",
                index
            )
        )
    end,
    function()
        app.ui:SetMenuInspectionStatus("Map inspection stopped. Click Inspect world map to start another session.")
    end,
    function(includeStatus, includeTrace)
        return app.worldMap:GetDiagnostic(includeStatus, includeTrace)
    end,
    function(key)
        return app.settings.values[key]
    end
)

local function updateCalculationIndicator()
    if app.ui then
        app.ui:SetPathCalculationActive(
            (app.native and app.native:IsCalculating()) or (app.api and app.api:IsCalculating()) or false
        )
    end
end

local function updateItemProgress(physical)
    Events.UpdateProgress(app, physical)
end

app.presentation = Presentation.new(app.space)
app.native = NativeRoute.new({
    ui = app.ui,
    worldMap = app.worldMap,
    space = app.space,
    settings = app.settings,
    availability = app.availability,
    debug = app.debug,
    onSearchStateChanged = updateCalculationIndicator,
    updateItemProgress = updateItemProgress,
})
app.api = ApiRoute.new({
    ui = app.ui,
    space = app.space,
    settings = app.settings,
    availability = app.availability,
    debug = app.debug,
    events = app.publicEvents,
    onSearchStateChanged = updateCalculationIndicator,
    updateItemProgress = updateItemProgress,
    hasNativeDestination = function() return app.native:HasDestination() end,
})

local ShortestPath = {
    Events = app.publicEvents.Events,
    Collision = app.navigation.Collision,
    Search = app.navigation.Search,
}
function ShortestPath.Start(startCoordinate, targetCoordinate, options)
    return app.api:Start(startCoordinate, targetCoordinate, options, false)
end
function ShortestPath.StartFromPlayer(targetCoordinate, options)
    return app.api:StartFromPlayer(targetCoordinate, options)
end
function ShortestPath.ClearPath() app.api:Clear() end

function PluginDependencyUpdate(info)
    app.debug:OnDependencyUpdate(info)
end

Events.Subscribe(app)

function PluginShutdown()
    app.navigation:Shutdown()
    ItemTeleports.ClearCachedContainerIDs()
    DestinationHint.Clear()
    Events.Unsubscribe()
    app.worldMapMenu:Destroy()
    app.worldMap:Destroy()
    app.menuInspector:Destroy()
    app.api:Shutdown()
    app.availability.items:Shutdown()
    app.native:Shutdown()
    app.space:Reset()
    app.publicEvents:Clear()
    Breadcrumb.Reset()
    app.ui:Destroy()
end

return ShortestPath

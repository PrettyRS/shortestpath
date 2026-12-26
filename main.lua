local RoutefinderUI = require("src/ui/controller")
local Breadcrumb = require("src/ui/breadcrumb")
local DestinationHint = require("src/ui/destination_hint")
local ItemTeleports = require("src/transports/item_teleports")
local TransportRequirements = require("src/transports/requirements")
local Collision = require("src/collision/grid")
local WorldMap = require("src/world_map/controller")
local WorldMapMenu = require("src/world_map/menu")
local Settings = require("src/settings/preferences")
local Debug = require("src/routing/debug")
local PlayerSpace = require("src/player/space")
local Availability = require("src/player/availability")
local Presentation = require("src/ui/route_presentation")
local NativeRoute = require("src/routing/native_route")
local ApiRoute = require("src/api/route")
local PublicEvents = require("src/api/events")
local Events = require("src/client_events")
local Navigation = require("src/api/navigation")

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
    app.native:Find(coordinate)
end)
app.worldMapMenu = WorldMapMenu.new(
    function() app.native:Clear() end,
    function() return app.native:HasDestination() end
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
    TransportRequirements.ClearCaches()
    Collision.ClearCache()
    DestinationHint.Clear()
    Events.Unsubscribe()
    app.worldMapMenu:Destroy()
    app.worldMap:Destroy()
    app.api:Shutdown()
    app.availability.items:Shutdown()
    app.native:Shutdown()
    app.space:Reset()
    app.publicEvents:Clear()
    Breadcrumb.Reset()
    app.ui:Destroy()
end

return ShortestPath

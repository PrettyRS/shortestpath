local Breadcrumb = require("src/ui/breadcrumb")
local DestinationHint = require("src/ui/destination_hint")
local PlayerSpace = require("src/player/space")
local Availability = require("src/player/availability")
local Events = {}

function Events.UpdateProgress(app, physical)
    app.native:UpdateItemProgress(physical)
    app.api:UpdateItemProgress(physical)
end

local function applyItemAvailability(app)
    local items = app.availability.items
    items:Refresh(false, app.settings.values.useItemTeleports)
    if items.applied == items.available then return end
    if Availability.Same(items.applied, items.available) then
        items:MarkApplied()
        return
    end
    local physical = app.space:PhysicalCoordinate()
    Events.UpdateProgress(app, physical)
    local lost, added = {}, false
    for key in pairs(items.applied) do
        if not items.available[key] then lost[key] = true end
    end
    for key in pairs(items.available) do
        if not items.applied[key] then added = true end
    end
    if not physical and PlayerSpace.PlayerEntity() then
        app.ui:ClearLodestoneInstruction()
        if app.api:ItemsNeedRefresh(added, lost, false) and app.api.request.fromPlayer then
            app.api:Refresh()
        end
        return
    end
    items:MarkApplied()
    if app.native:ItemsNeedReplan(added, lost) then
        app.native:Begin(false, "available teleport items changed")
    end
    if app.api:ItemsNeedRefresh(added, lost, true) then app.api:Refresh() end
end

function Events.Subscribe(app)
    Event.SettingsLayerReady.Subscribe("routefinder_mount_settings", function(event)
        app.availability:UpdateCharacter()
        app.ui:MountSettings(event.component)
    end)
    Event.InventoryAdded.Subscribe(
        "routefinder_item_inventory_added",
        function(event)
            app.availability.items:OnInventoryEvent(event)
        end
    )
    Event.InventoryUpdated.Subscribe(
        "routefinder_item_inventory_updated",
        function(event)
            app.availability.items:OnInventoryEvent(event)
        end
    )
    Event.InventoryRemoved.Subscribe(
        "routefinder_item_inventory_removed",
        function(event)
            app.availability.items:OnInventoryEvent(event)
        end
    )
    Event.Logic.Subscribe("routefinder_advance_route", function(logicEvent)
        app.ui:AdvanceLogicTick(logicEvent)
        app.native:UpdateLifecycle()
        local characterChanged = app.availability:UpdateCharacter()
        applyItemAvailability(app)
        if app.native:HasDestination() then
            local lodestonesChanged, orthenChanged, spellsChanged, linkChanged = app.availability:PollLive()
            if characterChanged or lodestonesChanged or orthenChanged or spellsChanged or linkChanged then
                app.native:Begin(
                    false,
                    string.format(
                        "live transport state changed: character=%s lodestones=%s"
                            .. " orthen=%s spells=%s linkRequirements=%s",
                        tostring(characterChanged),
                        tostring(lodestonesChanged),
                        tostring(orthenChanged),
                        tostring(spellsChanged),
                        tostring(linkChanged)
                    )
                )
            end
        end
        app.native:Advance()
        app.api:Advance()
        if app.native:HasDestination() then app.native:PushPath() end
    end)
    Event.ServerLogic.Subscribe("routefinder_update_route", function()
        if app.native:HasDestination() or app.api:IsActive() then
            app.availability.items:MarkDirty()
        end
        app.availability:UpdateCharacter()
        local player = PlayerSpace.PlayerEntity()
        if not player then
            app.ui:ClearPlayerPosition()
            app.ui:ClearLodestoneInstruction()
            app.ui:ClearPlayerMessage()
            DestinationHint.Clear()
            app.worldMap:SetPath(nil)
            return
        end
        local physical, mappingReady = app.space:ToSource(player.coordGrid)
        if not mappingReady then
            DestinationHint.Clear()
            app.ui:ClearLodestoneInstruction()
            return
        end
        Events.UpdateProgress(app, physical)
        app.ui:SetPlayerPosition(physical)
        app.native:UpdateHint(player, physical)
        app.api:CheckArrival(physical)
        if not app.native:HasDestination() then
            app.api:UpdateInstruction(player, physical)
            return
        end
        app.native:OnServerTick(player, physical)
    end)
    if Event.RegionCreated then
        Event.RegionCreated.Subscribe(
            "routefinder_reset_region_space",
            function()
                app.space:Reset()
            end
        )
    end
    if Event.WorldCreated then
        Event.WorldCreated.Subscribe(
            "routefinder_reset_world_space",
            function()
                app.space:Reset()
            end
        )
    end
    Event.Draw.Subscribe("routefinder_draw_breadcrumbs", function(drawEvent)
        Breadcrumb.BeginFrame(drawEvent and drawEvent.timeDeltaSecs)
        local nodes, cursor, exact = app.native:DrawState()
        app.presentation:Draw(nodes, cursor, exact)
        local apiNodes, options = app.api:PathState()
        if apiNodes then app.presentation:Draw(apiNodes, nil, nil, options) end
    end)
end

function Events.Unsubscribe()
    Event.SettingsLayerReady.Unsubscribe("routefinder_mount_settings")
    Event.Logic.Unsubscribe("routefinder_advance_route")
    Event.ServerLogic.Unsubscribe("routefinder_update_route")
    if Event.RegionCreated then Event.RegionCreated.Unsubscribe("routefinder_reset_region_space") end
    if Event.WorldCreated then Event.WorldCreated.Unsubscribe("routefinder_reset_world_space") end
    Event.Draw.Unsubscribe("routefinder_draw_breadcrumbs")
    Event.InventoryAdded.Unsubscribe("routefinder_item_inventory_added")
    Event.InventoryUpdated.Unsubscribe("routefinder_item_inventory_updated")
    Event.InventoryRemoved.Unsubscribe("routefinder_item_inventory_removed")
end

return Events

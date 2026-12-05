local Inspector = {}
Inspector.__index = Inspector

local Snapshot = require("src/world_map_snapshot")
local Sessions = require("src/world_map_poi_sessions")
local POIDefinitions = require("src/world_map_element_inspector")
local Measurement = require("src/world_map_target_measurement")

local MENU_EVENT_ID = "shortestpath_inspect_world_map_menu"
local KEY_EVENT_ID = "shortestpath_inspect_world_map_key"
local LIFECYCLE_EVENT_ID = "shortestpath_inspect_world_map_lifecycle"
local CAPTURE_MODIFIERS = ModifierKey.CONTROL | ModifierKey.SHIFT

local function stopMode(self, reason)
    local mode = self.mode
    if mode and mode.Stop then mode:Stop(reason) end
    self.mode = nil
end

function Inspector.new(onCaptured, onStopped, getSelectorDiagnostic, getFilter)
    local self = setmetatable({
        onCaptured = onCaptured,
        onStopped = onStopped,
        getSelectorDiagnostic = getSelectorDiagnostic,
        getFilter = getFilter,
    }, Inspector)
    Event.MiniMenuOpened.Subscribe(MENU_EVENT_ID, function(event)
        local mode = self.mode
        if mode and mode.OnMenu and mode:OnMenu(event) then self.mode = nil end
    end)
    Event.KeyDown.Subscribe(KEY_EVENT_ID, function(event)
        if event.gameKey ~= GameKey.F8 or event.isRepeat or event.modifiers ~= CAPTURE_MODIFIERS then return end
        local mode = self.mode
        if mode and mode.OnKey and mode:OnKey() then self.mode = nil end
    end)
    Event.Logic.Subscribe(LIFECYCLE_EVENT_ID, function(event)
        local mode = self.mode
        if mode and mode.OnLogic and mode:OnLogic(event) then self.mode = nil end
    end)
    return self
end

function Inspector:Arm()
    stopMode(self, "snapshot-mode")
    self.mode = Snapshot.NewSession(self.onCaptured, self.onStopped, self.getSelectorDiagnostic, self.getFilter)
end

function Inspector:FindPOISprites(onStatus)
    stopMode(self, self.mode and self.mode.kind == "tracking" and "sprite-query-mode" or "restarted")
    self.mode = Sessions.NewSpriteQuery(onStatus)
end

function Inspector:FindPOIDefinitions(onStatus)
    stopMode(self, "definition-query-mode")
    local summary = POIDefinitions.Run()
    if not onStatus then return end
    if summary.limit == "unavailable" then
        onStatus(
            "POI definition query unavailable. Marker coordinates are not exposed by map-element definitions. "
                .. "See poi-definition-summary."
        )
    elseif summary.limit ~= "none" then
        onStatus(
            string.format(
                "POI definition query partial (%s): %d matches in %d scanned definitions; total unknown. "
                    .. "%d known map-link IDs found by lookup; %d complete base/_RS3 pairs observed (%d reported), "
                    .. "%d companion definitions. Marker coordinates are not exposed. See poi-definition-summary.",
                summary.limit,
                summary.matchedScanned,
                summary.visited,
                summary.knownFound,
                summary.pairsFound,
                summary.pairsReported,
                summary.counterparts
            )
        )
    else
        onStatus(
            string.format(
                "POI definition query complete: %d matching map-element definitions (%d known map-link IDs found; "
                    .. "%d complete base/_RS3 pairs, %d reported; %d companion definitions). "
                    .. "Marker coordinates are not exposed. See poi-definition-summary.",
                summary.matches,
                summary.knownFound,
                summary.pairsFound,
                summary.pairsReported,
                summary.counterparts
            )
        )
    end
end

function Inspector:TrackPOIs(onStatus)
    stopMode(self, self.mode and self.mode.kind == "sprite-query" and "tracking-mode" or "restarted")
    self.mode = Sessions.NewTracking(onStatus)
end

function Inspector:MeasureTargeting(onStatus, getPlayerTile)
    stopMode(self, "target-measurement-mode")
    self.mode = Measurement.new(onStatus, getPlayerTile, self.getSelectorDiagnostic)
end

function Inspector:RecordDestination(coordinate)
    local mode = self.mode
    if mode and mode.kind == "target-measurement" then mode:Record(coordinate) end
end

function Inspector:Destroy()
    self.mode = nil
    Event.MiniMenuOpened.Unsubscribe(MENU_EVENT_ID)
    Event.KeyDown.Unsubscribe(KEY_EVENT_ID)
    Event.Logic.Unsubscribe(LIFECYCLE_EVENT_ID)
end

return Inspector

local Probe = require("src/world_map_probe")
local Scan = require("src/world_map_poi_scan")
local Tracker = require("src/world_map_poi_tracker")

local Sessions = {}
local POI_SAMPLE_INTERVAL = 10
local POI_DURATION = 15 * 50

function Sessions.NewSpriteQuery(onStatus)
    local session = { kind = "sprite-query", onStatus = onStatus, mapSeen = false }
    function session:Stop(reason)
        if self.onStatus then self.onStatus("POI sprite query stopped (" .. reason .. ").") end
    end
    function session:OnKey()
        if Probe.MapOpen() then
            self.mapSeen = true
            local summary = Scan.FindSprites()
            if self.onStatus then
                if summary.limit ~= "none" then
                    self.onStatus("POI sprite query incomplete (" .. summary.limit .. "). See poi-sprite-summary.")
                else
                    self.onStatus(
                        string.format(
                            "POI sprite query complete: %d map-area, %d outside-map matches. Ctrl+Shift+F8 queries again.",
                            summary.mapMatches,
                            summary.outsideMapMatches
                        )
                    )
                end
            end
        elseif self.mapSeen then
            self:Stop("map-closed")
            return true
        end
        return false
    end
    function session:OnLogic()
        if Probe.MapOpen() then
            self.mapSeen = true
        elseif self.mapSeen then
            self:Stop("map-closed")
            return true
        end
        return false
    end
    if onStatus then
        onStatus(
            "POI sprite query armed. Open the map, let it settle, then press Ctrl+Shift+F8. No flashing is required."
        )
    end
    return session
end

function Sessions.NewTracking(onStatus)
    local session = { kind = "tracking", onStatus = onStatus, tracker = Tracker.new(), mapSeen = false }
    function session:Stop(reason)
        self.tracker:Finish(reason)
        if self.onStatus then
            self.onStatus("POI tracking finished (" .. reason .. "). Copy the poi-* console lines.")
        end
    end
    function session:OnKey()
        if not Probe.MapOpen() then
            if self.mapSeen then
                self:Stop("map-closed")
                return true
            end
            return false
        end
        self.mapSeen = true
        if self.tracker.samples == 0 then
            if not self.tracker:Sample() then
                self:Stop(self.tracker.limit)
                return true
            end
            -- If no logic tick has arrived since arming, the next one anchors the timer.
            self.startTick = self.tick
            self.nextSample = self.tick and self.tick + POI_SAMPLE_INTERVAL or nil
            if self.onStatus then
                self.onStatus("POI baseline captured. Toggle one POI type, then pan; Ctrl+Shift+F8 finishes early.")
            end
        else
            local reason = "shortcut"
            if not self.tracker:Sample() then reason = self.tracker.limit end
            self:Stop(reason)
            return true
        end
        return false
    end
    function session:OnLogic(event)
        local tick = event and event.logicTick or (self.tick or 0) + 1
        self.tick = tick
        if not Probe.MapOpen() then
            if self.mapSeen then
                self:Stop("map-closed")
                return true
            end
            return false
        end
        self.mapSeen = true
        if self.tracker.samples == 0 then return false end
        if not self.startTick then
            self.startTick, self.nextSample = tick, tick + POI_SAMPLE_INTERVAL
        end
        local expired = tick - self.startTick >= POI_DURATION
        if tick < self.nextSample and not expired then return false end
        self.nextSample = tick + POI_SAMPLE_INTERVAL
        if not self.tracker:Sample() then
            self:Stop(self.tracker.limit)
            return true
        elseif expired then
            self:Stop("duration")
            return true
        end
        return false
    end
    if onStatus then
        onStatus("POI tracking armed. Open the map, wait for it to settle, then press Ctrl+Shift+F8 for the baseline.")
    end
    return session
end

return Sessions

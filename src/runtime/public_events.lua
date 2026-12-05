local PublicEvents = {}
PublicEvents.__index = PublicEvents

local function newPublicEvent(self, name)
    local listeners = {}
    local event = {}

    function event.Subscribe(callback)
        if type(callback) ~= "function" then
            return nil, "A callback function is required."
        end
        for _, subscribed in ipairs(listeners) do
            if subscribed == callback then return true end
        end
        listeners[#listeners + 1] = callback
        return true
    end

    function event.Unsubscribe(callback)
        for index, subscribed in ipairs(listeners) do
            if subscribed == callback then
                table.remove(listeners, index)
                return true
            end
        end
        return false
    end

    local function emit(payload)
        local snapshot = {}
        for index, callback in ipairs(listeners) do
            snapshot[index] = callback
        end
        for _, callback in ipairs(snapshot) do
            local succeeded, callbackError = pcall(callback, payload)
            if not succeeded then
                pcall(log, string.format("[shortestpath] %s subscriber failed: %s", name, tostring(callbackError)))
            end
        end
    end

    self.clearers[#self.clearers + 1] = function()
        listeners = {}
    end
    return event, emit
end

function PublicEvents.new()
    local self = setmetatable({ Events = {}, emit = {}, clearers = {} }, PublicEvents)
    for _, name in ipairs({ "RouteStarted", "RouteReady", "RouteFailed", "RouteCleared", "DestinationReached" }) do
        self.Events[name], self.emit[name] = newPublicEvent(self, name)
    end
    return self
end

function PublicEvents:Clear()
    for _, clear in ipairs(self.clearers) do
        clear()
    end
end

return PublicEvents

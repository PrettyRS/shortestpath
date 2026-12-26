local LinkRequirements = require("src/map_links/requirements")
local Debug = {}
Debug.__index = Debug

function Debug.new()
    local self = setmetatable({ enabled = RouteDebug ~= nil }, Debug)
    self.sink = function(message) self:Log(message) end
    return self
end

function Debug:Log(message)
    if self.enabled and RouteDebug and type(RouteDebug.Log) == "function" then RouteDebug:Log(message) end
end

function Debug:Logf(format, ...)
    if self.enabled then self:Log(string.format(format, ...)) end
end

function Debug:Reset()
    if self.enabled and RouteDebug and type(RouteDebug.Reset) == "function" then RouteDebug:Reset() end
end

function Debug:Sink()
    return self.enabled and self.sink or nil
end

function Debug:Realtime(payload)
    if self.enabled and RouteDebug and type(RouteDebug.Realtime) == "function" then RouteDebug:Realtime(payload) end
end

function Debug:Recalculation(payload)
    if self.enabled and RouteDebug and type(RouteDebug.Recalculation) == "function" then
        RouteDebug:Recalculation(payload)
    end
end

function Debug:OnDependencyUpdate(info)
    if info.pluginIdentifier ~= "RouteDebug" then return end
    self.enabled = info.enabled == true
    self:Reset()
end

function Debug:DescribeTransportState(settings, unlocks)
    if not self.enabled then return end
    local orthenNames = {}
    for name, available in pairs(unlocks.unlockedOrthenDevices or {}) do
        if available == true then orthenNames[#orthenNames + 1] = name end
    end
    table.sort(orthenNames)
    self:Logf(
        "Orthen devices: enabled=%s state=%s unlocked=%s",
        tostring(settings.values.useOrthenDevices),
        tostring(unlocks.orthenUnlockState),
        #orthenNames > 0 and table.concat(orthenNames, ",") or "none"
    )
    self:Log("link requirements: " .. LinkRequirements.Describe(unlocks.linkRequirements))
end

return Debug

local Surface = require("src/world_map_surface")
local Variables = require("src/world_map_variables")

local Trace = {}
Trace.__index = Trace
local TRACE_LIMIT = 16
local TRACE_SETTLE_FRAMES = 8

function Trace.Number(value)
    if type(value) ~= "number" then return "unavailable" end
    return string.format("%.3f", value)
end

local function traceText(sample)
    return string.format(
        "trace phase=%s frame=%d source=%s:%s inputUI=(%s,%s) mouseUI=(%s,%s) pinUI=(%s,%s) arrow=%s "
            .. "player=(%s,%s,%s) zoom=%s estimateOrigin=(%s,%s) units=%s errorUI=(%s,%s) mode=%s",
        sample.phase,
        sample.frame,
        tostring(sample.interfaceID),
        tostring(sample.staticID),
        Trace.Number(sample.inputX),
        Trace.Number(sample.inputY),
        Trace.Number(sample.mouseX),
        Trace.Number(sample.mouseY),
        Trace.Number(sample.pinX),
        Trace.Number(sample.pinY),
        tostring(sample.arrow),
        Trace.Number(sample.playerX),
        Trace.Number(sample.playerZ),
        Trace.Number(sample.playerLevel),
        Trace.Number(sample.zoom),
        Trace.Number(sample.mapX),
        Trace.Number(sample.mapZ),
        Trace.Number(sample.units),
        Trace.Number(sample.errorX),
        Trace.Number(sample.errorY),
        tostring(sample.mode)
    )
end

function Trace.new()
    return setmetatable({ samples = {}, count = 0, head = 0, ticks = 0, frames = 0 }, Trace)
end

function Trace:Tick()
    self.frames = self.frames + 1
end

function Trace:Reset()
    self.count, self.head, self.ticks = 0, 0, 0
    self.initial = nil
end

function Trace:Record(projection, phase, sourceID, x, y, restart, source)
    local sample
    if restart then
        self.count, self.head = 0, 0
        self.initial = self.initial or {}
        sample = self.initial
    else
        self.head = self.head % TRACE_LIMIT + 1
        self.count = math.min(self.count + 1, TRACE_LIMIT)
        sample = self.samples[self.head] or {}
        self.samples[self.head] = sample
    end
    sample.phase, sample.frame = phase, self.frames
    sample.interfaceID, sample.staticID = nil, nil
    sample.inputX, sample.inputY, sample.mouseX, sample.mouseY = nil, nil, nil, nil
    if sourceID then
        sample.interfaceID, sample.staticID = sourceID >> 16, sourceID & 0xFFFF
        if source and x ~= nil and y ~= nil then
            sample.inputX, sample.inputY = Surface.Point(source, x, y)
        end
    end
    if Mouse.IsAvailable() and projection.scaleX and projection.scaleY then
        local mouse = Mouse.GetPosition()
        if mouse then
            sample.mouseX, sample.mouseY = mouse.x / projection.scaleX, mouse.y / projection.scaleY
        end
    end
    local player, zoom = Variables.Read()
    sample.playerX, sample.playerZ, sample.playerLevel = nil, nil, nil
    sample.errorX, sample.errorY = nil, nil
    if Variables.IsPlayer(player) then
        sample.playerX, sample.playerZ, sample.playerLevel = player.x, player.z, player.level
        if projection.mapX and projection.mapUnits and projection.pinX then
            local playerX, playerZ = Variables.MapPosition(player, projection.map)
            if playerX then
                sample.errorX = (playerX - projection.mapX) * projection.mapUnits - projection.pinX
                sample.errorY = (projection.mapZ - playerZ) * projection.mapUnits - projection.pinY
            end
        end
    end
    sample.pinX, sample.pinY, sample.arrow = projection.pinX, projection.pinY, projection.arrow == true
    sample.zoom, sample.mapX, sample.mapZ, sample.units = zoom, projection.mapX, projection.mapZ, projection.mapUnits
    sample.mode = projection.projectionMode
    if phase ~= "frame" then self.ticks = TRACE_SETTLE_FRAMES end
end

function Trace:Settle(projection)
    if not self.initial then return end
    if projection.pinX ~= self.pinX or projection.pinY ~= self.pinY or projection.mapUnits ~= self.units then
        self.ticks = TRACE_SETTLE_FRAMES
    end
    self.pinX, self.pinY, self.units = projection.pinX, projection.pinY, projection.mapUnits
    if self.ticks > 0 then
        self.ticks = self.ticks - 1
        self:Record(projection, "frame")
    end
end

function Trace:Lines(lines)
    if self.initial then lines[#lines + 1] = traceText(self.initial) end
    for offset = 1, self.count do
        local index = (self.head - self.count + offset - 1) % TRACE_LIMIT + 1
        lines[#lines + 1] = traceText(self.samples[index])
    end
end

return Trace

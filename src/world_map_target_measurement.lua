local MapCoordinates = require("src/world_map_coordinates")
local Probe = require("src/world_map_probe")

local Measurement = {}
Measurement.__index = Measurement

function Measurement.new(onStatus, getPlayerTile, getSelectorDiagnostic)
    local self = setmetatable({
        kind = "target-measurement",
        onStatus = onStatus,
        getPlayerTile = getPlayerTile,
        getSelectorDiagnostic = getSelectorDiagnostic,
        selections = 0,
    }, Measurement)
    onStatus(
        "Target measurement armed. Select a map destination, then close the map, stand on the tile you intended, "
            .. "and press Ctrl+Shift+F8."
    )
    return self
end

function Measurement:Record(coordinate)
    local measurement = self
    -- Retain the pick, not a planner-adjusted endpoint or a native coordinate wrapper.
    measurement.selected = { x = coordinate.x, z = coordinate.z, level = coordinate.level }
    measurement.selections = measurement.selections + 1
    measurement.diagnostic = measurement.getSelectorDiagnostic and measurement.getSelectorDiagnostic(true, true) or ""
    measurement.onStatus(
        "Map destination saved. Close the map and walk to the tile you meant, not the route endpoint. "
            .. "Stand there and press Ctrl+Shift+F8."
    )
end

function Measurement:OnKey()
    local measurement = self
    local selected = measurement.selected
    if not selected then
        measurement.onStatus("Select a map destination first, then stand on the intended tile and press Ctrl+Shift+F8.")
        return false
    end
    local intended, physical = measurement.getPlayerTile()
    if not MapCoordinates.IsWorldTile(intended) then
        measurement.onStatus(
            "Player/source tile unavailable. Wait until logged in and world mapping is ready, "
                .. "then press Ctrl+Shift+F8 again."
        )
        return false
    end
    local selectedX, selectedZ = MapCoordinates.ToSurface(selected.x, selected.z)
    local intendedX, intendedZ = MapCoordinates.ToSurface(intended.x, intended.z)
    local dx, dz = intendedX - selectedX, intendedZ - selectedZ
    local sameLevel = intended.level == selected.level
    Probe.Emit(
        "target-compare BEGIN selection=%d coordinates=(x,z,level) delta=intended-minus-selected",
        measurement.selections
    )
    Probe.Emit(
        "target-compare selected source=(%d,%d,%d) display=(%d,%d,%d)",
        selected.x,
        selected.z,
        selected.level,
        selectedX,
        selectedZ,
        selected.level
    )
    Probe.Emit(
        "target-compare intended source=(%d,%d,%d) display=(%d,%d,%d)",
        intended.x,
        intended.z,
        intended.level,
        intendedX,
        intendedZ,
        intended.level
    )
    if MapCoordinates.IsWorldTile(physical) then
        Probe.Emit("target-compare player physical=(%d,%d,%d)", physical.x, physical.z, physical.level)
    end
    Probe.Emit(
        "target-compare delta source=(%+d,%+d,%+d) display=(%+d,%+d) sameLevel=%s",
        intended.x - selected.x,
        intended.z - selected.z,
        intended.level - selected.level,
        dx,
        dz,
        tostring(sameLevel)
    )
    for line in measurement.diagnostic:gmatch("[^\r\n]+") do
        Probe.Emit("target-compare dispatch %s", line)
    end
    Probe.Emit("target-compare END")
    measurement.onStatus(
        string.format(
            "Target comparison captured: east %+d, north %+d tiles%s. Copy the target-compare console lines.",
            dx,
            dz,
            sameLevel and "" or "; different levels, not a map-offset calibration"
        )
    )
    return true
end

function Measurement.OnLogic()
    return false
end

return Measurement

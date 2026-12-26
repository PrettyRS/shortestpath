local DestinationHint = {}

local NAME = "shortestpath:destination"
local ARROW_ID = 0
local HEIGHT = 900
local targetX, targetZ, targetLevel
local active = false
local unavailableReported = false

function DestinationHint.Clear()
    if active and HintList and type(HintList.RemoveArrow) == "function" then
        HintList.RemoveArrow(NAME)
    end
    active = false
    targetX, targetZ, targetLevel = nil, nil, nil
end

function DestinationHint.Set(coordinate)
    if not coordinate then
        DestinationHint.Clear()
        return false
    end
    if coordinate.x == targetX and coordinate.z == targetZ and coordinate.level == targetLevel then
        return active
    end
    DestinationHint.Clear()
    targetX, targetZ, targetLevel = coordinate.x, coordinate.z, coordinate.level
    if not HintList or type(HintList.AddArrow) ~= "function" or type(HintList.RemoveArrow) ~= "function" then
        if not unavailableReported then
            log("[shortestpath] Native destination arrows require HintList.AddArrow and HintList.RemoveArrow.")
            unavailableReported = true
        end
        return false
    end
    active = HintList.AddArrow({
        name = NAME,
        coordFine = CoordFine.new(targetLevel, targetX * 512 + 256, HEIGHT, targetZ * 512 + 256),
        arrowID = ARROW_ID,
    }) == true
    if not active then log("[shortestpath] The client rejected the destination hint arrow.") end
    return active
end

return DestinationHint

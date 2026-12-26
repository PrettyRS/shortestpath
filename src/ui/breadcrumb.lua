-- Place(coordGrid) to place a breadcrumb at the given coordinate
local Breadcrumb = {}

local DEFAULT_COLOUR = 0xFFD43BFF
local DEFAULT_BOUNCE_HEIGHT = 20.0
local DEFAULT_BOUNCE_DURATION = 2.0
local COLOUR_BRIGHTNESS = 1.35
local HDOS_TO_FINE_SCALE = 4.0
local LIGHT_X = -0.44
local LIGHT_Y = 0.80
local LIGHT_Z = -0.40
local elapsed = 0.0
local shapesByScale = {}
local placed = {}
local placedElapsed = 0.0
local PLACED_EVENT = "breadcrumb_draw_placed"

local MODEL_POSITIONS = {
    { -2, 24, -2 },
    { -9, 18, 0 },
    { 0, 18, -9 },
    { 0, 29, 0 },
    { -2, 24, 1 },
    { 0, 18, 8 },
    { -2, 11, 1 },
    { 0, 7, 0 },
    { -2, 11, -2 },
    { 1, 11, -2 },
    { 8, 18, 0 },
    { 1, 24, -2 },
    { 1, 24, 1 },
    { 1, 11, 1 },
}
local MODEL_TRIS = {
    0,
    2,
    1,
    0,
    3,
    2,
    0,
    1,
    3,
    1,
    4,
    3,
    1,
    5,
    4,
    1,
    6,
    5,
    1,
    7,
    6,
    1,
    8,
    7,
    1,
    2,
    8,
    2,
    7,
    8,
    2,
    9,
    7,
    2,
    10,
    9,
    2,
    11,
    10,
    2,
    3,
    11,
    3,
    10,
    11,
    3,
    12,
    10,
    3,
    5,
    12,
    3,
    4,
    5,
    12,
    5,
    10,
    5,
    13,
    10,
    5,
    7,
    13,
    5,
    6,
    7,
    10,
    7,
    9,
    10,
    13,
    7,
}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function colourWithOpacity(colour, opacity)
    colour = math.floor(tonumber(colour) or DEFAULT_COLOUR)
    local rgb
    local alpha
    if colour > 0xFFFFFF then
        rgb = (colour >> 8) & 0xFFFFFF
        alpha = colour & 0xFF
    else
        rgb = colour & 0xFFFFFF
        alpha = 0xFF
    end
    if opacity ~= nil then
        alpha = math.floor(clamp(tonumber(opacity) or 1.0, 0.0, 1.0) * 255.0 + 0.5)
    end
    local red = math.min(0xFF, math.floor(((rgb >> 16) & 0xFF) * COLOUR_BRIGHTNESS + 0.5))
    local green = math.min(0xFF, math.floor(((rgb >> 8) & 0xFF) * COLOUR_BRIGHTNESS + 0.5))
    local blue = math.min(0xFF, math.floor((rgb & 0xFF) * COLOUR_BRIGHTNESS + 0.5))
    return (((red << 16) | (green << 8) | blue) << 8) | alpha
end

local function faceShade(first, second, third)
    local abX = second[1] - first[1]
    local abY = second[2] - first[2]
    local abZ = second[3] - first[3]
    local acX = third[1] - first[1]
    local acY = third[2] - first[2]
    local acZ = third[3] - first[3]
    local normalX = abY * acZ - abZ * acY
    local normalY = abZ * acX - abX * acZ
    local normalZ = abX * acY - abY * acX
    local length = math.sqrt(normalX * normalX + normalY * normalY + normalZ * normalZ)
    local light = length > 0.0 and (normalX * LIGHT_X + normalY * LIGHT_Y + normalZ * LIGHT_Z) / length or 0.0
    local brightness = 0.82 + clamp((light + 1.0) * 0.5, 0.0, 1.0) * 0.18
    local channel = math.floor(brightness * 255.0 + 0.5)
    return (channel << 24) | (channel << 16) | (channel << 8) | 0xFF
end

local function makeShape(scale)
    local cached = shapesByScale[scale]
    if cached then return cached end
    local shape = ShapeData.new()
    shape.positions = {}
    shape.rgba = {}
    shape.tris = {}
    for faceIndex = 1, #MODEL_TRIS, 3 do
        local first = MODEL_POSITIONS[MODEL_TRIS[faceIndex] + 1]
        local second = MODEL_POSITIONS[MODEL_TRIS[faceIndex + 1] + 1]
        local third = MODEL_POSITIONS[MODEL_TRIS[faceIndex + 2] + 1]
        local shade = faceShade(first, second, third)
        local offset = #shape.positions
        for _, position in ipairs({ first, second, third }) do
            shape.positions[#shape.positions + 1] =
                Vector3.new(position[1] * scale, position[2] * scale, position[3] * scale)
            shape.rgba[#shape.rgba + 1] = shade
            shape.tris[#shape.tris + 1] = offset
            offset = offset + 1
        end
    end
    shapesByScale[scale] = shape
    return shape
end

local function bounceOffset(settings, time)
    if settings.animated == false then return 0.0 end
    local duration = math.max(0.001, tonumber(settings.bounceDuration) or DEFAULT_BOUNCE_DURATION)
    local height = tonumber(settings.bounceHeight) or DEFAULT_BOUNCE_HEIGHT
    local progress = (time % duration) / duration
    local eased = (1.0 - math.cos(math.pi * progress)) * 0.5
    return math.abs(math.sin(eased * math.pi)) * height
end

local function resolveFinePosition(coordinate)
    return coordinate:ToCoordFine(true).position, coordinate.level
end

local function draw(settings, time)
    local coordinate = settings.coordGrid
    if not coordinate then return false, "coordGrid is required" end

    local available, position, level = pcall(resolveFinePosition, coordinate)
    if not available or not position or level == nil then
        return false, "grid coordinate position is unavailable"
    end

    local groundHeight, groundAvailable = World.GetGroundHeight(level, position.x, position.z)
    if not groundAvailable then return false, "ground height is unavailable" end

    local scale = math.max(0.01, tonumber(settings.scale) or 1.0)
    local heightOffset = tonumber(settings.heightOffset) or 0.0
    ShapeList.Draw({
        shapeData = makeShape(scale * HDOS_TO_FINE_SCALE),
        translation = Vector3.new(position.x, groundHeight + heightOffset + bounceOffset(settings, time), position.z),
        ignoreDepth = settings.ignoreDepth == true,
        colour = colourWithOpacity(settings.colour, settings.opacity),
        lineWidth = 0.0,
    })
    return true
end

function Breadcrumb.Draw(settings)
    return draw(settings or {}, elapsed)
end

local function drawPlaced(event)
    placedElapsed = placedElapsed + event.timeDeltaSecs
    for marker in pairs(placed) do
        draw(marker, placedElapsed)
    end
end

function Breadcrumb.Place(coordGrid)
    assert(coordGrid, "coordGrid is required")
    local marker = { coordGrid = coordGrid }
    if not next(placed) then
        placedElapsed = 0.0
        Event.Draw.Subscribe(PLACED_EVENT, drawPlaced)
    end
    placed[marker] = true
    return function()
        if not placed[marker] then return end
        placed[marker] = nil
        if not next(placed) then Event.Draw.Unsubscribe(PLACED_EVENT) end
    end
end

function Breadcrumb.BeginFrame(timeDeltaSecs)
    elapsed = elapsed + math.max(0.0, tonumber(timeDeltaSecs) or 0.0)
end

function Breadcrumb.Reset()
    if next(placed) then
        Event.Draw.Unsubscribe(PLACED_EVENT)
        placed = {}
    end
    elapsed = 0.0
    shapesByScale = {}
end

return Breadcrumb

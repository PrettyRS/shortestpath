local Coordinates = {}

Coordinates.MIN_WORLD_COORDINATE = 0
Coordinates.MAX_WORLD_COORDINATE = 12799

function Coordinates.Parse(text)
    if type(text) ~= "string" then
        return nil, "Enter a Jagex coordinate as level, mapSquareX, mapSquareZ, localX, localZ."
    end

    local remainder = text:gsub("[-+]?%d+", ""):gsub("[%s,;]", "")
    if remainder ~= "" then
        return nil, "Coordinates may only contain numbers and separators."
    end

    local values = {}
    for value in text:gmatch("[-+]?%d+") do
        values[#values + 1] = tonumber(value)
    end

    if #values ~= 5 then
        return nil, "Enter a Jagex coordinate as level, mapSquareX, mapSquareZ, localX, localZ."
    end

    local level, mapSquareX, mapSquareZ, localX, localZ = table.unpack(values)

    if level < 0 or level > 3 then
        return nil, "Level must be between 0 and 3."
    end

    if mapSquareX < 0 or mapSquareX > 199 or mapSquareZ < 0 or mapSquareZ > 199 then
        return nil, "Map-square X and Z must be between 0 and 199."
    end

    if localX < 0 or localX > 63 or localZ < 0 or localZ > 63 then
        return nil, "Local X and Z must be between 0 and 63."
    end

    return CoordGrid.new(level, mapSquareX, mapSquareZ, localX, localZ)
end

function Coordinates.FromAbsolute(x, z, level)
    local mapSquareX = x // 64
    local mapSquareZ = z // 64
    return CoordGrid.new(level, mapSquareX, mapSquareZ, x % 64, z % 64)
end

function Coordinates.Absolute(coordGrid)
    return coordGrid.x, coordGrid.z, coordGrid.level
end

function Coordinates.Format(coordGrid)
    return string.format(
        "%d,%d,%d,%d,%d",
        coordGrid.level,
        coordGrid.mapSquareX,
        coordGrid.mapSquareZ,
        coordGrid.localX,
        coordGrid.localZ
    )
end

return Coordinates

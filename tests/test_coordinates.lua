package.path = "./?.lua;./?/init.lua;" .. package.path

CoordGrid = {
    new = function(level, mapSquareX, mapSquareZ, localX, localZ)
        return {
            level = level,
            x = mapSquareX * 64 + localX,
            z = mapSquareZ * 64 + localZ,
            mapSquareX = mapSquareX,
            mapSquareZ = mapSquareZ,
            localX = localX,
            localZ = localZ,
        }
    end,
}

local Coordinates = require("src/coordinates")

local coord = assert(Coordinates.Parse("2, 50, 50, 0, 10"))
assert(coord.x == 3200 and coord.z == 3210 and coord.level == 2)
assert(Coordinates.Format(coord) == "2,50,50,0,10")

coord = assert(Coordinates.Parse("1 50 50 0 10"))
assert(coord.x == 3200 and coord.z == 3210 and coord.level == 1)

local _, parseError = Coordinates.Parse("3200, east")
assert(parseError ~= nil)

local _, levelError = Coordinates.Parse("4, 50, 50, 0, 10")
assert(levelError ~= nil)

local _, mapSquareError = Coordinates.Parse("0, 200, 50, 0, 10")
assert(mapSquareError ~= nil)

local _, localError = Coordinates.Parse("0, 50, 50, 64, 10")
assert(localError ~= nil)

print("coordinate tests passed")

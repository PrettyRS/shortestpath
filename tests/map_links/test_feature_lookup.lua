package.path = "./?.lua;./?/init.lua;" .. package.path

local MapLinks = require("src/map_links/links")
local previousHook, previousMask, previousCount = debug.gethook()
local instructions = 0
local started = os.clock()
-- Fail quickly if a cold lookup ever starts scanning the whole region again.
-- An instruction budget avoids depending solely on the test machine's speed.
debug.sethook(function()
    instructions = instructions + 1000
    if instructions > 2000000 then error("cold feature lookup exceeded its bounded instruction budget") end
end, "", 1000)
local ok, result = pcall(function()
    local lodestone = assert(MapLinks.FeatureAt(3460, 1519, 0))
    assert(MapLinks.FeatureAt(3482, 1554, 0), "town teleport needs a compiled component")
    assert(MapLinks.FeatureAt(3562, 1488, 0), "farm teleport needs a compiled component")
    assert(MapLinks.FeatureAt(3899, 1640, 0), "Heathervein needs a compiled component")
    assert(MapLinks.FeatureAt(3886, 1492, 0), "Linbog needs a compiled component")
    assert(MapLinks.FeatureAt(3460, 1519, 0) == lodestone, "repeated lookups must preserve component identity")
    assert(MapLinks.FeatureAt(3328, 1280, 0) == nil, "missing raster tiles must remain unavailable")
end)
if previousHook then
    debug.sethook(previousHook, previousMask, previousCount)
else
    debug.sethook()
end
local elapsed = os.clock() - started
assert(ok, result)
assert(elapsed < 1, "cold Havenhythe lookup must finish within the client's 1000 ms watchdog")
print(("cold Havenhythe feature lookups passed: %.2f ms, %d Lua instructions"):format(elapsed * 1000, instructions))

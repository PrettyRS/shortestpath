package.path = "./?.lua;" .. package.path

local hints = { unrelated = { arrowID = 7 } }
local adds, removes, allocations = 0, 0, 0
local accept = true
local messages = {}
log = function(message) messages[#messages + 1] = message end
CoordFine = {
    new = function(level, x, y, z)
        allocations = allocations + 1
        return { level = level, x = x, y = y, z = z }
    end,
}
HintList = {
    AddArrow = function(args)
        adds = adds + 1
        if not accept then return false end
        hints[args.name] = args
        return true
    end,
    RemoveArrow = function(name)
        removes = removes + 1
        hints[name] = nil
    end,
}
local supportedAPI = HintList
local Hint = require("src/ui/destination_hint")
local function destinationArrow()
    for name, arrow in pairs(hints) do
        if name ~= "unrelated" then return arrow end
    end
end

assert(Hint.Set({ level = 2, x = 2974, z = 3205 }))
local arrow = assert(destinationArrow())
assert(arrow.arrowID == 0 and arrow.coordFine.level == 2)
assert(
    arrow.coordFine.x == 2974 * 512 + 256 and arrow.coordFine.z == 3205 * 512 + 256 and arrow.coordFine.y == 900,
    "the arrow must target the tile centre at the requested floor and height"
)
assert(Hint.Set({ level = 2, x = 2974, z = 3205 }))
assert(
    adds == 1 and removes == 0 and allocations == 1,
    "an unchanged destination must not allocate or register another arrow"
)
assert(Hint.Set({ level = 1, x = 2975, z = 3206 }))
assert(
    adds == 2 and removes == 1 and destinationArrow().coordFine.level == 1,
    "replacing the destination must remove the old arrow, including floor changes"
)
Hint.Set(nil)
Hint.Clear()
assert(
    destinationArrow() == nil and removes == 2 and hints.unrelated,
    "clearing must be idempotent and preserve unrelated hint arrows"
)
assert(Hint.Set({ level = 1, x = 2975, z = 3206 }))
Hint.Clear()
assert(adds == 3 and removes == 3, "the same destination can be selected again after clearing")

HintList = nil
assert(not Hint.Set({ level = 0, x = 100, z = 100 }))
assert(not Hint.Set({ level = 0, x = 101, z = 100 }))
assert(
    #messages == 1 and destinationArrow() == nil,
    "an unavailable API must report the missing capability without placing an arrow"
)
Hint.Clear()
HintList = { AddArrow = supportedAPI.AddArrow }
assert(not Hint.Set({ level = 0, x = 102, z = 100 }))
assert(adds == 3, "arrows must not be added without an API to remove them")
Hint.Clear()
HintList = supportedAPI
accept = false
assert(not Hint.Set({ level = 0, x = 103, z = 100 }))
assert(not Hint.Set({ level = 0, x = 103, z = 100 }))
assert(
    adds == 4 and destinationArrow() == nil and #messages == 2,
    "a rejected registration must be reported without retrying every frame"
)
Hint.Clear()
assert(removes == 3, "an unaccepted arrow must not be removed as an owned registration")
accept = true
assert(Hint.Set({ level = 0, x = 103, z = 100 }))
Hint.Clear()
assert(destinationArrow() == nil and hints.unrelated, "an accepted arrow must still clear after a previous rejection")

print("destination hint tests passed")

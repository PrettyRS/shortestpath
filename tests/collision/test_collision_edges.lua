package.path = "./?.lua;./?/init.lua;" .. package.path

local Collision = require("src/collision/grid")
local F = require("tests/collision/collision_fixture")
local square = F.Square
local tile = F.Tile
local useSquare = F.UseSquare
local assertMaskMatches = F.AssertMaskMatches
local Pathfinder = require("src/routing/pathfinder")
local ghostsAhoyLocked = { linkRequirements = { ghostsAhoyCompleted = false } }
local ghostsAhoyComplete = { linkRequirements = { ghostsAhoyCompleted = true } }

useSquare(square({ tile(1, 2, 32) }))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "nomove must block entry into terrain")
assert(Collision.CanStep(1, 1, 2, 1, 0), "other cardinal directions remain open")
assertMaskMatches(1, 1)

local walls = square({ { [65] = 8, [129] = 2 } })
useSquare(walls)
assert(not Collision.CanStep(1, 1, 2, 1, 0), "reciprocal wall flags must block")
assert(not Collision.CanStep(2, 1, 1, 1, 0), "wall flags must block from both sides")
assertMaskMatches(1, 1)

local ordinaryDoor = {
    { 1, 1, 0, 2, 1, 0, 'Door (actions = ["Open"]): Door' },
    { 2, 1, 0, 1, 1, 0, 'Door (actions = ["Open"]): Door' },
}
useSquare(walls, ordinaryDoor)
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "ordinary openable doors should override their object wall flags"
)
assertMaskMatches(1, 1)
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, "Gate (action = Open): Gate" },
    { 2, 1, 0, 1, 1, 0, "Gate (action = Open): Gate" },
})
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "ordinary gates should also be traversable in both directions"
)
assertMaskMatches(1, 1)
useSquare(walls, {}, ordinaryDoor)
assert(Collision.CanStep(1, 1, 2, 1, 0), "curated physical links must also feed collision traversal")
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, 'Door (actions = ["Open"]): Door (requires key)' },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0), "a requirement-gated door must remain blocked")
assertMaskMatches(1, 1)
useSquare(walls, {
    { 1, 1, 0, 2, 1, 0, 'Door (actions = ["Open"]): Door (as penguin)' },
})
assert(not Collision.CanStep(1, 1, 2, 1, 0), "a special-state door must remain blocked")

useSquare(square({ tile(1, 2, 1) }))
assert(not Collision.CanStep(1, 1, 1, 2, 0), "solid objects block entry")
assertMaskMatches(1, 1)
useSquare(square())
assert(
    Collision.HasMapSquare(1, 1) and Collision.CanStep(1, 1, 2, 2, 0),
    "an all-open present square must allow diagonal walking"
)
assertMaskMatches(1, 1)
local unseededRoute = assert(Pathfinder.Find(5, 5, 12, 12, {
    neighborMask = function(x, z) return Collision.NeighborMask(x, z, 0) end,
}))
assert(
    #unseededRoute == 8 and unseededRoute[#unseededRoute].x == 12,
    "an all-open area without configured entry seeds must be traversable"
)

local terrainDoor = square({ tile(2, 1, 33) })
useSquare(terrainDoor, ordinaryDoor)
assert(not Collision.CanStep(1, 1, 2, 1, 0), "ordinary doors must not override terrain nomove even with an object flag")
assertMaskMatches(1, 1)
local overrideEdge = { 1, 1, 0, 2, 1, 0 }
useSquare(terrainDoor, {}, nil, { always = { overrideEdge }, conditional = {} })
assert(Collision.CanStep(1, 1, 2, 1, 0), "explicit traversal overrides can bypass terrain and object flags")
assertMaskMatches(1, 1)
useSquare(terrainDoor, {}, nil, {
    always = {},
    conditional = { { 1, 1, 0, 2, 1, 0, requirement = "ghostsAhoyCompleted" } },
})
assert(
    not Collision.CanStep(1, 1, 2, 1, 0, ghostsAhoyLocked) and Collision.CanStep(1, 1, 2, 1, 0, ghostsAhoyComplete),
    "conditional overrides must depend on live requirements"
)
assertMaskMatches(1, 1, ghostsAhoyLocked)
assertMaskMatches(1, 1, ghostsAhoyComplete)
assert(
    Collision.NeighborMask(1, 1, 0, ghostsAhoyLocked) ~= Collision.NeighborMask(1, 1, 0, ghostsAhoyComplete),
    "requirement-sensitive masks must have separate cache entries"
)

useSquare(square({ tile(1, 1, 63) }))
assert(
    not Collision.CanStep(1, 1, 2, 1, 0) and not Collision.CanStep(2, 1, 1, 1, 0),
    "the highest base value preserves terrain and all object flags"
)
useSquare(square({ tile(1, 1, 63) }), {}, nil, {
    always = { { 1, 1, 0, 2, 1, 0 } },
    conditional = {},
})
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "explicit overrides can bypass every flag in either direction"
)
useSquare(square(), ordinaryDoor)
assert(
    not Collision.CanStep(1, 1, 64, 1, 0) and not Collision.CanStep(63, 1, 64, 1, 0),
    "ordinary doors cannot open an absent neighboring square"
)
useSquare(square(), {}, nil, {
    always = { { 63, 1, 0, 64, 1, 0 } },
    conditional = {},
})
assert(not Collision.CanStep(63, 1, 64, 1, 0), "explicit overrides cannot make an absent square traversable")
useSquare(square(), {}, nil, {
    always = {},
    conditional = { { 63, 1, 0, 64, 1, 0, requirement = "ghostsAhoyCompleted" } },
})
assert(
    not Collision.CanStep(63, 1, 64, 1, 0, ghostsAhoyComplete),
    "a satisfied conditional override cannot open absent coverage"
)
assertMaskMatches(63, 1, ghostsAhoyComplete)

-- Generated stile corridors open wall-blocked and solid-object crossings without overriding nomove terrain.
useSquare(walls, {}, nil, nil, { { 1, 1, 0, 2, 1, 0, "Climb over Stile" } })
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "generated stile corridors should open wall-blocked edges in both directions"
)
assert(
    not Collision.CanStep(1, 1, 2, 1, 0, { movementMode = "static" }),
    "generated stile corridors must remain blocked in static movement mode"
)
local stileTransition = assert(Collision.StepTransition(1, 1, 2, 1, 0, Collision.NewContext("player")))
assert(
    stileTransition.kind == "stile" and stileTransition.name == "Climb over Stile",
    "generated stile steps should report stile transition metadata"
)
assertMaskMatches(1, 1)

local solidStileSquare = square({ { [2 * 64 + 1] = 1 } })
useSquare(solidStileSquare, {}, nil, nil, { { 1, 1, 0, 3, 1, 0, "Climb over Stile" } })
assert(
    Collision.CanStep(1, 1, 2, 1, 0)
        and Collision.CanStep(2, 1, 3, 1, 0)
        and Collision.CanStep(3, 1, 2, 1, 0)
        and Collision.CanStep(2, 1, 1, 1, 0),
    "multi-tile solid stile corridors should cross their blocked object tiles in both directions"
)
assertMaskMatches(1, 1)

useSquare(terrainDoor, {}, nil, nil, { { 1, 1, 0, 2, 1, 0, "Climb over Stile" } })
assert(not Collision.CanStep(1, 1, 2, 1, 0), "generated stiles must not override terrain nomove flags")
assertMaskMatches(1, 1)

-- Generated railings and doors open wall-blocked crossings in both directions and report their kind.
useSquare(walls, {}, nil, nil, nil, { { 1, 1, 0, 2, 1, 0, "Squeeze-through Loose railing" } })
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "generated railings should open wall-blocked edges in both directions"
)
assert(
    not Collision.CanStep(1, 1, 2, 1, 0, { movementMode = "static" }),
    "generated railings must remain blocked in static movement mode"
)
local railingTransition = assert(Collision.StepTransition(1, 1, 2, 1, 0, Collision.NewContext("player")))
assert(
    railingTransition.kind == "railing" and railingTransition.name == "Squeeze-through Loose railing",
    "generated railing steps should report railing transition metadata"
)
assertMaskMatches(1, 1)

useSquare(walls, {}, nil, nil, nil, nil, { { 1, 1, 0, 2, 1, 0, "Open Church door" } })
assert(
    Collision.CanStep(1, 1, 2, 1, 0) and Collision.CanStep(2, 1, 1, 1, 0),
    "generated doors should open wall-blocked edges in both directions"
)
local generatedDoorTransition = assert(Collision.StepTransition(1, 1, 2, 1, 0, Collision.NewContext("player")))
assert(
    generatedDoorTransition.kind == "door" and generatedDoorTransition.name == "Open Church door",
    "generated door steps should report door transition metadata"
)
assertMaskMatches(1, 1)

print("collision edges tests passed")

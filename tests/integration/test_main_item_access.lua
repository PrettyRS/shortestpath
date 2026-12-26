package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
local ItemFixture = require("tests/integration/main_item_fixture")
ItemFixture.Install(env)
env:ResetPosition()
env.backpack = { env:Slot(8008) }
env:Changed()
env:SelectDestination(env.coordinate(3221, 3248, 0))
env:Tick()
assert(env.lodestoneInstruction == "Break Lumbridge teleport to Lumbridge")
local transition, landingIndex = env:ItemTransition()
assert(
    transition and transition.name == "Lumbridge" and env.mapRoute[landingIndex + 1],
    "a tablet route must retain access identity and a real walking suffix"
)
local before = env.collisionQueries
env:Changed(999)
local scansBeforeBank = env.scans
env:Tick(1)
assert(env.scans == scansBeforeBank and env.collisionQueries == before, "bank updates must not dirty item state")

-- Server routeEnd cannot consume a tablet; only physical arrival can.
env.routeEnd = env.coordinate(3219, 3248, 0)
env.eventCallbacks.routefinder_update_route()
assert(env.lodestoneInstruction == "Break Lumbridge teleport to Lumbridge")
env.backpack = {}
env:Changed()
env:Tick()
assert(
    not env:ItemTransition() and env.lodestoneInstruction == nil and env.collisionQueries > before,
    "removing an unconsumed tablet at its origin must replace the stale route"
)
env.routeEnd = nil
env.backpack = { env:Slot(8008) }
env:Changed()
env:Tick()
assert(env:ItemTransition(), "new item access must rerun an active native route")
env:SelectDestination(env.coordinate(3230, 3248, 0))
env:Tick()
before = env.collisionQueries
env.backpack = {}
env.player = env.coordinate(3219, 3248, 0)
env:Changed()
env:Tick(1)
env.eventCallbacks.routefinder_update_route()
assert(
    env.collisionQueries == before and env:ItemTransition() and env.lodestoneInstruction == nil,
    "physical landing after spending the last tablet must preserve walking"
)
env:ClearNativeRoute()

-- Charge changes, duplicates and transfers preserve effective keys.
env:ResetPosition()
env.backpack = { env:Slot(1712), env:Slot(1712) }
env:Changed()
env:SelectDestination(env.coordinate(3087, 3505, 0))
env:Tick()
before = env.collisionQueries
env.backpack, env.worn = {}, { env:Slot(1710) }
env:Changed()
env:Changed(202)
env:Tick(1)
assert(env.collisionQueries == before, "positive charge changes and backpack/worn transfers must not churn routes")
env:ClearNativeRoute()
env.backpack, env.worn = { env:Slot(44542), env:Slot(2566) }, {}
assert(env.callbacks.onPassageReadyChanged == nil, "Passage charges are assumed without a readiness callback")
env:Changed()
env:SelectDestination(env.coordinate(2442, 3098, 0))
env:Tick()
assert(env.lodestoneInstruction == "Use Ring of duelling to Castle Wars")
assert(
    env.instructionObjectID == 2566 and env.instructionSpriteID == nil,
    "native item suggestions must retain the jewellery object sprite"
)
env.backpack = { env:Slot(44542) }
env.callbacks.onPassageSlotChanged(1, 2, "ring_of_duelling")
env:Changed()
env:Tick()
assert(env.lodestoneInstruction == "Use Passage of the Abyss\n\nSlot 2: Ring of duelling to Castle Wars")
assert(
    env.instructionObjectID == 44542 and env.instructionSpriteID == nil,
    "Passage suggestions must show the Passage object rather than its stored jewellery"
)
assert(env.callbacks.onPassageSlotChanged(1, 3, "ring_of_duelling") == false)
assert(
    env.callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling"
        and env.callbacks.getItemTeleportSettings().passages[1].slots[3] == ""
)
assert(
    env.callbacks.onPassageColourChanged(2, "red") == false,
    "two indistinguishable colours must not silently borrow another Passage's layout"
)
assert(env.callbacks.getItemTeleportSettings().passages[2].colour == "purple")
env.callbacks.onItemTeleportsChanged(false)
env:Tick()
assert(env.callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling")
env.callbacks.onItemTeleportsChanged(true)
env:Tick()
assert(env:ItemTransition())
env.characterName = "Character B"
env:Tick(1)
assert(
    env.callbacks.getItemTeleportSettings().passages[1].slots[2] == ""
        and env.callbacks.getItemTeleportSettings().passages[2].slots[6] == ""
)
env.callbacks.onPassageColourChanged(2, "green")
env.callbacks.onPassageSlotChanged(2, 6, "amulet_of_glory")
env.characterName = "Character A"
env:Tick(1)
assert(
    env.callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling"
        and env.callbacks.getItemTeleportSettings().passages[2].colour == "purple"
        and env.callbacks.getItemTeleportSettings().passages[2].slots[6] == ""
)
env.characterName = ""
env:Tick(1)
assert(not env.callbacks.hasItemTeleportCharacter())
assert(env.callbacks.onPassageColourChanged(1, "green") == false)
env.callbacks.onPassageSlotChanged(1, 2, "")
env.characterName = "Character A"
env:Tick(1)
assert(
    env.callbacks.getItemTeleportSettings().passages[1].colour == "red"
        and env.callbacks.getItemTeleportSettings().passages[1].slots[2] == "ring_of_duelling",
    "logout edits must not save to the previous character"
)
env.persistentValues["itemTeleportSettings:Legacy"] = {
    passages = {
        purple = { ready = false, slots = { "", "ring_of_duelling", "", "", "", "" } },
        yellow = { ready = false, slots = { "", "", "", "", "", "amulet_of_glory" } },
    },
}
env.characterName = "Legacy"
env:Tick(1)
local migrated = env.callbacks.getItemTeleportSettings()
assert(
    #migrated.passages == 2
        and migrated.passages[1].colour == "purple"
        and migrated.passages[1].slots[2] == "ring_of_duelling"
        and migrated.passages[2].colour == "yellow"
        and migrated.passages[2].slots[6] == "amulet_of_glory",
    "existing per-character colour profiles must migrate into the two item editors"
)
env.callbacks.onPassageSlotChanged(1, 3, "combat_bracelet")
assert(
    env.persistentValues["itemTeleportSettings:Legacy"].passages[1].ready == nil,
    "saving migrated profiles must discard obsolete charge-readiness state"
)
env.characterName = "Character A"
env:Tick(1)
env:ClearNativeRoute()
env:RestoreItems()
print("main item_access tests passed")

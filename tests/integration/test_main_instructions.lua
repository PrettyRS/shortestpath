package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/integration/main_fixture").new()
env.callbacks.onOrthenDevicesChanged(false)
env.callbacks.onMagicCarpetsChanged(false)
env:WarmPlanner()
env.player = env.coordinate(3213, 3376, 0)
env:SelectDestination(env.coordinate(3230, 3220, 0))
for _ = 1, 3 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(env.lodestoneInstruction == "Lumbridge", "the tile overlay should identify the lodestone to use")
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "remote post-teleport breadcrumbs must remain outside the local radius")

local beforeLodestoneLandingQueries = env.collisionQueries
env.player = env.coordinate(3232, 3221, 0)
env.eventCallbacks.routefinder_update_route()
env.eventCallbacks.routefinder_advance_route()
assert(
    env.collisionQueries == beforeLodestoneLandingQueries,
    "arriving within range must clear without recalculating the route"
)
assert(env.lodestoneInstruction == nil, "the lodestone overlay should clear after landing")
env.drawn = {}
env.eventCallbacks.routefinder_draw_breadcrumbs()
assert(#env.drawn == 0, "arrival within three tiles should remove remaining breadcrumbs")

env.player = env.coordinate(3104, 3298, 0)
env:SelectDestination(env.coordinate(2580, 3853, 0))
for _ = 1, 512 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(
    env.lodestoneInstruction == "Fremennik Province",
    "a chained boat route should first instruct the remote lodestone teleport"
)
env.player = env.coordinate(2711, 3677, 0)
env.eventCallbacks.routefinder_update_route()
assert(env.lodestoneInstruction == nil, "the boat interaction should remain hidden while the dock is far away")
env.player = env.coordinate(2636, 3693, 0)
env.eventCallbacks.routefinder_update_route()
assert(env.lodestoneInstruction == nil, "the boat interaction should remain hidden seven tiles from the NPC")
env.player = env.coordinate(2635, 3693, 0)
env.eventCallbacks.routefinder_update_route()
assert(
    env.lodestoneInstruction == "Travel with the Sailor to Miscellania",
    "the boat interaction should appear within six tiles of the NPC"
)

env:ClearNativeRoute()
local originalQuests = config.Quest
config.Quest = {
    { name = "Tree Gnome Village", hasStartedQuest = true, hasFinishedQuest = true },
    { name = "The Path of Glouphrie", hasStartedQuest = true, hasFinishedQuest = true },
    { name = "A Fairy Tale III - Battle at Ork's Rift", hasStartedQuest = true, hasFinishedQuest = true },
}
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(true)
env.player = env.coordinate(2730, 3351, 0)
env:SelectDestination(env.coordinate(2705, 3576, 0))
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(env.lodestoneInstruction == nil, "the fairy-ring interaction should remain hidden ten tiles from the ring")
env.player = env.coordinate(2734, 3351, 0)
env.eventCallbacks.routefinder_update_route()
assert(
    env.lodestoneInstruction == "Use fairy ring CJR to travel to Sinclair Mansion east",
    "the fairy-ring interaction should appear within six tiles of the ring"
)

env:ClearNativeRoute()
env.callbacks.onFairyRingsChanged(false)
env.callbacks.onSpiritTreesChanged(true)
env.player = env.coordinate(3185, 3511, 0)
env:SelectDestination(env.coordinate(2542, 3169, 0))
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
env.player = env.coordinate(3192, 3511, 0)
env.eventCallbacks.routefinder_update_route()
assert(env.lodestoneInstruction == nil, "the spirit-tree interaction should remain hidden seven tiles from the tree")
env.player = env.coordinate(3191, 3511, 0)
env.eventCallbacks.routefinder_update_route()
assert(
    env.lodestoneInstruction == "Travel through the spirit tree to Tree Gnome Village",
    "the spirit-tree interaction should appear within six tiles of the tree"
)

env:ClearNativeRoute()
config.Quest = originalQuests
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.callbacks.onLodestonesChanged(false)
env.callbacks.onSpellbookTeleportsChanged(false)
env.callbacks.onBoatTransportsChanged(false)
env.callbacks.onSpiritTreesChanged(false)
env.callbacks.onFairyRingsChanged(false)
env.player = env.coordinate(3437, 3458, 0)
env:SelectDestination(env.coordinate(3431, 3328, 0))
for _ = 1, 32 do
    env.eventCallbacks.routefinder_advance_route()
end
assert(env.lodestoneInstruction == nil, "the swamp-gate Quick travel instruction should remain hidden seven tiles away")
env.player = env.coordinate(3438, 3458, 0)
env.eventCallbacks.routefinder_update_route()
assert(
    env.lodestoneInstruction == "Right-click the swamp gate and choose Quick travel",
    "the swamp-gate Quick travel instruction should appear within six tiles"
)
print("main instructions tests passed")

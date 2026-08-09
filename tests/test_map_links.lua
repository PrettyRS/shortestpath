package.path = "./?.lua;./?/init.lua;" .. package.path

local MapLinks = require("src/map_links")
local LinkRequirements = require("src/link_requirements")
local FairyRings = require("src/transports/fairy_rings")

local lockedRequirements = LinkRequirements.Read({ VarPlayer = {
    FOLLOWER_FOOD_TRACK_2 = { value = 1067466368 },
} })
local unlockedRequirements = LinkRequirements.Read({ VarPlayer = {
    FOLLOWER_FOOD_TRACK_2 = { value = 2141208192 },
} })
assert(not lockedRequirements.templeTrekkingRewardShortcut
    and unlockedRequirements.templeTrekkingRewardShortcut,
    "declarative variable masks should detect link requirement changes")
local incompleteQuestRequirements = LinkRequirements.Read(nil, {
    completedQuests = {},
})
local completeQuestRequirements = LinkRequirements.Read(nil, {
    completedQuests = { ["Ghosts Ahoy"] = true },
})
assert(not incompleteQuestRequirements.ghostsAhoyCompleted
    and incompleteQuestRequirements.ghostsAhoyIncomplete
    and completeQuestRequirements.ghostsAhoyCompleted
    and not completeQuestRequirements.ghostsAhoyIncomplete,
    "declarative quest requirements should detect completed quests")
local activeQuestRequirements = LinkRequirements.Read(nil, {
    startedQuests = { ["Ghosts Ahoy"] = true },
    completedQuests = {},
})
assert(activeQuestRequirements.ghostsAhoyIncomplete,
    "an active Ghosts Ahoy quest should still require the barrier toll")

assert(MapLinks.FeatureAt(2925, 3259, 0) == "0_15884")
assert(MapLinks.FeatureAt(2926, 3258, 1) == "1_9099")
assert(MapLinks.FeatureAt(3305, 3503, 0)
        == MapLinks.FeatureAt(3305, 3492, 0),
    "Fort Forinthry should share the surrounding walkable feature")
assert(MapLinks.FeatureAt(5519, 2207, 0) == "0_27537"
    and MapLinks.FeatureAt(1119, 206, 1) ~= nil
    and MapLinks.FeatureAt(1119, 206, 1)
        == MapLinks.FeatureAt(1119, 203, 1)
    and MapLinks.FeatureAt(1119, 206, 1)
        == MapLinks.FeatureAt(1126, 204, 1)
    and MapLinks.FeatureAt(1119, 206, 0) == nil
    and MapLinks.FeatureAt(1119, 206, 2) == nil
    and MapLinks.FeatureAt(1119, 206, 3) == nil,
    "the level-1 Moksha landing, exit object, and device need one stable graph feature")

local isolatedFairyRingRegions = {
    BJQ = true, -- Ancient Cavern has no collision or feature raster.
    BJS = true, -- The Lost Grove ring is outside its collision footprint.
    BKS = true, -- Havenhythe source-world zone has collision only.
    DJS = true, -- The Prifddinas ring has a larger unlabelled footprint.
    DLP = true, -- Amberfell source-world zone has collision only.
    AIS = true, -- Naragi is an isolated destination-only instance.
    BLQ = true, -- Yu'biusk is an isolated destination-only instance.
}
local adjacentFeaturelessRings = 0
for _, ring in ipairs(FairyRings.destinations) do
    if not isolatedFairyRingRegions[ring.code]
        and not MapLinks.FeatureAt(ring.x, ring.z, ring.level) then
        local adjacentFeature
        for dx = -2, 2 do
            for dz = -2, 2 do
                adjacentFeature = adjacentFeature or MapLinks.FeatureAt(
                    ring.x + dx, ring.z + dz, ring.level)
            end
        end
        assert(adjacentFeature,
            ring.code .. " should resolve from its object tile to the surrounding surface")
        adjacentFeaturelessRings = adjacentFeaturelessRings + 1
    end
end
assert(adjacentFeaturelessRings >= 40,
    "the shared featureless-endpoint rule should cover the ordinary fairy-ring network")

local warmSteps = 0
local mapLinksReady = false
repeat
    warmSteps = warmSteps + 1
    mapLinksReady = MapLinks.WarmStep(64)
until mapLinksReady
assert(warmSteps > 1,
    "the map-link graph should support incremental warm-up across logic frames")

local mokshaEntrancePlan = assert(
    MapLinks.FindPlan(5518, 2206, 0, 1126, 204, 1))
assert(#mokshaEntrancePlan == 1
    and mokshaEntrancePlan[1].kind
        == "Climb-down Moksha ritual site stairs",
    "the Anachronia surface should connect into the Moksha ritual site")
local mokshaExitPlan = assert(
    MapLinks.FindPlan(1126, 204, 1, 5518, 2206, 0))
assert(#mokshaExitPlan == 1
    and mokshaExitPlan[1].kind == "Climb-up Moksha ritual site stairs"
    and mokshaExitPlan[1].originX == 1119
    and mokshaExitPlan[1].originZ == 203
    and mokshaExitPlan[1].originLevel == 1,
    "the Moksha ritual site should connect back to Anachronia")

local ladderPlan = assert(MapLinks.FindPlan(2925, 3259, 0, 2926, 3258, 1))
assert(#ladderPlan == 1, "adjacent floors should use one ladder link")
assert(ladderPlan[1].kind:find("Ladder"))
assert(ladderPlan[1].originLevel == 0 and ladderPlan[1].destinationLevel == 1)

local cavePlan = assert(MapLinks.FindPlan(2879, 3573, 0, 2208, 4368, 0))
assert(#cavePlan == 1, "the dungeon should use one entrance link")
assert(cavePlan[1].kind == "Dungeon entrances")

local jhallanEntranceFeature = MapLinks.FeatureAt(2840, 10360, 0)
assert(jhallanEntranceFeature ~= nil
    and MapLinks.FeatureAt(2840, 10361, 0) == jhallanEntranceFeature,
    "Jhallan's featureless instance entrance should have a stable graph anchor")
local jhallanEntrancePlan = assert(
    MapLinks.FindPlan(2866, 3927, 0, 2855, 10323, 0)
)
assert(#jhallanEntrancePlan == 1
    and jhallanEntrancePlan[1].kind == "Enter Jhallan's resting place",
    "Jhallan's resting place should be reachable through its surface entrance")
local jhallanExitPlan = assert(
    MapLinks.FindPlan(2840, 10361, 0, 2866, 3927, 0)
)
assert(#jhallanExitPlan == 1
    and jhallanExitPlan[1].kind == "Exit Jhallan's resting place",
    "Jhallan's resting place should connect back to its surface entrance")

local sheetCavePlan = assert(MapLinks.FindPlan(2627, 3391, 0, 2619, 9797, 0))
assert(#sheetCavePlan == 1, "Mej's live-sheet cave entrance should join both regions")
assert(sheetCavePlan[1].kind:find("Cave Entrance", 1, true))

local featurelessPlan = assert(MapLinks.FindPlan(2627, 3391, 0, 2788, 9817, 0))
assert(#featurelessPlan >= 1,
    "a featureless destination should still choose the closest reachable transport landing")

local grandTreeFirstFloor = assert(MapLinks.FindPlan(2465, 3494, 0, 2465, 3494, 1))
assert(#grandTreeFirstFloor == 1
    and grandTreeFirstFloor[1].kind == "Grand Tree ladder",
    "the Grand Tree ground floor should connect to its first floor")
local grandTreeSecondFloor = assert(MapLinks.FindPlan(2465, 3494, 0, 2465, 3494, 2))
assert(#grandTreeSecondFloor == 2,
    "the Grand Tree ground floor should connect through to its second floor")

local outsideGrandTreeFirstFloor = assert(
    MapLinks.FindPlan(2465, 3491, 0, 2465, 3494, 1)
)
assert(#outsideGrandTreeFirstFloor == 2
    and outsideGrandTreeFirstFloor[1].kind == "Grand Tree entrance"
    and outsideGrandTreeFirstFloor[2].kind == "Grand Tree ladder",
    "the surface outside the Grand Tree should connect through its door to floor one")
local outsideGrandTreeSecondFloor = assert(
    MapLinks.FindPlan(2465, 3491, 0, 2465, 3494, 2)
)
assert(#outsideGrandTreeSecondFloor == 3,
    "the surface outside the Grand Tree should connect through to floor two")

local traversableTreeBridge = assert(
    MapLinks.FindPlan(3503, 3425, 0, 3502, 3432, 0)
)
assert(#traversableTreeBridge == 1
    and traversableTreeBridge[1].kind == "Traversable tree bridge",
    "the Mort Myre traversable tree bridge should connect both swamp banks")
local traversableTreeBridgeReverse = assert(
    MapLinks.FindPlan(3502, 3432, 0, 3503, 3425, 0)
)
assert(#traversableTreeBridgeReverse == 1
    and traversableTreeBridgeReverse[1].kind == "Traversable tree bridge",
    "the Mort Myre traversable tree bridge should work in both directions")

local swampBoat = assert(
    MapLinks.FindPlan(3522, 3285, 0, 3499, 3380, 0)
)
assert(#swampBoat == 1 and swampBoat[1].kind == "Swamp Boat",
    "the Swamp Boat should connect the southern and northern jetties")
local swampBoatReverse = assert(
    MapLinks.FindPlan(3499, 3380, 0, 3522, 3285, 0)
)
assert(#swampBoatReverse == 1
    and swampBoatReverse[1].kind == "Swamp Boat",
    "the Swamp Boat should work in both directions")

local meiyerditchDockRoute = assert(
    MapLinks.FindPlan(3605, 3161, 1, 3588, 3173, 0)
)
assert(#meiyerditchDockRoute == 3
    and meiyerditchDockRoute[1].kind == "Jump-onto Rock"
    and meiyerditchDockRoute[2].kind == "Climb-up Rock"
    and meiyerditchDockRoute[3].kind == "Climb-down Floor",
    "the Meiyerditch boat landing should connect through its required obstacles")
assert(MapLinks.FeatureAt(3601, 3163, 1)
        == MapLinks.FeatureAt(3590, 3173, 1),
    "the omitted Meiyerditch dock walkway should infer one collision component")

local meiyerditchRooftopRoute = assert(
    MapLinks.FindPlan(3594, 3223, 0, 3639, 3258, 0)
)
local sawShelf, sawFloorboards, sawWall = false, false, false
for _, link in ipairs(meiyerditchRooftopRoute) do
    sawShelf = sawShelf or link.kind:find("Shelf", 1, true) ~= nil
    sawFloorboards = sawFloorboards
        or link.kind:find("Floorboards", 1, true) ~= nil
    sawWall = sawWall or link.kind:find("Wall", 1, true) ~= nil
end
assert(sawShelf and sawFloorboards and sawWall,
    "routing across Meiyerditch should use its rooftop agility obstacles")

local portPhasmatysGangplank = assert(
    MapLinks.FindPlan(3709, 3496, 0, 3712, 3496, 1)
)
assert(#portPhasmatysGangplank == 1
    and portPhasmatysGangplank[1].kind == "Board Gangplank",
    "Bill Teach's Port Phasmatys ship should be reachable by gangplank")
local mosLeHarmlessGangplank = assert(
    MapLinks.FindPlan(3684, 2950, 1, 3684, 2953, 0)
)
assert(#mosLeHarmlessGangplank == 1
    and mosLeHarmlessGangplank[1].kind == "Cross Gangplank",
    "Bill Teach's Mos Le'Harmless ship should connect back to its dock")
local obsoletePiratePeteLink = MapLinks.FindPlan(
    3681, 3536, 0, 2162, 5114, 1)
assert(obsoletePiratePeteLink == nil,
    "Pirate Pete must not remain available as an unconditional dungeon link")
local braindeathPlayerFeature = MapLinks.FeatureAt(2164, 5085, 0)
assert(braindeathPlayerFeature ~= nil
    and MapLinks.FeatureAt(2150, 5076, 0) == braindeathPlayerFeature,
    "Braindeath Island's omitted ground component should be inferred")
local braindeathLocalPlan = assert(
    MapLinks.FindPlan(2164, 5085, 0, 2150, 5076, 0)
)
assert(#braindeathLocalPlan == 0,
    "local Braindeath Island destinations should remain direct walking routes")
local braindeathBreweryPlan = assert(
    MapLinks.FindPlan(2162, 5114, 1, 2152, 5076, 0)
)
assert(#braindeathBreweryPlan == 2
    and braindeathBreweryPlan[1].kind == "Climb-down Brewery stairs"
    and braindeathBreweryPlan[2].kind == "Open Brewery gate",
    "the brewery landing should connect through its stairs and yard gate")
assert(MapLinks.FeatureAt(2120, 5098, 0)
        == MapLinks.FeatureAt(2120, 5099, 0),
    "the Braindeath Island gate collision override should unify both sides")

assert(MapLinks.FeatureAt(3480, 9836, 0)
        == MapLinks.FeatureAt(3480, 9837, 0),
    "a collision override should unify the map regions on both sides")
local lockedTempleTrekkingShortcut = assert(
    MapLinks.FindPlan(3494, 3465, 0, 3519, 3285, 0)
)
for _, link in ipairs(lockedTempleTrekkingShortcut) do
    assert(not (link.originX == 3494 and link.originZ == 3465
            and link.destinationX == 3519 and link.destinationZ == 3285),
        "the Temple Trekking reward shortcut must fail closed")
end
local unlockedTempleTrekkingShortcut = assert(MapLinks.FindPlan(
    3494, 3465, 0, 3519, 3285, 0,
    { linkRequirements = { templeTrekkingRewardShortcut = true } }
))
assert(#unlockedTempleTrekkingShortcut == 1
    and unlockedTempleTrekkingShortcut[1].originX == 3494
    and unlockedTempleTrekkingShortcut[1].originZ == 3465
    and unlockedTempleTrekkingShortcut[1].destinationX == 3519
    and unlockedTempleTrekkingShortcut[1].destinationZ == 3285,
    "the unlocked Temple Trekking reward shortcut should be routable")
local swampGateQuickTravel = assert(
    MapLinks.FindPlan(3444, 3458, 0, 3431, 3328, 0)
)
assert(#swampGateQuickTravel == 1
    and swampGateQuickTravel[1].instruction
        == "Right-click the swamp gate and choose Quick travel"
    and swampGateQuickTravel[1].interactionRadius == 6,
    "the swamp-gate shortcut should carry its proximity instruction")
local paidPhasmatysPlan = assert(MapLinks.FindPlan(
    3659, 3509, 0, 3659, 3507, 0,
    { linkRequirements = incompleteQuestRequirements }
))
assert(#paidPhasmatysPlan == 1
    and paidPhasmatysPlan[1].kind
        == "Pay-toll (2 Ecto-tokens) at Energy barrier"
    and paidPhasmatysPlan[1].instruction
        == "Choose Pay-toll (2 Ecto-tokens) on the energy barrier"
    and paidPhasmatysPlan[1].interactionRadius == 6,
    "Port Phasmatys barriers should offer paid passage before Ghosts Ahoy")
local unlockedPhasmatysPlan = assert(MapLinks.FindPlan(
    3659, 3509, 0, 3659, 3507, 0,
    { linkRequirements = completeQuestRequirements }
))
assert(#unlockedPhasmatysPlan == 1
    and unlockedPhasmatysPlan[1].kind == "Pass Energy barrier",
    "Port Phasmatys barriers should connect their regions after Ghosts Ahoy")
local mortMyreFromSouthTunnel = assert(
    MapLinks.FindPlan(3479, 9835, 0, 3510, 3280, 0)
)
assert(#mortMyreFromSouthTunnel >= 1
    and mortMyreFromSouthTunnel[1].originX == 3500
    and mortMyreFromSouthTunnel[1].originZ == 9811
    and mortMyreFromSouthTunnel[1].destinationX == 3509
    and mortMyreFromSouthTunnel[1].destinationZ == 3448,
    "routing from the southern Canifis tunnel should use its southern doors")

local batchPlans = MapLinks.FindPlansToTargets(
    { x = 2465, z = 3491, level = 0 },
    {
        { x = 2465, z = 3494, level = 1 },
        { x = 2465, z = 3494, level = 2 },
    })
assert(batchPlans[1].plan and #batchPlans[1].plan == 2
    and batchPlans[2].plan and #batchPlans[2].plan == 3,
    "batch map-link planning should preserve each destination's best plan")
local nearerFloorOneSource = {
    x = 2465, z = 3494, level = 0, cost = 1, name = "nearer",
}
local multiSourcePlans = MapLinks.FindPlansToTargets(
    {
        { x = 2925, z = 3259, level = 0, cost = 100, name = "farther" },
        nearerFloorOneSource,
    },
    { { x = 2465, z = 3494, level = 1 } })
assert(multiSourcePlans[1].source == nearerFloorOneSource
    and #multiSourcePlans[1].plan == 1,
    "batch map-link planning should report the best of multiple sources")

print("map link tests passed")

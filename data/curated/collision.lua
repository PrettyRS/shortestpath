-- See README.md ("Contributing Missing Traversable Objects") before adding or editing conditional entries.
return {
    always = {
        { 3652, 1589, 0, 3661, 1589, 0, "Amberfell bridge" },
        { 3480, 9836, 0, 3480, 9837, 0, "Canifis tunnel fake wall" },
        { 2120, 5098, 0, 2120, 5099, 0, "Braindeath Island gate" },
        { 2840, 10361, 0, 2841, 10361, 0, "Jhallan cave entrance" },
    },

    conditional = {
        { 3659, 3509, 0, 3659, 3507, 0, "Port Phasmatys north barrier", "ghostsAhoyCompleted" },
        { 3660, 3509, 0, 3660, 3507, 0, "Port Phasmatys north barrier", "ghostsAhoyCompleted" },
        { 3651, 3486, 0, 3653, 3486, 0, "Port Phasmatys west barrier", "ghostsAhoyCompleted" },
        { 3651, 3485, 0, 3653, 3485, 0, "Port Phasmatys west barrier", "ghostsAhoyCompleted" },
        { 3669, 3452, 0, 3669, 3454, 0, "Port Phasmatys south barrier", "ghostsAhoyCompleted" },
        { 3670, 3452, 0, 3670, 3454, 0, "Port Phasmatys south barrier", "ghostsAhoyCompleted" },

        -- Guild doors and gates.
        { 3191, 3362, 0, 3191, 3363, 0, "Champions' Guild door", "championsGuild" },
        { 2935, 3291, 0, 2935, 3292, 0, "Crafting Guild door", "craftingGuild" },
        { 2937, 3272, 0, 2938, 3272, 0, "Crafting Guild door", "craftingGuild" },
        { 2584, 3087, 0, 2585, 3087, 0, "Magic Guild door", "magicGuild" },
        { 2584, 3088, 0, 2585, 3088, 0, "Magic Guild door", "magicGuild" },
        { 2596, 3087, 0, 2597, 3087, 0, "Magic Guild door", "magicGuild" },
        { 2596, 3088, 0, 2597, 3088, 0, "Magic Guild door", "magicGuild" },
        { 2613, 3386, 0, 2613, 3387, 0, "Fishing Guild gate", "fishingGuild" },
        { 2614, 3386, 0, 2614, 3387, 0, "Fishing Guild gate", "fishingGuild" },
        { 2613, 3395, 0, 2613, 3396, 0, "Fishing Guild door", "fishingGuild" },
        { 2614, 3395, 0, 2614, 3396, 0, "Fishing Guild door", "fishingGuild" },
        { 2876, 3542, 0, 2877, 3542, 0, "Warriors' Guild door", "warriorsGuild" },
        { 2728, 3349, 0, 2728, 3350, 0, "Legends' Guild gate", "legendsQuestStarted" },
        { 2729, 3349, 0, 2729, 3350, 0, "Legends' Guild gate", "legendsQuestStarted" },
        { 2728, 3373, 0, 2728, 3374, 0, "Legends' Guild door", "legendsGuild" },
        { 2729, 3373, 0, 2729, 3374, 0, "Legends' Guild door", "legendsGuild" },

        -- Quest-gated gates, doors, and fences.
        { 2867, 2952, 0, 2868, 2952, 0, "Shilo Village wooden gate", "shiloVillageCompleted" },
        { 2867, 2953, 0, 2868, 2953, 0, "Shilo Village wooden gate", "shiloVillageCompleted" },
        { 2874, 2952, 0, 2875, 2952, 0, "Shilo Village metal gate", "shiloVillageCompleted" },
        { 2874, 2953, 0, 2875, 2953, 0, "Shilo Village metal gate", "shiloVillageCompleted" },
        { 2876, 2952, 0, 2880, 2952, 0, "Shilo Village broken cart", "shiloVillageCompleted" },
        { 2343, 3662, 0, 2343, 3663, 0, "Piscatoris colony gate", "swanSongCompleted" },
        { 2344, 3662, 0, 2344, 3663, 0, "Piscatoris colony gate", "swanSongCompleted" },
        { 2549, 3027, 0, 2549, 3028, 0, "Gu'Tanoth city gate", "watchtowerStarted" },
        { 2550, 3027, 0, 2550, 3028, 0, "Gu'Tanoth city gate", "watchtowerStarted" },
        { 2522, 3375, 0, 2523, 3375, 0, "Combat Training Camp loose railing", "biohazardStarted" },
        { 2541, 3331, 0, 2542, 3331, 0, "Ardougne fence", "biohazardStarted" },
        { 3622, 3364, 0, 3623, 3364, 0, "Darkmeyer Arboretum door", "branchesOfDarkmeyerStarted" },
        { 3622, 3365, 0, 3623, 3365, 0, "Darkmeyer Arboretum door", "branchesOfDarkmeyerStarted" },
        { 3632, 3364, 0, 3633, 3364, 0, "Darkmeyer Arboretum door", "branchesOfDarkmeyerStarted" },
        { 3632, 3365, 0, 3633, 3365, 0, "Darkmeyer Arboretum door", "branchesOfDarkmeyerStarted" },
        { 3606, 3341, 0, 3607, 3341, 0, "Darkmeyer metal door", "branchesOfDarkmeyerStarted" },
        { 3606, 3342, 0, 3607, 3342, 0, "Darkmeyer metal door", "branchesOfDarkmeyerStarted" },
        { 3613, 3341, 0, 3614, 3341, 0, "Darkmeyer metal door", "branchesOfDarkmeyerStarted" },
        { 3613, 3342, 0, 3614, 3342, 0, "Darkmeyer metal door", "branchesOfDarkmeyerStarted" },

        -- Agility-gated stile.
        { 2379, 3467, 0, 2381, 3467, 0, "Tree Gnome Stronghold river stile", "agility61" },

        -- Temporary smoke test passage (do not merge).
        { 3222, 3220, 0, 3222, 3221, 0, "Smoke test Lumbridge courtyard", "smokeTestPreviewGate" },
    },
}

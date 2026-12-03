return {
    additions = {
        {
            "0_27537", 5519, 2207, 0,
            "1_override_moksha_ritual_site_entrance", 1119, 206, 1,
            "Climb-down Moksha ritual site stairs",
        },
        {
            "1_override_moksha_ritual_site_entrance", 1119, 203, 1,
            "0_27537", 5519, 2207, 0,
            "Climb-up Moksha ritual site stairs",
        },
        { "0_11221", 2465, 3491, 0, "0_11976", 2465, 3493, 0, "Grand Tree entrance" },
        { "0_11976", 2465, 3493, 0, "0_11221", 2465, 3491, 0, "Grand Tree entrance" },
        { "0_11976", 2466, 3495, 0, "1_6583", 2466, 3495, 1, "Grand Tree ladder" },
        { "1_6583", 2466, 3495, 1, "0_11976", 2466, 3495, 0, "Grand Tree ladder" },
        { "0_20102", 3503, 3425, 0, "0_20102", 3502, 3432, 0, "Traversable tree bridge" },
        { "0_20102", 3502, 3432, 0, "0_20102", 3503, 3425, 0, "Traversable tree bridge" },
        { "0_20102", 3522, 3285, 0, "0_20102", 3499, 3380, 0, "Swamp Boat" },
        { "0_20102", 3499, 3380, 0, "0_20102", 3522, 3285, 0, "Swamp Boat" },
    },

    suppressions = {
        -- Balancing the Stronghold course log is slower than walking around it.
        { 2474, 3429, 0, 2474, 3436, 0 },
        { 2474, 3436, 0, 2474, 3429, 0 },
        { 3603, 3222, 0, 3603, 3222, 1 },
        { 3603, 3222, 1, 3603, 3222, 0 },
        { 3622, 3218, 0, 3622, 3218, 1 },
        { 3622, 3218, 1, 3622, 3218, 0 },
        { 3681, 3536, 0, 2162, 5114, 1 },
        { 2162, 5114, 1, 3681, 3536, 0 },
    },

    metadata = {
        {
            originX = 3494,
            originZ = 3465,
            originLevel = 0,
            destinationX = 3519,
            destinationZ = 3285,
            destinationLevel = 0,
            requirement = "templeTrekkingRewardShortcut",
        },
        {
            originX = 3444,
            originZ = 3458,
            originLevel = 0,
            destinationX = 3431,
            destinationZ = 3328,
            destinationLevel = 0,
            instruction = "Right-click the swamp gate and choose Quick travel",
            interactionRadius = 6,
        },
    },
}

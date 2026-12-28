return {
    aliases = {
        { "0_19572", "0_15884" },
        { "0_17905", "0_15884" },
        { "0_override_moksha_surface_entrance_entrance", "0_27537" },
        -- DJS's western rim connects through the ring centre to the city.
        { "1_5079", "1_4942" },
    },

    -- Large regions are compiled offline into the ordinary feature raster.
    generatedRegions = {
        {
            id = "havenhythe",
            minX = 3328,
            maxX = 4159,
            minZ = 1280,
            maxZ = 1855,
            minLevel = 0,
            maxLevel = 3,
        },
    },

    regions = {
        {
            id = "moksha_surface_entrance",
            minX = 5519,
            maxX = 5519,
            minZ = 2207,
            maxZ = 2207,
            minLevel = 0,
            maxLevel = 0,
            points = {
                { x = 5519, z = 2207, level = 0, id = "entrance" },
            },
        },
        {
            id = "moksha_ritual_site",
            minX = 1099,
            maxX = 1139,
            minZ = 202,
            maxZ = 243,
            minLevel = 1,
            maxLevel = 1,
            points = {
                { x = 1119, z = 206, level = 1, id = "entrance" },
            },
        },
        {
            id = "jhallan_resting_place",
            minX = 2840,
            maxX = 2840,
            minZ = 10360,
            maxZ = 10361,
            minLevel = 0,
            maxLevel = 0,
            points = {
                { x = 2840, z = 10360, level = 0, id = "entrance" },
                { x = 2840, z = 10361, level = 0, id = "entrance" },
            },
        },
        {
            id = "meiyerditch",
            minX = 3584,
            maxX = 3647,
            minZ = 3136,
            maxZ = 3391,
            minLevel = 0,
            maxLevel = 3,
            points = {
                { x = 3605, z = 3161, level = 1, id = "dock" },
                { x = 3605, z = 3163, level = 1, id = "dock_rock" },
            },
        },
        {
            id = "bill_teach_port_phasmatys_ship",
            minX = 3712,
            maxX = 3712,
            minZ = 3496,
            maxZ = 3496,
            minLevel = 1,
            maxLevel = 1,
            points = {
                { x = 3712, z = 3496, level = 1, id = "deck" },
            },
        },
        {
            id = "bill_teach_mos_le_harmless_ship",
            minX = 3684,
            maxX = 3684,
            minZ = 2950,
            maxZ = 2950,
            minLevel = 1,
            maxLevel = 1,
            points = {
                { x = 3684, z = 2950, level = 1, id = "deck" },
            },
        },
        {
            id = "braindeath_island_ground",
            minX = 2112,
            maxX = 2175,
            minZ = 5056,
            maxZ = 5119,
            minLevel = 0,
            maxLevel = 0,
        },
    },
}

-- Runtime state used by map-link metadata.
return {
    {
        id = "templeTrekkingRewardShortcut",
        namespace = "VarPlayer",
        variable = "FOLLOWER_FOOD_TRACK_2",
        mask = 0x40000000,
        equals = 0x40000000,
    },
    {
        id = "ghostsAhoyCompleted",
        quest = "Ghosts Ahoy",
        questState = "completed",
    },
    {
        id = "ghostsAhoyIncomplete",
        quest = "Ghosts Ahoy",
        questState = "completed",
        negate = true,
    },
}

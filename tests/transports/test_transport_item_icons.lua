package.path = "./?.lua;./?/init.lua;" .. package.path

local ItemTeleports = require("src/transports/item_teleports")
local sources = ItemTeleports.GetSources({
    options = {
        useItemTeleports = true,
        availableItemTeleports = {
            ["item:amulet_of_glory:edgeville"] = true,
            ["item:lumbridge_teleport:lumbridge"] = true,
            ["passage:red:1:amulet_of_glory:edgeville"] = true,
            ["passage:green:2:amulet_of_glory:edgeville"] = true,
        },
    },
})

local byKey = {}
for _, source in ipairs(sources) do
    byKey[source.transport.itemTeleportKey] = source
end

assert(
    byKey["item:amulet_of_glory:edgeville"].transport.iconObjectID == 1706,
    "ordinary jewellery uses its family's first charged item, not the available variant"
)
assert(
    byKey["item:lumbridge_teleport:lumbridge"].transport.iconObjectID == 8008,
    "a consumable item teleport uses its own object icon"
)
assert(
    byKey["passage:red:1:amulet_of_glory:edgeville"].transport.iconObjectID == 44542,
    "a red Passage shows the Passage item instead of the stored amulet"
)
assert(
    byKey["passage:green:2:amulet_of_glory:edgeville"].transport.iconObjectID == 44544,
    "Passage icons follow their colour even when both slots use the same jewellery"
)

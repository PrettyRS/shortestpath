local ItemFixture = {}

function ItemFixture.Install(env)
    env.shortestPath.ClearPath()
    env:DefaultToggles(false)
    env.callbacks.onOrthenDevicesChanged(false)
    env.callbacks.onMagicCarpetsChanged(false)
    env.callbacks.onItemTeleportsChanged(true)
    env:WarmPlanner()
    local oldInventory, oldInvConfigs, oldMembers = Inventory, config.Inv, World.IsMembers
    config.Inv = { INV = { id = 101, configName = "inv" }, [202] = { id = 202, configName = "worn" } }
    env.backpack, env.worn, env.scans = {}, {}, 0
    Inventory = {
        Find = function(container)
            env.scans = env.scans + 1
            local containerID = type(container) == "table" and container.id or container
            local slots = containerID == 101 and env.backpack or env.worn
            return { isValid = true, slotCount = #slots, GetSlot = function(_, index) return slots[index] end }
        end,
    }
    World.IsMembers = function() return true end
    function env.Slot(_, itemID, count) return { obj = { id = itemID }, count = count or 1 } end
    function env:Changed(containerID)
        self.eventCallbacks.routefinder_item_inventory_updated({ inv = { id = containerID or 101 } })
    end
    function env:ResetPosition()
        self.player, self.routeEnd = self.coordinate(3213, 3376, 0), nil
    end
    function env:ItemTransition()
        for index, transition in pairs(self.mapTransitions or {}) do
            if transition.itemTeleportKey then return transition, index end
        end
    end
    function env:RestoreItems()
        Inventory, config.Inv, World.IsMembers = oldInventory, oldInvConfigs, oldMembers
        self.shortestPath.ClearPath()
    end
end

return ItemFixture

local Client = {}
function Client.Install(env)
    env.debugMessages = {}
    RouteDebug = {
        Log = function(_, message)
            env.debugMessages[#env.debugMessages + 1] = message
        end,
        Reset = function() end,
        Realtime = function() end,
        Recalculation = function() end,
    }
    env.mountedSettingsParents = {}
    env.collisionQueries = 0
    env.collisionOpen = true
    env.blockedTiles = {}
    env.forcedOpenTiles = {}
    env.failureMessages = {}
    env.destinationReachedCount = 0
    env.calculationIndicatorActive = false
    env.menuInspectionLogs = {}
    env.poiTrackingLogs = {}
    env.mapTreeReads = 0
    env.mapViewportQueries = 0
    env.selectorDiagnosticRequests = {}
    log = function(message)
        if message:find("[ShortestPath map inspect] ", 1, true) then
            env.menuInspectionLogs[#env.menuInspectionLogs + 1] = message
        end
        if message:lower():find("poi", 1, true) then
            env.poiTrackingLogs[#env.poiTrackingLogs + 1] = message
        end
    end
    Mouse = { GetPosition = function() return nil end }
    env.persistentValues = {
        mapDiagnosticLandmarks = false,
        mapDiagnosticMenu = true,
        mapDiagnosticTrace = "invalid",
    }
    PersistentDB = {
        GetBool = function(_, key) return env.persistentValues[key] end,
        SetBool = function(_, key, value)
            env.persistentValues[key] = value
            return true
        end,
        GetInt = function(_, key) return env.persistentValues[key] end,
        SetInt = function(_, key, value)
            env.persistentValues[key] = value
            return true
        end,
        GetStructuredData = function(_, key) return env.persistentValues[key] end,
        SetStructuredData = function(_, key, value)
            env.persistentValues[key] = value
            return true
        end,
    }
    function env.coordinate(x, z, level)
        return {
            x = x,
            z = z,
            level = level,
            mapSquareX = x // 64,
            mapSquareZ = z // 64,
            localX = x % 64,
            localZ = z % 64,
            ToPacked = function(self)
                return self.level * 200000000 + self.x * 16384 + self.z
            end,
        }
    end

    CoordGrid = {
        new = function(level, mapSquareX, mapSquareZ, localX, localZ)
            local value = env.coordinate(mapSquareX * 64 + localX, mapSquareZ * 64 + localZ, level)
            value.mapSquareX, value.mapSquareZ = mapSquareX, mapSquareZ
            value.localX, value.localZ = localX, localZ
            return value
        end,
    }

    CoordFine = {
        new = function(level, x, y, z)
            return { level = level, x = x, y = y, z = z }
        end,
    }
    env.hintAdds = 0
    HintList = {
        AddArrow = function(args)
            env.hintAdds = env.hintAdds + 1
            env.destinationArrow = args
            return true
        end,
        RemoveArrow = function(name)
            assert(
                env.destinationArrow and env.destinationArrow.name == name,
                "only the registered destination arrow may be removed"
            )
            env.destinationArrow = nil
        end,
    }

    env.player = env.coordinate(100, 100, 0)
    env.routeEnd = nil
    env.characterName = "Character A"
    Player = {
        IsAvailable = function() return true end,
        GetEntity = function()
            return {
                coordGrid = env.player,
                routeEnd = env.routeEnd,
                isValid = true,
                displayName = env.characterName,
            }
        end,
    }

    env.regionMode = false
    env.regionOffsetX = 0
    env.regionOffsetZ = 0
    env.regionSourceUnavailable = false
    World = {
        IsAvailable = function() return true end,
        IsRegion = function() return env.regionMode end,
        GetRegionSourceForCoordGrid = function(coord)
            if not env.regionMode or env.regionSourceUnavailable then return nil end
            local sourceX = coord.x - env.regionOffsetX
            local sourceZ = coord.z - env.regionOffsetZ
            return env.coordinate(sourceX - sourceX % 8, sourceZ - sourceZ % 8, coord.level)
        end,
    }

    env.eventCallbacks = {}
    local function eventType()
        return {
            Subscribe = function(name, callback) env.eventCallbacks[name] = callback end,
            Unsubscribe = function(name) env.eventCallbacks[name] = nil end,
        }
    end
    Event = {
        Logic = eventType(),
        ServerLogic = eventType(),
        Draw = eventType(),
        MiniMenuOpened = eventType(),
        MiniMenuReady = eventType(),
        KeyDown = eventType(),
        SettingsLayerReady = eventType(),
        InventoryAdded = eventType(),
        InventoryUpdated = eventType(),
        InventoryRemoved = eventType(),
    }
    GameKey = { F8 = 8 }
    ModifierKey = { CONTROL = 2, SHIFT = 1 }

    id = {
        Component = setmetatable({
            TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER = 1,
            WORLDMAP_V2__GAME_WORLD = 1421 << 16,
        }, {
            __pairs = function()
                return next,
                    {
                        [1] = "TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER",
                        [1421 << 16] = "WORLDMAP_V2__GAME_WORLD",
                    },
                    nil
            end,
        }),
    }
    id.VarClient = {}
    id.VarPlayer = {}
    id.Interface = {}
    var = {
        VarClient = { WORLDMAP_ZOOM = { value = 100 } },
        VarPlayer = {
            THAS_TELEPORT_HUBS_VAR1 = { value = (1 << 28) - 1 },
            THAS_TELEPORT_HUBS_VAR2 = { value = 1 },
            PLAYER_FORT_LODESTONE = { value = 1 },
            arch_research_orthen_portals_1_completed = { value = 1 },
            arch_research_orthen_portals_2_completed = { value = 1 },
            arch_research_orthen_portals_3_completed = { value = 1 },
        },
    }
    config = {
        Quest = {
            {
                name = "The Fremennik Trials",
                hasFinishedQuest = true,
            },
        },
    }
    ui = {
        ComponentType = {
            SPRITE = 1,
            LABEL = 2,
            LAYER = 3,
            PANEL = 4,
            GRID = 5,
            PAGED_LAYER = 6,
            PAGED_CAROUSEL = 7,
            GROUP_BOX = 8,
        },
        Interfaces = {
            GetComponent = function(_, componentID)
                if componentID == id.Component.WORLDMAP_V2__GAME_WORLD then
                    env.mapViewportQueries = env.mapViewportQueries + 1
                    return env.mapViewport
                end
                if componentID == id.Component.TOPLEVEL_V2_WINDOW_ABILITY_BOOK_MAGIC__ABILITIES_LAYER then
                    return {
                        IterateDynamicComponents = function(_, callback)
                            for _, name in ipairs({
                                "Camelot Teleport",
                                "Kandarin monastery Teleport",
                                "Home Teleport",
                            }) do
                                callback({
                                    rgba = 0xFFFFFFFF,
                                    spriteID = 1001,
                                    opConfig = {
                                        opBaseName = name,
                                        GetOpName = function(_, index)
                                            return index == 0 and "Cast" or ""
                                        end,
                                    },
                                }, false)
                            end
                        end,
                    }
                end
                return nil
            end,
        },
    }
    env.mapViewport = {
        interfaceID = 1421,
        staticID = 0,
        categoryID = -1,
        dynamicID = -1,
        type = ui.ComponentType.LAYER,
        xyGlobal = { x = 0, y = 32 },
        width = 3440,
        height = 1408,
        visibleGlobal = false,
        IterateStaticComponents = function() end,
        IterateDynamicComponents = function() end,
    }
end
return Client

local Modules = {}
function Modules.Install(env)
    package.loaded["src/ui"] = {
        new = function(value)
            env.callbacks = value
            return {
                MountSettings = function(_, parent)
                    env.mountedSettingsParents[#env.mountedSettingsParents + 1] = parent
                end,
                AdvanceLogicTick = function() end,
                RefreshItemTeleportSettings = function() end,
                ShowFailure = function(_, message)
                    env.failureMessages[#env.failureMessages + 1] = message
                end,
                ShowDestinationReached = function()
                    env.destinationReachedCount = env.destinationReachedCount + 1
                end,
                SetLodestoneInstruction = function(_, name, spriteID)
                    env.lodestoneInstruction = name
                    env.instructionObjectID, env.instructionSpriteID = nil, spriteID
                end,
                SetTransportInstruction = function(_, name, objectID, spriteID)
                    env.lodestoneInstruction = name
                    env.instructionObjectID, env.instructionSpriteID = objectID, spriteID
                end,
                ClearLodestoneInstruction = function()
                    env.lodestoneInstruction = nil
                    env.instructionObjectID, env.instructionSpriteID = nil, nil
                end,
                SetPlayerPosition = function(_, coordinate)
                    env.playerMarker = coordinate
                end,
                ClearPlayerPosition = function() env.playerMarker = nil end,
                SetPathCalculationActive = function(_, active)
                    env.calculationIndicatorActive = active
                end,
                SetMenuInspectionStatus = function(_, text) env.menuInspectionStatus = text end,
                Destroy = function() end,
            }
        end,
    }
    package.loaded["src/collision"] = {
        Flags = require("src/collision").Flags,
        TileData = function(x, z, level)
            return false, env.blockedTiles[level .. ":" .. x .. ":" .. z] and 1 or 0
        end,
        NewContext = function(mode, requirements)
            return { movementMode = mode, linkRequirements = requirements }
        end,
        StepTransition = function() return nil end,
        HasMapSquare = function() return true end,
        CanStep = function() return true end,
        NeighborMask = function(x, z, level)
            env.collisionQueries = env.collisionQueries + 1
            local tileKey = level .. ":" .. x .. ":" .. z
            if env.blockedTiles[tileKey] then return 0 end
            if env.forcedOpenTiles[tileKey] then return 0xFF end
            return env.collisionOpen and 0xFF or 0
        end,
    }

    env.drawn = {}
    env.drawnOptions = {}
    package.loaded["src/breadcrumb"] = {
        BeginFrame = function() end,
        Reset = function() end,
        Draw = function(options)
            env.drawn[#env.drawn + 1] = options.coordGrid
            env.drawnOptions[#env.drawnOptions + 1] = options
        end,
    }

    env.nativeMapDestroyed = false
    package.loaded["src/world_map"] = {
        new = function(onDestination)
            env.nativeMapSelect = onDestination
            return {
                GetDiagnostic = function(_, includeStatus, includeTrace)
                    env.selectorDiagnosticRequests[#env.selectorDiagnosticRequests + 1] =
                        { includeStatus, includeTrace }
                    local lines = {}
                    if includeStatus then lines[#lines + 1] = "fixture selector" end
                    if includeTrace then lines[#lines + 1] = "trace fixture" end
                    return table.concat(lines, "\n")
                end,
                SetPath = function(_, coordinate, route, transitions, cursor)
                    env.mapDestination, env.mapRoute, env.mapTransitions, env.mapCursor =
                        coordinate, route, transitions, cursor
                end,
                Destroy = function()
                    env.nativeMapDestroyed = true
                    env.nativeMapSelect = nil
                    env.mapDestination, env.mapRoute = nil, nil
                end,
            }
        end,
    }
end
return Modules

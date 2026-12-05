package.path = "./?.lua;./?/init.lua;" .. package.path
local env = require("tests/main_fixture").new()
assert(
    env.callbacks.getMapDiagnosticFilter("mapDiagnosticLandmarks") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticMenu") == true,
    "stored diagnostic choices must override defaults, including an explicitly disabled landmark filter"
)
assert(
    env.callbacks.getMapDiagnosticFilter("mapDiagnosticComponents") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticVariables") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticProjection") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticTrace") == false,
    "missing or invalid diagnostic preferences must use quiet category defaults"
)
env.callbacks.onMinimumTeleportDistanceChanged(1000)
assert(
    env.persistentValues.minimumTeleportDistance == 250,
    "the minimum teleport distance should be capped at 250 tiles"
)
env.callbacks.onMinimumTeleportDistanceChanged(100)
assert(env.persistentValues.minimumTeleportDistance == 100, "the minimum teleport distance should persist when changed")
env.callbacks.onMinimumTeleportDistanceChanged(0)
env.callbacks.onCharterShipsChanged(true)
assert(env.persistentValues.useCharterShips == true, "the charter-ship setting should persist when changed")
env.callbacks.onCharterShipsChanged(false)
env.callbacks.onFairyRingsChanged(false)
assert(env.persistentValues.useFairyRings == false, "the fairy-ring setting should persist when changed")
env.callbacks.onFairyRingsChanged(true)
local firstSettingsParent = { width = 420, height = 300 }
local secondSettingsParent = { width = 380, height = 250 }
assert(env.eventCallbacks.routefinder_mount_content == nil, "native content mounting must not be subscribed")
env.eventCallbacks.routefinder_mount_settings({ component = firstSettingsParent })
env.eventCallbacks.routefinder_mount_settings({ component = secondSettingsParent })
assert(
    #env.mountedSettingsParents == 2
        and env.mountedSettingsParents[1] == firstSettingsParent
        and env.mountedSettingsParents[2] == secondSettingsParent,
    "opening settings again must mount on the newly supplied native parent"
)
env.eventCallbacks.routefinder_update_route()
assert(
    env.playerMarker.x == 100 and env.playerMarker.z == 100 and env.playerMarker.level == 0,
    "the map marker should update even when no route is active"
)
env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticProjection", true)
env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticMenu", false)
env.callbacks.onMapDiagnosticFilterChanged("mapDiagnosticTrace", false)
PluginShutdown()
env:Reload()
assert(
    env.callbacks.getMapDiagnosticFilter("mapDiagnosticLandmarks") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticProjection") == true
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticTrace") == false
        and env.callbacks.getMapDiagnosticFilter("mapDiagnosticMenu") == false,
    "plugin reload must restore enabled and disabled console filters from persistent settings"
)
PluginShutdown()
print("main settings tests passed")

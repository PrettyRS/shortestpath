std = "lua54"
max_line_length = false -- StyLua owns wrapping.
max_cyclomatic_complexity = false
exclude_files = { "data/generated/**", ".cache/**" }

local host_globals = {
    "audio", "config", "Event", "game", "GameKey", "id", "Keyboard", "log",
    "MiniMenu", "Mouse", "PersistentDB", "Plugin", "ScreenConvert", "ui", "var",
    "Vector3", "Vector4", "CoordFine", "CoordGrid", "HintList", "Inventory",
    "ModifierKey", "Player", "Rect", "ShapeData", "ShapeList", "SkillType", "World",
    "prettyui", "RouteDebug",
}

read_globals = host_globals
files["main.lua"].globals = { "PluginShutdown", "PluginDependencyUpdate" }

local fixture_globals = { table.unpack(host_globals) }
fixture_globals[#fixture_globals + 1] = "PluginShutdown"
fixture_globals[#fixture_globals + 1] = "PluginDependencyUpdate"
files["tests"].globals = fixture_globals

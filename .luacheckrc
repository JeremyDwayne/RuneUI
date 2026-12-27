std = "lua54"

-- Globals the RS3 client provides to plugins.
read_globals = {
  "Camera", "Event", "GameKey", "GameState", "HTTPRequest", "Inventory", "MiniMenu", "Mouse", "NPCList", "PersistentDB", "Player", "PlayerList",
  "Plugin", "PluginPermissions", "ScreenConvert", "SkillType",
  "Vector3", "clamp", "config", "id", "lerp", "log", "random",
  "ui", "var",
}

-- Lifecycle hooks the client calls by name.
globals = { "PluginShutdown" }

files["spec"] = { std = "+busted" }
-- .lua and .luarocks hold the toolchain CI installs into the checkout.
exclude_files = { ".scratch", ".claude", ".lua", ".luarocks" }
-- Catalog data keeps one row per line, so its struct descriptions and frame statics run past the line limit.
files["src/data/catalog.lua"] = { max_line_length = false }
files["src/data/windowframes.lua"] = { max_line_length = false }
-- The generated HUD record and names keep one entry per line.
files["spec/support/hudrecord.lua"] = { max_line_length = false }
files["spec/support/names.lua"] = { max_line_length = false }

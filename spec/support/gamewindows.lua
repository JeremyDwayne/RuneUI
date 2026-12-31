-- The game's windows as its default interface layout has them, for specs of what starts clear of them.
local gamewindows = {}

-- Each window's size, with the corner or side of the game window it sits at.
local WINDOWS = {
  chat = { w = 529, h = 265, x = 0, y = 1 },
  bars5 = { w = 529, h = 228, x = 0.5, y = 1 },
  bars2 = { w = 529, h = 114, x = 0.5, y = 1 },
  backpack = { w = 422, h = 440, x = 1, y = 1 },
  minimap = { w = 260, h = 250, x = 1, y = 0 },
  quests = { w = 206, h = 359, x = 0, y = 0 },
  hanging = { w = 422, h = 580, x = 1, y = 0 },
  -- One that no height clears.
  tall = { w = 529, h = 700, x = 0.5, y = 1 },
}
gamewindows.DEFAULT = { "chat", "bars5", "backpack", "minimap", "quests" }

-- The boxes of the windows called names in a game window height by width, as src/game/openwindows gives them.
function gamewindows.boxes(names, height, width)
  local out = {}
  for i, name in ipairs(names) do
    local r = WINDOWS[name]
    out[i] = { x = (width - r.w) * r.x - width / 2, y = (height - r.h) * r.y - height, w = r.w, h = r.h }
  end
  return out
end

return gamewindows

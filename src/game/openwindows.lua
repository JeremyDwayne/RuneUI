-- Where the game's windows are that the player keeps open, for src/settings/fit to start the HUD clear of them.
local adapter = require("src/game/adapter")
local interfaces = require("src/game/interfaces")
local windowskin = require("src/game/windowskin")

local openwindows = {}

-- Whether frame, a src/data/windowframes entry, is of a window that stays open: one that docks with others, an action
-- bar, the ribbon or the minimap. The rest come and go, as menus do, or stay on the screen with nothing in them.
local function stays(frame)
  return frame.tabs ~= nil and not frame.menu or frame.fades or frame.name == "MINIMAP_WINDOW"
end

-- The box of each that shows, as { x, y, w, h } from the bottom middle of the game window, height by width, in UI
-- units. Reads every window's layer, so it runs only as a profile starts, its positions are reset or the setup asks.
function openwindows.boxes(height, width)
  local boxes = {}
  if height == nil then
    return boxes
  end
  for _, frame in ipairs(windowskin.windows().open) do
    local x, y, w, h = adapter.box(stays(frame) and interfaces.combined(frame.window) or nil)
    if x ~= nil then
      boxes[#boxes + 1] = { x = x - width / 2, y = y - height, w = w, h = h }
    end
  end
  return boxes
end

return openwindows

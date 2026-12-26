-- Hides the game's own hover tooltips while the mouse is over a game bar or panel that RuneUI hides, which still takes
-- the mouse. The game shows every one of them in one layer, so that layer hides meanwhile and shows again as the mouse
-- leaves. Clicks, keybinds and the game's text by the cursor stay as they are.
local interfaces = require("src/game/interfaces")

local hovertips = {}

-- The hidden bars and panels the mouse is over, as { [key] = true }, whether their tooltips hide, and whether RuneUI
-- has the layer hidden.
local over = {}
local on = false
local hid = false

-- Writes only a change, and leaves alone a layer that is hidden already.
local function update()
  local hide = on and next(over) ~= nil
  local layer = hide ~= hid and interfaces.TOOLTIPS and interfaces.combined(interfaces.TOOLTIPS)
  if layer and not (hide and interfaces.read(layer, "hidden")) then
    hid = hide
    interfaces.write(layer, "hidden", hide)
  end
end

-- Notes whether the mouse is over the bar or panel called key while RuneUI hides it. Whatever hides it calls this as
-- either changes, and with false once it no longer does, which puts the layer back.
function hovertips.over(key, hovered)
  over[key] = hovered or nil
  update()
end

-- Sets whether tooltips hide, each server tick.
function hovertips.set(hide)
  on = hide == true
  update()
end

return hovertips

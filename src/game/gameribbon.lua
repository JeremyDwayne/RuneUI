-- Fades or hides the game's ribbon, the row of buttons that open its windows, until the mouse is over it. Hidden is
-- alpha 0, which still takes the mouse, so the ribbon always comes back under it and every button works as the game has
-- it. Off, or while the player can move the game's windows, the ribbon is as the client drew it and nothing is read.
local fader = require("src/game/fader")
local hovers = require("src/game/hovers")
local interfaces = require("src/game/interfaces")

local gameribbon = {}

local component = interfaces.component
-- The ribbon as src/game/interfaces names it, or nil while the client lacks one of its names.
local RIBBON = interfaces.RIBBON

-- The src/game/fader record of the ribbon and the opacity it rests at, in percent, or nil and 100 while it is left
-- alone.
local fade, rest = nil, 100
-- The statics the mouse is over, and where it rests on them, as src/game/hovers keeps it.
local hovered, spot = {}, {}

-- The percent the ribbon rests at by the appearance settings.
local function restOf(appearance)
  if appearance.ribbon == "hide" then
    return 0
  end
  return appearance.ribbon == "fade" and appearance.ribbonOpacity or 100
end

-- Follows the mouse over every part of the ribbon, or stops.
local function follow(on)
  for staticID = 0, RIBBON.last do
    local c = component(RIBBON.id, staticID)
    hovered[staticID] = hovers.follow(c, on and function(over)
      if over or not hovers.resting(spot) then
        hovered[staticID] = over or nil
      end
    end)
    hovers.hook(c, "ONCLICK", on and function()
      hovers.pressed(spot)
    end)
  end
end

-- Fades the ribbon and its window to the record's level. check is as src/game/fader takes it. The client draws a
-- button's icon again on its own, opaque, as that button's window opens or closes, so each of those is watched.
local function draw(check)
  fade.watch = {}
  for staticID = 0, RIBBON.last do
    fader.static(fade, RIBBON.id, staticID, check, staticID == RIBBON.icons and math.huge or 1)
  end
  fader.window(fade, check, true)
end

-- Runs each server tick with the appearance settings and whether the player can move the game's windows. A fading
-- ribbon has every part of it checked, since the client can add a button on its own, which keep does not watch yet.
function gameribbon.fade(appearance, unlocked)
  rest = (unlocked or RIBBON == nil) and 100 or restOf(appearance)
  if rest == 100 then
    gameribbon.restore()
    return
  end
  if fade == nil then
    fade = fader.new()
    fade.window = RIBBON.window
    return
  end
  hovers.dropLeft(RIBBON.id, hovered, spot)
  -- The ribbon still comes back under the mouse, a tick late, where the client loaded it again and took its hooks.
  if interfaces.read(component(RIBBON.id, RIBBON.root), "isMouseOver") == true then
    hovered[RIBBON.root] = true
  end
  if fade.level < 100 then
    draw(true)
  end
end

-- Runs each rendered frame. Shows the ribbon once the mouse is on it and fades it once that left, a frame after the
-- client has drawn its buttons without it, and fades it again once the client rebuilt it, whose hooks went with it.
function gameribbon.keep()
  if fade == nil then
    return
  end
  hovers.track(RIBBON.id, hovered, spot)
  local level = next(hovered) ~= nil and 100 or rest
  local moved = level ~= fade.level
  if moved or fader.changed(fade) then
    fade.level = level
    draw(not moved)
    if level < 100 then
      follow(true)
    end
  end
end

-- Runs draw(frame), as src/game/actionbars' redraw does, for the frame of the ribbon's window.
function gameribbon.redraw(change, frame)
  if fade ~= nil then
    return fader.redraw(fade, change, frame)
  end
  return change(frame)
end

-- Puts the ribbon back as the client drew it and drops RuneUI's hooks.
function gameribbon.restore()
  if fade ~= nil then
    fade.level = 100
    draw(false)
    follow(false)
    fade, spot = nil, {}
  end
end

return gameribbon

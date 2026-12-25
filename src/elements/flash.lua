-- A flash over an icon: a colour over all of it inside its border, stepping down to nothing. A cooldown icon's bars and
-- labels, on layers over its picture, draw over it.
-- Cooldown bars, buff rows and timer bars start one on an icon's parts, which hold its rectangle and the seconds it has
-- left, and step it on the Logic tick.
local draw = require("src/ui/draw")

local flash = {}

local set = draw.set

-- A flash's seconds, the steps it fades in and its first alpha.
local LENGTH = 0.4
local STEPS = 5
local ALPHA = 0.8

local function show(parts, left)
  parts.flashLeft = left > 0 and left or nil
  if left > 0 then
    set(parts.flash, "alpha", ALPHA * math.ceil(left / LENGTH * STEPS - 1e-6) / STEPS)
  end
  set(parts.flash, "hidden", left <= 0)
end

-- Flashes a tile, a src/elements/icontile, in rgb, a src/lib/colour number, building its rectangle on the first.
function flash.start(parts, rgb)
  if parts.flash == nil then
    parts.flash = draw.rect(parts.layer, rgb, 0, 0, 0, 0)
    parts.all[#parts.all + 1] = parts.flash
  end
  set(parts.flash, "rgb", rgb)
  draw.pos(parts.flash, parts.left, parts.top)
  draw.size(parts.flash, parts.side, parts.side)
  show(parts, LENGTH)
end

-- Plays a flash on by seconds.
function flash.step(parts, seconds)
  show(parts, parts.flashLeft - seconds)
end

-- Plays the flashes of tiles on by seconds. Returns whether one still flashes.
function flash.play(tiles, seconds)
  local flashing = false
  for _, parts in ipairs(tiles) do
    if parts.flashLeft ~= nil then
      flash.step(parts, seconds)
      flashing = flashing or parts.flashLeft ~= nil
    end
  end
  return flashing
end

function flash.stop(parts)
  if parts.flashLeft ~= nil then
    show(parts, 0)
  end
end

-- Whether an effect needs a flash now that its src/track/bufftimes upkeep state is state: as it nears its end,
-- and as it then goes. states holds the state last given for each key, and one first seen, or seen again after nil,
-- flashes none.
function flash.due(states, key, state)
  local was = states[key]
  states[key] = state
  return was ~= nil and was ~= state and (state == "ending" or was == "ending" and state == "missing")
end

-- Forgets the state in states of each key that none of the first count models has as its field, so an effect that
-- comes back counts as first seen.
function flash.forget(states, models, count, field)
  for key in pairs(states) do
    local shown = false
    for i = 1, count do
      shown = shown or models[i][field] == key
    end
    if not shown then
      states[key] = nil
    end
  end
end

return flash

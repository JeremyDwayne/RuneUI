-- A flash over an icon: white over all of it inside its 1 pixel black edge, stepping down to nothing.
-- Cooldown bars and src/elements/aurarow start one on a tile's parts, which hold its rectangle and the seconds it has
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

-- Flashes a tile whose parts say its { layer, x, y, size }, building its rectangle on the first.
function flash.start(parts)
  if parts.flash == nil then
    parts.flash = draw.rect(parts.layer, draw.COLOURS.highlight, 0, 0, 0, 0)
  end
  draw.pos(parts.flash, parts.x + 1, parts.y + 1)
  draw.size(parts.flash, parts.size - 2, parts.size - 2)
  show(parts, LENGTH)
end

-- Plays a flash on by seconds.
function flash.step(parts, seconds)
  show(parts, parts.flashLeft - seconds)
end

function flash.stop(parts)
  if parts.flashLeft ~= nil then
    show(parts, 0)
  end
end

-- Whether an effect kept up needs a flash now that its src/track/auras upkeep state is state: as it nears its end,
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
    local held = false
    for i = 1, count do
      held = held or models[i][field] == key
    end
    if not held then
      states[key] = nil
    end
  end
end

return flash

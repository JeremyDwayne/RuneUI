-- Holds one of the game's own buff bars out of sight while RuneUI draws its own, with its labels counting and its
-- slots filling, which src/game/adapter reads the buffs from.
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local buffbars = {}

-- Seconds after a server tick, a var change, a key press or a click in which the client can fill a slot.
local FILL_SECONDS = 0.3
-- The most of that one frame uses up, so that a low frame rate still gets 8 frames.
local FRAME_SECONDS = FILL_SECONDS / 8

-- Holds bar, a src/game/interfaces BUFF_BARS entry. Returns { hide(hidden), keep(seconds), watch(), filled() }: hide
-- runs each server tick, and false puts back what it changed. keep runs each rendered frame, seconds after the last,
-- and hides a slot again once the client fills it, which shows its icon and makes its label and frame opaque. It
-- reads the slots for FILL_SECONDS after each watch, and nothing otherwise. filled says whether keep has found a
-- filled slot since the last call.
function buffbars.hold(bar)
  -- A bar whose first static reads opaque has reloaded. A slot's icon :0:0 and :0:2 take hidden, which the client
  -- undoes only when it fills the slot. It resets their alpha every few frames, but not that of the rest.
  local held = transparency.hold({
    id = bar.id,
    last = bar.lastStatic,
    watched = { { 0 } },
    tips = { bar.first, bar.last },
    hides = function(staticID, category, dynamic)
      return category == 0 and (dynamic == 0 or dynamic == 2) and staticID >= bar.first and staticID <= bar.last
    end,
  })
  local watching = 0
  local found = false

  local b = {}

  function b.hide(hidden)
    held.hide(hidden)
    found = found and hidden
  end

  function b.keep(seconds)
    if watching <= 0 or not held.isHeld() then
      return
    end
    watching = watching - math.min(seconds, FRAME_SECONDS)
    for staticID = bar.first, bar.watchLast or bar.last do
      if interfaces.read(interfaces.component(bar.id, staticID, 0, 0), "hidden") == false then
        found = true
        held.again(staticID)
      end
    end
  end

  function b.watch()
    watching = FILL_SECONDS
  end

  function b.filled()
    local was = found
    found = false
    return was
  end

  return b
end

return buffbars

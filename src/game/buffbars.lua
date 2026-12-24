-- Holds one of the game's own buff bars out of sight while RuneUI draws its own, with its labels counting and its
-- slots filling, which src/game/adapter reads the buffs from.
local interfaces = require("src/game/interfaces")
local transparency = require("src/game/transparency")

local buffbars = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
-- Seconds after a server tick, a var change, a key press or a click in which the client can fill a slot.
local FILL_SECONDS = 0.3
-- The most of that one frame uses up, so that a low frame rate still gets 8 frames.
local FRAME_SECONDS = FILL_SECONDS / 8

-- Hides c, a component of the bar held keeps, or with its category and dynamic ids a dynamic child of a slot's
-- static when slot is true: a slot's icon :0:0 and :0:2 take hidden, which the client undoes only when it fills the
-- slot. An icon already hidden is left alone, so restoring never shows one the client hid. Everything else takes
-- alpha 0, which the client resets every few frames on an icon but not on these.
local function hideBarComponent(held, key, c, category, dynamic, slot)
  if slot and category == 0 and (dynamic == 0 or dynamic == 2) then
    if read(c, "hidden") ~= false then
      return
    end
    held.hidden[key] = true
    write(c, "hidden", true)
    return
  end
  if held.alpha[key] == nil then
    held.alpha[key] = read(c, "alpha") or 1
  end
  write(c, "alpha", 0)
end

-- Calls fn(key, component) for every component of bar, a BUFF_BARS entry, and fn(key, child, category, dynamic,
-- slot) for its dynamic children, since a component's alpha does not reach its children. slot says whether the
-- child's static is one of the bar's slots.
local function eachBarComponent(bar, fn)
  for staticID = 0, bar.lastStatic do
    local c = component(bar.id, staticID)
    if c ~= nil then
      fn(tostring(staticID), c)
      interfaces.eachChild(c, staticID, fn, staticID >= bar.first and staticID <= bar.last)
    end
  end
end

-- Holds bar, a src/game/interfaces BUFF_BARS entry. Returns { hide(hidden), keep(seconds), watch(), filled() }: hide
-- runs each server tick, and false puts back what it changed. keep runs each rendered frame, seconds after the last,
-- and hides a slot again once the client fills it, which shows its icon and makes its label and frame opaque. It
-- reads the slots for FILL_SECONDS after each watch, and nothing otherwise. filled says whether keep has found a
-- filled slot since the last call.
function buffbars.hold(bar)
  -- What was changed: alpha, each component's by key, "static" or "static:category:dynamic", and hidden, the keys of
  -- the icons set hidden. nil while the bar shows as the client has it.
  local held = nil
  local watching = 0
  local found = false

  local function hideAll()
    eachBarComponent(bar, function(...)
      hideBarComponent(held, ...)
    end)
  end

  local function putBack(key, c)
    if held.hidden[key] then
      write(c, "hidden", false)
    end
    if held.alpha[key] ~= nil then
      write(c, "alpha", held.alpha[key])
    end
  end

  local b = {}

  function b.hide(hidden)
    if hidden then
      -- A bar whose first static reads opaque has reloaded.
      if held == nil or transparency.opaque(component(bar.id, 0)) then
        held = held or { alpha = {}, hidden = {} }
        hideAll()
      end
    elseif held ~= nil then
      eachBarComponent(bar, putBack)
      held, found = nil, false
    end
  end

  function b.keep(seconds)
    if held == nil or watching <= 0 then
      return
    end
    watching = watching - math.min(seconds, FRAME_SECONDS)
    for staticID = bar.first, bar.watchLast or bar.last do
      if read(component(bar.id, staticID, 0, 0), "hidden") == false then
        found = true
        interfaces.eachChild(component(bar.id, staticID), staticID, function(...)
          hideBarComponent(held, ...)
        end, true)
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

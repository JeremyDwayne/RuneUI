-- Holds a game interface transparent with alpha 0 while RuneUI stands in for it, since hiding its components stops
-- them updating. The client reloads an interface and rebuilds parts of it on any frame, showing them again, so a few
-- watched components are read each rendered frame while it is held. For what the client shows without showing one of
-- those, such as a line it draws once the interface has loaded, all of it is read as it comes into sight and on the
-- server tick after, and a few statics on each later one.
local hovers = require("src/game/hovers")
local hovertips = require("src/game/hovertips")
local interfaces = require("src/game/interfaces")

local transparency = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
-- How many statics of a held part each server tick reads. The largest, of 94, takes 10 ticks.
local SWEEP = 10

-- Whether c reads an alpha above 0.
function transparency.opaque(c)
  if c == nil then
    return false
  end
  local alpha = read(c, "alpha")
  return alpha ~= nil and alpha > 0
end

-- Hides c, nil while it is not loaded, unless the client has it hidden already. Notes in hid[key] that RuneUI did, so
-- only that is put back.
function transparency.conceal(c, hid, key)
  if c ~= nil and read(c, "hidden") ~= true then
    hid[key] = true
    write(c, "hidden", true)
  end
end

-- Holds part of a game interface and returns the functions below. part is:
-- - id, the interface, with first and last, its static ids. first is 0 when left out.
-- - watched, the { staticID, categoryID, dynamicID } addresses that read opaque once the client shows it again, without
--   the last two for a static. The first is a static that is in sight whenever any of the part is.
-- - hides(staticID, category, dynamic), whether a component whose alpha the client sets itself takes hidden instead.
--   nil for none.
-- - tips, the { first, last } static ids whose tooltips src/game/hovertips hides while the part is held. nil for none.
--
-- For a part the client fades in, and nil for any other:
-- - fades, the statics whose alpha it writes on every frame of the fade, the first of which reads opaque in it.
-- - rests(staticID), the alpha to put back on one of them, or nil for any other static.
function transparency.hold(part)
  -- What RuneUI changed, by "static" or "static:category:dynamic": each alpha as the client had it, and which are
  -- hidden by RuneUI. nil while the part shows.
  local alphas, hid = nil, nil
  -- The static left as the client shows it.
  local left = nil
  -- Whether the part was in sight as last read, how many statics the server ticks have swept, and how many the next is
  -- to.
  local seen, swept, due = false, 0, SWEEP
  -- The statics in part.tips that the mouse is over.
  local hovered = {}

  -- The tooltip of the static left shows, as the static does.
  local function noteHover()
    hovertips.over(part.id, next(hovered) ~= nil and not hovered[left])
  end

  -- Follows the mouse over each static in part.tips, or stops.
  local function follow(on)
    if part.tips == nil then
      return
    end
    for staticID = part.tips[1], part.tips[2] do
      hovered[staticID] = hovers.follow(component(part.id, staticID), on and function(over)
        hovered[staticID] = over or nil
        noteHover()
      end)
    end
    noteHover()
  end

  -- Calls fn(key, component, category, dynamic, staticID) for one static and its dynamic children, since a component's
  -- alpha does not reach its children, or with opaque only those children not at alpha 0.
  local function each(staticID, fn, opaque)
    local c = staticID ~= left and component(part.id, staticID) or nil
    if c ~= nil then
      fn(tostring(staticID), c, nil, nil, staticID)
      interfaces.eachChild(c, staticID, fn, staticID, opaque)
    end
  end

  -- Writes only a component that does not read alpha 0, since the client shows a few again at a time and the rest would
  -- take a write each for nothing.
  local function holdOne(key, c, category, dynamic, staticID)
    if part.hides ~= nil and part.hides(staticID, category, dynamic) then
      transparency.conceal(c, hid, key)
      return
    end
    local alpha = read(c, "alpha")
    alphas[key] = alphas[key] or alpha or 1
    if alpha ~= 0 then
      write(c, "alpha", 0)
    end
  end

  -- Holds one static with its children. Most are at alpha 0 already, and a hidden one can be at any.
  local function holdStatic(staticID)
    each(staticID, holdOne, part.hides == nil)
  end

  local function putBack(key, c, category, _, staticID)
    if hid[key] then
      write(c, "hidden", false)
    elseif alphas[key] ~= nil then
      write(c, "alpha", part.rests and category == nil and part.rests(staticID) or alphas[key])
    end
  end

  -- Holds count statics again, from the from-th on and round to the first.
  local function sweep(from, count)
    local first = part.first or 0
    local size = part.last - first + 1
    for i = from, from + math.min(count, size) - 1 do
      holdStatic(first + i % size)
    end
  end

  -- Holds the whole part once the client shows some of it. loaded is whether it can have loaded the interface again,
  -- which takes the hooks along.
  local function holdAll(loaded)
    sweep(0, math.huge)
    if loaded then
      follow(true)
    end
  end

  -- Notes whether root, the first of part.watched, is in sight, and sweeps the whole part as it comes into it.
  local function look(root)
    local was = seen
    seen = root ~= nil and read(root, "visibleGlobal") ~= false
    if seen and not was then
      sweep(0, math.huge)
      due = math.huge
    end
  end

  local t = {}

  -- Whether the part is held.
  function t.isHeld()
    return alphas ~= nil
  end

  -- Holds one static the client has shown again.
  t.again = holdStatic

  -- Runs each rendered frame, and reads nothing while the part is shown.
  function t.keep()
    if alphas == nil then
      return
    end
    for i, at in ipairs(part.watched) do
      local c = component(part.id, at[1], at[2], at[3])
      if transparency.opaque(c) then
        due = i == 1 and math.huge or due
        -- One in a static can be shown again by itself, which leaves the static with its hook as it was.
        holdAll(at[2] == nil)
        return
      end
      if i == 1 then
        look(c)
      end
    end
    if part.fades and transparency.opaque(component(part.id, part.fades[1])) then
      for _, staticID in ipairs(part.fades) do
        t.again(staticID)
      end
    end
  end

  -- Runs each server tick. false puts back every alpha and hidden state.
  function t.hide(hidden)
    if hidden and alphas == nil then
      alphas, hid = {}, {}
      holdAll(true)
    elseif hidden then
      t.keep()
      if seen then
        sweep(swept, due)
        swept, due = swept + SWEEP, SWEEP
      end
      hovers.dropLeft(part.id, hovered)
      noteHover()
    elseif alphas ~= nil then
      for staticID = part.first or 0, part.last do
        each(staticID, putBack)
      end
      alphas, hid, seen = nil, nil, false
      follow(false)
    end
  end

  -- Leaves one static as the client shows it, or none for nil.
  function t.leave(staticID)
    if staticID ~= left then
      local held = t.isHeld()
      t.hide(false)
      left = staticID
      t.hide(held)
    end
  end

  return t
end

return transparency

-- Holds a game interface transparent with alpha 0 while RuneUI stands in for it, since hiding its components stops
-- them updating. The client reloads an interface and rebuilds parts of it on any frame, showing them again, so a few
-- watched components are read each rendered frame while it is held.
local interfaces = require("src/game/interfaces")

local transparency = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component

-- Whether c reads an alpha above 0.
function transparency.opaque(c)
  if c == nil then
    return false
  end
  local alpha = read(c, "alpha")
  return alpha ~= nil and alpha > 0
end

local opaque = transparency.opaque

-- Hides c and notes in were[key] whether the client had it hidden, for putting it back. One the client shows later is
-- hidden again and noted as shown.
function transparency.conceal(c, were, key)
  if read(c, "hidden") ~= true then
    were[key] = false
    write(c, "hidden", true)
  elseif were[key] == nil then
    were[key] = true
  end
end

-- Holds the statics of interfaceID from firstStatic, 0 when nil, to lastStatic, with their dynamic children. watched
-- lists { staticID, categoryID, dynamicID } addresses, without the last two for a static, that read opaque once the
-- client shows a part again. animated lists static ids whose alpha the client animates, which take hidden instead.
-- Returns { hide(hidden), leave(staticID), keep() }: hide runs each server tick, and false puts back every alpha and
-- hidden state. leave leaves one static as the client shows it, or none for nil. keep runs each rendered frame, and
-- reads nothing while the interface is shown.
function transparency.hold(interfaceID, lastStatic, watched, animated, firstStatic)
  -- Original alpha of each component while held transparent, keyed "static" or "static:category:dynamic".
  local originals = nil
  -- The static left as the client shows it.
  local left = nil

  -- Calls fn(key, component) for every component, dynamic children included, since a component's alpha
  -- does not reach its children.
  local function each(fn)
    for staticID = firstStatic or 0, lastStatic do
      local c = staticID ~= left and component(interfaceID, staticID) or nil
      if c ~= nil then
        fn(tostring(staticID), c)
        interfaces.eachChild(c, staticID, fn)
      end
    end
  end

  -- Transparent writes only a component that does not read alpha 0, since the client shows a few again at a
  -- time and the rest would take a write each for nothing.
  local function setAlpha(transparent)
    each(function(key, c)
      if not transparent then
        write(c, "alpha", originals[key] or 1)
        return
      end
      local alpha = read(c, "alpha")
      if originals[key] == nil then
        originals[key] = alpha or 1
      end
      if alpha ~= 0 then
        write(c, "alpha", 0)
      end
    end)
    for _, staticID in ipairs(animated or {}) do
      local c = component(interfaceID, staticID)
      local key = "hidden " .. staticID
      if c ~= nil and transparent then
        transparency.conceal(c, originals, key)
      elseif c ~= nil and originals[key] ~= nil then
        write(c, "hidden", originals[key])
      end
    end
  end

  local t = {}

  function t.keep()
    if originals == nil then
      return
    end
    for _, at in ipairs(watched) do
      if opaque(component(interfaceID, at[1], at[2], at[3])) then
        setAlpha(true)
        return
      end
    end
  end

  function t.hide(hidden)
    if hidden then
      originals = originals or {}
      t.keep()
    elseif originals ~= nil then
      setAlpha(false)
      originals = nil
    end
  end

  function t.leave(staticID)
    if staticID ~= left then
      local held = originals ~= nil
      t.hide(false)
      left = staticID
      t.hide(held)
    end
  end

  return t
end

return transparency

-- Fades parts of the game's own interfaces to a share of the alpha the client gave each, and puts them back. A layer's
-- alpha does not reach what is in it, so each part and its dynamic children take their own. src/game/actionbars and
-- src/game/gameribbon hold one record from fader.new for each interface they fade, keyed "interface:static" or
-- "interface:static:category:dynamic".
local interfaces = require("src/game/interfaces")

local fader = {}

local read = interfaces.read
local write = interfaces.write
local component = interfaces.component
local WINDOWS = interfaces.WINDOWS

-- A record of one faded interface:
-- - level is its opacity in percent, and window its window's statics in the game's top level interface.
-- - base holds each component's alpha as the client set it, written the alpha RuneUI wrote, and hidden whether
--   each one RuneUI hid was hidden before.
-- - watch lists the components fader.changed reads, as { interface, static, category, dynamic, key }.
function fader.new()
  return { level = 100, base = {}, written = {}, hidden = {}, watch = {} }
end

-- Hides c when hides is true, and otherwise gives it scale of the client's alpha, writing only what changed. A
-- component the client hid stays hidden. check is set after the client rebuilt part of the interface: a component it
-- showed or set since is hidden again or fades from that alpha, and the rest keep the alpha first read, so nothing ever
-- fades from its own fade.
function fader.component(fade, key, c, hides, scale, check)
  if hides then
    if fade.hidden[key] == nil then
      fade.hidden[key] = read(c, "hidden") == true
      if not fade.hidden[key] then
        write(c, "hidden", true)
      end
    elseif check and not fade.hidden[key] and read(c, "hidden") ~= true then
      write(c, "hidden", true)
    end
  elseif fade.hidden[key] ~= nil then
    if not fade.hidden[key] then
      write(c, "hidden", false)
    end
    fade.hidden[key] = nil
  end
  local written = fade.written[key]
  local reset = false
  if written == nil then
    if scale == 1 then
      return
    end
    fade.base[key] = read(c, "alpha") or 1
  elseif check then
    local current = read(c, "alpha")
    if current ~= nil and not interfaces.sameAlpha(current, written) then
      fade.base[key] = current
      reset = true
    end
  end
  local alpha = fade.base[key] * scale
  if reset or written ~= alpha then
    write(c, "alpha", alpha)
    fade.written[key] = alpha
  end
  if scale == 1 then
    fade.base[key] = nil
    fade.written[key] = nil
  end
end

-- Fades a static of interfaceID and its dynamic children to the record's level. fader.changed watches the first watched
-- of those, or for nil none. check passes to fader.component.
function fader.static(fade, interfaceID, staticID, check, watched)
  local c = component(interfaceID, staticID)
  if c == nil then
    return
  end
  local key, scale, left = interfaceID .. ":" .. staticID, fade.level / 100, watched or 0
  fader.component(fade, key, c, false, scale, check)
  interfaces.eachChild(c, key, function(childKey, child, category, dynamic)
    fader.component(fade, childKey, child, false, scale, check)
    if left > 0 then
      fade.watch[#fade.watch + 1] = { interfaceID, staticID, category, dynamic, childKey }
      left = left - 1
    end
  end)
end

-- Fades the record's window. watched has fader.changed watch the background, its first static.
function fader.window(fade, check, watched)
  for i, staticID in ipairs(fade.window or {}) do
    fader.static(fade, WINDOWS, staticID, check, watched and i == 1 and 1 or nil)
  end
end

-- Whether the client set the alpha of a watched component since RuneUI wrote it, as locking or unlocking the interface
-- does to the window frame.
function fader.changed(fade)
  for _, w in ipairs(fade.watch) do
    local written = fade.written[w[5]]
    local alpha = written and read(component(w[1], w[2], w[3], w[4]), "alpha")
    if alpha and not interfaces.sameAlpha(alpha, written) then
      return true
    end
  end
  return false
end

-- Puts the record's window back at the alphas the fade started from, but for those the client set since, and forgets
-- them.
local function unfadeWindow(fade)
  local function putBack(key, c)
    local written = fade.written[key]
    if written ~= nil and interfaces.sameAlpha(read(c, "alpha") or written, written) then
      write(c, "alpha", fade.base[key])
    end
  end
  for _, staticID in ipairs(fade.window) do
    local c, key = component(WINDOWS, staticID), WINDOWS .. ":" .. staticID
    putBack(key, c)
    interfaces.eachChild(c, key, putBack)
  end
  for key in pairs(fade.written) do
    if key:find(WINDOWS .. ":", 1, true) == 1 then
      fade.base[key], fade.written[key] = nil, nil
    end
  end
end

-- Whether the record's window has frame, one of src/data/windowframes.
function fader.has(fade, frame)
  return fade.window ~= nil and WINDOWS << 16 | fade.window[1] == frame.background
end

-- Runs draw(frame), which changes the frame of the record's window, and returns what it does. The window is at the
-- alphas of an unfaded one meanwhile, and fades again from those draw leaves.
function fader.redraw(fade, draw, frame)
  unfadeWindow(fade)
  local result = draw(frame)
  if fade.level < 100 then
    fader.window(fade, true)
  end
  return result
end

return fader

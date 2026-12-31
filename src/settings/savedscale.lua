-- Saved scale of the HUD and of the options window, each in percent, and how many columns and rows of settings that
-- window shows. They are one for every profile, as they are for the player's screen. Pure: reads and writes go through
-- a store with get(key) and set(key, table), so specs use a fake.
local fields = require("src/settings/fields")
local layout = require("src/lib/layout")

local savedscale = {}

savedscale.HUD = { min = 50, max = 200, step = 5 }
savedscale.WINDOW = { min = 75, max = 200, step = 5 }
-- What the options window can show, and what it does until the player resizes it.
savedscale.COLUMNS = { min = 1, max = 4, default = 3 }
savedscale.ROWS = { min = 11, max = 36, default = 13 }

local KEY = "scale"
local SCHEMA = {
  hud = fields.strict(savedscale.HUD, 100),
  window = fields.strict(savedscale.WINDOW, 100),
  columns = fields.strict(savedscale.COLUMNS, savedscale.COLUMNS.default),
  rows = fields.strict(savedscale.ROWS, savedscale.ROWS.default),
}
-- The size of the game window the default HUD is laid out for.
local LAID_OUT_FOR = { w = 1710, h = 1041 }

-- Loads them from store, with the default for one missing or malformed. windowHeight and windowWidth are the size of
-- the game window in UI units, nil when unknown, and openWindows() gives the boxes of the game's windows open in it, as
-- src/settings/fit takes them, or is nil.
function savedscale.load(store, windowHeight, windowWidth, openWindows)
  local scales = fields.read(SCHEMA, store.get(KEY))
  -- The HUD scale tried in place of the one saved, or nil.
  local tried = nil

  local function set(name, value)
    scales[name] = SCHEMA[name].check(value) or scales[name]
    store.set(KEY, fields.saving(SCHEMA, scales) or {})
  end

  local s = {}

  function s.hudScale()
    return tried or scales.hud
  end

  -- Takes percent when it is on a step. With trying it is not saved, and lasts until keepHudScale.
  function s.setHudScale(percent, trying)
    if trying then
      tried = SCHEMA.hud.check(percent) or tried
    else
      set("hud", percent)
    end
  end

  -- Saves the scale being tried, if there is one, or with keep false goes back to the saved one.
  function s.keepHudScale(keep)
    if tried ~= nil and keep then
      set("hud", tried)
    end
    tried = nil
  end

  -- The height and width of the game window in UI units, each nil when unknown.
  function s.window()
    return windowHeight, windowWidth
  end

  -- Takes another height and width of the game window, and nothing while either is 0 or nil. Returns whether they
  -- changed.
  function s.setWindow(height, width)
    local known = (height or 0) > 0 and (width or 0) > 0
    if not known or height == windowHeight and width == windowWidth then
      return false
    end
    windowHeight, windowWidth = height, width
    return true
  end

  -- s.window in the units the HUD draws in.
  function s.hudWindow()
    local scale = s.hudScale() / 100
    return windowHeight and windowHeight / scale, windowWidth and windowWidth / scale
  end

  -- The boxes of the game's windows open now, in UI units.
  function s.openWindows()
    return openWindows and openWindows() or {}
  end

  -- What a profile starts in, in the units the HUD draws in: s.hudWindow, and the boxes of the windows open.
  function s.hudRoom()
    local height, width = s.hudWindow()
    return height, width, layout.scaled(s.openWindows(), 100 / s.hudScale())
  end

  function s.windowScale()
    return scales.window
  end

  function s.setWindowScale(percent)
    set("window", percent)
  end

  -- The columns and the rows of settings the options window shows.
  function s.windowSize()
    return scales.columns, scales.rows
  end

  function s.setWindowSize(columns, rows)
    set("columns", columns)
    set("rows", rows)
  end

  return s
end

-- The HUD scale at which the default HUD takes as much of the game window as of the one it is laid out for.
function savedscale.forWindow(windowHeight, windowWidth)
  local fits = math.min(windowWidth / LAID_OUT_FOR.w, windowHeight / LAID_OUT_FOR.h)
  local limits = savedscale.HUD
  local step = math.floor(100 * fits / limits.step + 0.5) * limits.step
  return clamp(step, limits.min, limits.max)
end

-- Saves the HUD scale a new install starts at. Returns the window's height and width as s.hudWindow does.
function savedscale.start(store, windowHeight, windowWidth)
  local s = savedscale.load(store, windowHeight, windowWidth)
  if windowHeight ~= nil and windowWidth ~= nil then
    s.setHudScale(savedscale.forWindow(windowHeight, windowWidth))
  end
  return s.hudWindow()
end

return savedscale

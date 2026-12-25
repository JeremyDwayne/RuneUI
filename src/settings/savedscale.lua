-- Saved scale of the HUD and of the options window, each in percent and one for every profile, as they are for the
-- player's screen. Pure: reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local fields = require("src/settings/fields")

local savedscale = {}

savedscale.HUD = { min = 50, max = 200, step = 5 }
savedscale.WINDOW = { min = 75, max = 200, step = 5 }

local KEY = "scale"
local SCHEMA = { hud = fields.strict(savedscale.HUD, 100), window = fields.strict(savedscale.WINDOW, 100) }
-- The size of the game window the default HUD is laid out for.
local LAID_OUT_FOR = { w = 1710, h = 1041 }

-- Loads the scales from store, 100 for one missing or malformed. windowHeight and windowWidth are the size of the game
-- window in UI units, nil when unknown.
function savedscale.load(store, windowHeight, windowWidth)
  local scales = fields.read(SCHEMA, store.get(KEY))

  local function set(name, percent, unsaved)
    scales[name] = SCHEMA[name].check(percent) or scales[name]
    if not unsaved then
      store.set(KEY, fields.saving(SCHEMA, scales) or {})
    end
  end

  local s = {}

  function s.hudScale()
    return scales.hud
  end

  -- Takes percent when it is on a step. An unsaved one lasts until another is set.
  function s.setHudScale(percent, unsaved)
    set("hud", percent, unsaved)
  end

  -- The height and width of the game window in the units the HUD draws in, each nil when unknown.
  function s.hudWindow()
    local scale = scales.hud / 100
    return windowHeight and windowHeight / scale, windowWidth and windowWidth / scale
  end

  function s.windowScale()
    return scales.window
  end

  function s.setWindowScale(percent)
    set("window", percent)
  end

  return s
end

-- Saves the HUD scale a new install starts at, by which the default HUD takes as much of the game window as of the one
-- it is laid out for. Returns the window's height and width as s.hudWindow does.
function savedscale.start(store, windowHeight, windowWidth)
  local s = savedscale.load(store, windowHeight, windowWidth)
  if windowHeight ~= nil and windowWidth ~= nil then
    local fits = math.min(windowWidth / LAID_OUT_FOR.w, windowHeight / LAID_OUT_FOR.h)
    local limits = savedscale.HUD
    local step = math.floor(100 * fits / limits.step + 0.5) * limits.step
    s.setHudScale(clamp(step, limits.min, limits.max))
  end
  return s.hudWindow()
end

return savedscale

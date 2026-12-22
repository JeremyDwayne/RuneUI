-- Draws the strips behind the rows of the game's Metrics window see-through, so the colour and opacity that
-- src/game/windowskin gives the window's background reach through the whole window. The game draws each strip fully
-- opaque, so only one that reads so is faded, and full opacity puts it back.
local interfaces = require("src/game/interfaces")

local metricsrows = {}

local read = interfaces.read
local component = interfaces.component
local METRICS = interfaces.METRICS
-- How far an alpha may read from the one written: the client holds an alpha in a byte.
local EPSILON = 0.005
-- A strip spans its rows, so it is wider than this, and a row's icon is narrower.
local ICON_WIDTH = 48
-- The least alpha given, apart from the 0 of a strip the game hides itself.
local LEAST = 0.01
-- Ticks between searches while the open window shows no strip.
local FIND_WAIT = 8

-- The alpha the strips were last given, 1 for the game's own.
local drawn = 1
-- The first strip of each layer that has any, as { static, category, dynamic }, read each tick for a rebuild.
local watched = {}
local wait = 0

local function near(a, b)
  return math.abs(a - b) <= EPSILON
end

-- Gives alpha to every strip that is opaque or still reads what RuneUI last gave it, and watches one of each layer.
local function paint(alpha)
  watched = {}
  for _, staticID in ipairs(interfaces.METRICS_ROWS) do
    local first = nil
    interfaces.eachChild(component(METRICS, staticID), "", function(_, child, category, dynamic)
      local wide = (read(child, "width") or 0) > ICON_WIDTH and type(read(child, "content")) ~= "string"
      local now = wide and read(child, "alpha")
      if now and (near(now, 1) or near(now, drawn)) then
        if not near(now, alpha) then
          interfaces.write(child, "alpha", alpha)
        end
        first = first or { staticID, category, dynamic }
      end
    end)
    watched[#watched + 1] = first
  end
  drawn = alpha
  wait = FIND_WAIT
end

-- Whether the open window shows a strip at another alpha than it was given, or may show one where there was none.
local function changed()
  if read(component(METRICS, interfaces.METRICS_CONTENT), "visibleGlobal") ~= true then
    return false
  end
  for _, strip in ipairs(watched) do
    local alpha = read(component(METRICS, strip[1], strip[2], strip[3]), "alpha")
    if alpha == nil or not near(alpha, drawn) then
      return true
    end
  end
  wait = #watched == 0 and wait - 1 or FIND_WAIT
  return wait <= 0
end

-- Runs each server tick with the alpha wanted for the strips, 1 for the game's own, which reads nothing.
function metricsrows.apply(alpha)
  alpha = math.max(alpha, LEAST)
  if alpha ~= drawn or (alpha < 1 and changed()) then
    paint(alpha)
  end
end

return metricsrows

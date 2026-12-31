-- Declares the texts an element draws, as a list of { id, default }, default being the src/settings/labels setting one
-- starts with. Pure.
local util = require("src/lib/util")

local labeldefs = {}

-- A label at place, 1 to 9 across then down from the top left, that shows unless on is false.
function labeldefs.new(id, place, on)
  local default = { on = on ~= false, place = place, outside = false, align = "center", full = false }
  default.x, default.y, default.size, default.colour = 0, 0, "hud", "hud"
  return { id = id, default = default }
end

-- One that starts outside the box it goes with: at place, 2 above it or 8 below it, lined up by align, "left",
-- "center" or "right", or 6 right of it, at its middle for "center".
function labeldefs.outside(id, place, align)
  local def = labeldefs.new(id, place)
  def.default.outside, def.default.align = true, align
  return def
end

-- One at place that starts with a text size of its own, in points.
function labeldefs.sized(id, place, size)
  local def = labeldefs.new(id, place)
  def.default.size = size
  return def
end

-- Each of list's default settings by id, in new tables.
function labeldefs.defaults(list)
  local out = {}
  for _, def in ipairs(list) do
    out[def.id] = util.copy(def.default)
  end
  return out
end

return labeldefs

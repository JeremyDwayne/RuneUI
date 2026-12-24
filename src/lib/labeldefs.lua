-- Declares the texts an element draws, as a list of { id, default }, default being the src/settings/labels setting one
-- starts with. Pure.
local util = require("src/lib/util")

local labeldefs = {}

-- A label at place, 1 to 9 across then down from the top left, that shows unless on is false.
function labeldefs.new(id, place, on)
  local default = { on = on ~= false, place = place, outside = false, align = "center" }
  default.x, default.y, default.size, default.colour = 0, 0, "hud", "hud"
  return { id = id, default = default }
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

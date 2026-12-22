-- Declares the labels an element draws, as a list of { id, label, default }: the name its Labels table shows and the
-- src/settings/labels setting it starts with. Pure, and requires nothing, so the data modules src/settings/style
-- reads can use it.
local labeldefs = {}

-- A label at place, 1 to 9 across then down from the top left, that shows unless on is false.
function labeldefs.new(id, title, place, on)
  local default = { on = on ~= false, place = place, x = 0, y = 0, size = "hud", colour = "hud" }
  return { id = id, label = title, default = default }
end

-- Each of list's default settings by id, in new tables.
function labeldefs.defaults(list)
  local out = {}
  for _, def in ipairs(list) do
    out[def.id] = {}
    for field, value in pairs(def.default) do
      out[def.id][field] = value
    end
  end
  return out
end

return labeldefs

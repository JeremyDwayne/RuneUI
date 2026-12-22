-- Icon ids for the data modules. The client gives nil for a name it lacks, which these leave out.
local ids = {}

-- The icon of item obj as a buff bar slot showing one reads it, minus the item's id, or nil for nil.
function ids.item(obj)
  return obj and -obj
end

-- The ids given as a list, in order, without the nils.
function ids.list(...)
  local out = {}
  for i = 1, select("#", ...) do
    out[#out + 1] = (select(i, ...))
  end
  return out
end

return ids

-- The icons a player changed: src/settings/tileicon records by key, each edited in place, for the abilities of the
-- cooldown bars and the buffs and debuffs. Pure.
local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")

local tileicons = {}

-- records is { [key] = record }, which the functions below change, and changed(preview) runs after each change, preview
-- saying it is only shown, as a colour drag is before its release. start, { [key] = record } or nil, is what a key has
-- until changed.
function tileicons.new(records, start, changed)
  start = start or {}
  -- Whether the last change was only shown.
  local previewed = false
  local icons = {}

  -- Puts art on key. same says whether it is what the key has. Returns whether it changed, or kept a previewed one.
  local function put(key, art, same, preview)
    if same and (preview or not previewed) then
      return false
    end
    records[key], previewed = art, preview
    changed(preview)
    return true
  end

  -- How the player changed key's icon, or nil. Read only.
  function icons.get(key)
    return records[key]
  end

  -- Puts one field of key's record in place, nil for what its bar or row shows, or with preview shows it. A value its
  -- check refuses changes nothing. Returns whether it changed, as src/settings/edits put.
  function icons.set(key, field, value, preview)
    local art = records[key]
    local checked = tileicon.check(field, value)
    if value ~= nil and checked == nil then
      return false
    end
    return put(key, tileicon.with(art, field, checked), checked == (art and art[field]), preview)
  end

  -- Puts setting, a src/settings/labels setting, in place as key's own for label id, nil for its bar's, or with
  -- preview shows it. Returns whether it changed, as src/settings/edits put.
  function icons.setLabel(key, id, setting, preview)
    local art = records[key]
    local own = art and art.labels and art.labels[id]
    local same = own == setting or own ~= nil and setting ~= nil and labels.same(own, setting)
    return put(key, tileicon.withLabel(art, id, setting), same, preview)
  end

  -- Puts key's icon back as it started, for most their own, whole and in place, drawn as those beside it are.
  function icons.reset(key)
    put(key, start[key], records[key] == start[key])
  end

  return icons
end

return tileicons

-- What the lists over a page's preview hold, as src/ui/picklist entries: the parts of a tab with what can be done to
-- each, and the icons of a bar.
local partlists = {}

-- parts, those of tab, with the one that adds another last. act is what the entries run: { add(), rename(part),
-- copy(part), remove(part) }.
function partlists.parts(tab, parts, act)
  local entries, heading = {}, nil
  -- An entry's key for running act's of that name on part, when part has what it needs.
  local function on(part, able, name)
    return able ~= nil and function()
      act[name](part)
    end or nil
  end
  for _, part in ipairs(parts) do
    if part.heading ~= heading then
      heading = part.heading
      entries[#entries + 1] = { heading = true, label = heading }
    end
    entries[#entries + 1] = {
      id = part.id,
      label = part.label,
      note = part.enable ~= nil and not part.enable.get() and "Off" or nil,
      rename = on(part, part.rename, "rename"),
      copy = on(part, part.duplicate, "copy"),
      remove = on(part, part.remove, "remove"),
    }
  end
  if tab.add ~= nil then
    entries[#entries + 1] = { label = "+ " .. tab.add.label, press = act.add }
  end
  return entries
end

-- The icons of a bar, a part's icons, under the entry for them all, whose id is nil.
function partlists.icons(icons)
  local entries = { { label = "All icons" } }
  for _, key in ipairs(icons.list()) do
    entries[#entries + 1] = {
      id = key,
      label = icons.name(key),
      picture = icons.picture(key),
      remove = function()
        icons.remove(key)
      end,
    }
  end
  return entries
end

return partlists

-- What the options window's lists hold, as src/ui/picklist entries: the parts of a tab with what can be done to each,
-- the icons of a bar, and the profiles.
local partlists = {}

-- parts, those of tab, with the one that adds another last. actions is what the entries run: { add(), rename(part),
-- copy(part), remove(part) }.
function partlists.parts(tab, parts, actions)
  local entries, heading = {}, nil
  -- What runs the action called name on part, or nil when part has nothing for it, which leaves its mark off the entry.
  local function on(part, needed, name)
    return needed ~= nil and function()
      actions[name](part)
    end or nil
  end
  for i, part in ipairs(parts) do
    if part.heading ~= heading and part.heading ~= nil then
      entries[#entries + 1] = { heading = true, label = part.heading }
    end
    heading = part.heading
    entries[#entries + 1] = {
      id = part.id,
      label = part.label,
      inner = heading ~= nil,
      moves = tab.move ~= nil and i > (tab.fixed or 0),
      note = part.enable ~= nil and not part.enable.get() and "Off" or nil,
      rename = on(part, part.rename, "rename"),
      copy = on(part, part.duplicate, "copy"),
      remove = on(part, part.remove, "remove"),
    }
  end
  if tab.add ~= nil then
    entries[#entries + 1] = { label = "+ " .. tab.add.label, press = actions.add }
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

-- The profiles, those of profiles, a src/settings/profiles list, each group under its name.
function partlists.profiles(profiles)
  local listed = {}
  for i, profile in ipairs(profiles.list()) do
    listed[i] = { id = profile.id, label = profile.name, heading = profile.group }
  end
  return partlists.parts({}, listed)
end

return partlists

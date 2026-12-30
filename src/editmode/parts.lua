-- The parts of the HUD that the player can place, by the name src/elements/view keeps each under: their stacking order,
-- what each is called, and which of them another's width can follow.
local bardefs = require("src/settings/bardefs")
local buffrows = require("src/data/buffrows")

local parts = {}

-- In stacking order, later ones on top, with the cooldown bars in use between BELOW and ABOVE and the added buff rows
-- last. Those have the titles the player gave them.
local BELOW = {
  { name = "player", label = "Player" },
  { name = "target", label = "Target" },
  { name = "boss", label = "Boss" },
  { name = "combatMode", label = "Combat mode" },
}
for _, def in ipairs(bardefs.BARS) do
  if def.name == bardefs.STACKS[1] then
    BELOW[#BELOW + 1] = { name = bardefs.GROUP, label = "Stack bars" }
  end
  BELOW[#BELOW + 1] = { name = def.name, label = def.label }
end
local ABOVE = { table.unpack(buffrows) }
for _, entry in ipairs({
  { name = "party", label = "Party" },
  { name = "meter", label = "Damage meter" },
  { name = "ammoIcon", label = "Ammo icon" },
  { name = "ammoText", label = "Ammo text" },
  { name = "sidebar", label = "Group sidebar" },
}) do
  ABOVE[#ABOVE + 1] = entry
end
local LABELS = {}
for _, list in ipairs({ BELOW, ABOVE }) do
  for _, entry in ipairs(list) do
    LABELS[entry.name] = entry.label
  end
end

-- The name of every part there is for saved, a src/settings/settings, in stacking order.
function parts.names(saved)
  local names = {}
  for _, entry in ipairs(BELOW) do
    names[#names + 1] = entry.name
  end
  for _, name in ipairs(saved.cooldownBarNames()) do
    names[#names + 1] = name
  end
  for _, entry in ipairs(ABOVE) do
    names[#names + 1] = entry.name
  end
  for _, name in ipairs(saved.addedBuffRowNames()) do
    names[#names + 1] = name
  end
  return names
end

function parts.label(saved, name)
  local record = LABELS[name] == nil and (saved.cooldownBar(name) or saved.addedBuffRow(name))
  return LABELS[name] or record and record.title or name
end

-- The same, short enough for a list of what a width follows.
function parts.short(saved, name)
  local def = bardefs.BY_NAME[name]
  return def and def.short or parts.label(saved, name)
end

-- What name's width can follow, as { id, label } choices of src/settings/settings' matchOf: nothing, what it is
-- anchored to, and each of elements, src/elements/view's by name, that is on and does not follow name itself.
function parts.widths(saved, elements, name)
  local choices, match = { { id = false, label = "Off" }, { id = "anchor", label = "Anchor" } }, saved.matchOf(name)
  for _, each in ipairs(parts.names(saved)) do
    local on = elements[each] ~= nil and elements[each].inUse ~= false and saved.canMatch(name, each)
    if on or each == match then
      choices[#choices + 1] = { id = each, label = parts.short(saved, each) }
    end
  end
  return choices
end

return parts

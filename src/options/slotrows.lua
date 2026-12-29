-- What the player's action bars hold, as rows for src/options/finder to list in slot order: a group for every bar
-- together, then one for each bar. Pure.
local presets = require("src/data/presets")
local savedappearance = require("src/settings/savedappearance")
local util = require("src/lib/util")

local slotrows = {}

-- The group of what any bar holds.
slotrows.ALL = "On your action bars"

-- The row of named, src/track/abilitybook names, that each icon stands for. The shared icon of a weapon's special is
-- the special attack's, and one row for two abilities gives way to theirs.
local function byIcon(named)
  local rows = {}
  for _, row in ipairs(named) do
    if row.sprite ~= nil and row.weapon == nil and presets.BY_HANDS[row.key] == nil then
      rows[row.sprite] = rows[row.sprite] or row
    end
  end
  return rows
end

-- The rows of bars, as src/game/adapter actionBars gives them, with those of named, src/track/abilitybook names. One
-- that is on a bar twice is there once, and what a cooldown bar cannot show, such as an emote, is left out. Returns
-- rows, the names of the groups that have any, slotrows.ALL first, and { [name] = { rows, filled } } for each bar,
-- filled being how many of its slots hold something.
function slotrows.read(bars, named)
  local rows, groups, held = {}, {}, {}
  local known = byIcon(named)
  local listed = {}

  -- Lists row with icon in group, under line, unless that has it already.
  local function add(group, row, icon, line)
    local id = group .. "\n" .. row.key
    if listed[id] then
      return nil
    end
    local copy = util.copy(row)
    copy.sprite, copy.source, copy.subtitle, copy.findOnly = icon, group, line, nil
    listed[id], copy.order = true, #rows
    rows[#rows + 1] = copy
    return copy
  end

  for i, bar in ipairs(bars) do
    local group, own = savedappearance.barName(i), {}
    for _, slot in ipairs(bar) do
      local row = slot.item or known[slot.icon]
      if row ~= nil then
        local key = slot.keybind and "Key " .. slot.keybind
        add(slotrows.ALL, row, slot.icon, group .. (key and ", " .. key or ""))
        own[#own + 1] = add(group, row, slot.icon, key)
      end
    end
    if #own > 0 then
      groups[#groups + 1] = group
      held[group] = { rows = own, filled = #bar }
    end
  end
  if #groups > 0 then
    table.insert(groups, 1, slotrows.ALL)
  end
  return rows, groups, held
end

return slotrows

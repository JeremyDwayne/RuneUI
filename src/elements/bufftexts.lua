-- How the time, stacks and name on the icons of a buff row draw: by the row's settings, and on an icon the player gave
-- labels of its own, by those.
local hudparts = require("src/elements/hudparts")
local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")

local bufftexts = {}

-- Each label's box at points on a size pixel tile, and how far in it sits; see labels.place. The time sits in the
-- middle, the stacks at the top right and the name along the bottom by default, each as tall as the text needs.
local SPOTS = {
  time = function(size, points)
    return { w = size, h = math.max(11, points) + 2, padX = 0, padY = 1 }
  end,
  stacks = function(size, points)
    return { w = size - 3, h = math.max(12, points + 2), padX = 2, padY = 1 }
  end,
  name = function(size, points)
    return { w = size - 2, h = points + 2, padX = 1, padY = 1 }
  end,
}

-- The resolved style of each label by settings, one by BUFF_LABELS id, in look on icons size pixels square: { time,
-- stacks, name, reach, bars }, each of the first three with its spot as labels.place takes it and under, whether it is
-- under the icon, where the icon's bar goes. reach is their labels.reach, and bars holds the styles on a timer bar,
-- whose name and time keep the HUD's text size, by their role in the row's timeRole.
local function resolve(settings, look, size, timeRole)
  local text = {
    time = hudparts.resolveTime(settings.Time, look, size),
    stacks = hudparts.resolve(settings.Stacks, look, "small"),
    name = hudparts.resolve(settings.Name, look, "small"),
  }
  for name, r in pairs(text) do
    r.spot = SPOTS[name](size, r.points)
    r.under = r.outside and labels.shownPlace(r.setting) == 8
  end
  local time = hudparts.resolve(settings.Time, look, timeRole or "small")
  text.reach = labels.reach(settings)
  text.bars = { name = time, time = time, stacks = text.stacks }
  return text
end

-- How far text, what an icon's labels draw by, reaches out from side of the icon, "top", "bottom", "left" or "right".
function bufftexts.past(text, side)
  local far = 0
  for name in pairs(SPOTS) do
    far = math.max(far, labels.past(text[name].setting, text[name].points, side))
  end
  return far
end

-- settings, a row's label settings by BUFF_LABELS id, with what own, an icon's src/settings/tileicon record, changes,
-- but for its name while namesAlike.
local function iconSettings(own, settings, namesAlike)
  local out = {}
  for id, setting in pairs(settings) do
    out[id] = namesAlike and id == "Name" and setting or tileicon.label(own, id, setting)
  end
  return out
end

-- The texts of the row def, a src/data/buffrows entry, with namesAlike where every icon's name goes by the row's
-- settings, whatever it has on its bar:
--
-- - setLook(look, added) takes a src/settings/style look, and the record of an added row, nil for a built-in one, whose
--   labels go before the look's.
-- - sizeTo(size) fits them to icons size pixels square.
-- - of(own) gives what those of an icon draw by, resolve's, own being its src/settings/tileicon record or nil.
function bufftexts.create(def)
  local texts = {}
  local look, settings, shownSize, row = nil, nil, nil, nil
  -- resolve of each icon with labels of its own, by its record, which a change to it replaces.
  local byIcon = nil

  function texts.setLook(newLook, added)
    look, settings, shownSize = newLook, {}, nil
    for _, label in ipairs(tileicon.BUFF_LABELS) do
      settings[label.id] = added and added.labels[label.id] or look.labels[def.name .. label.id]
    end
  end

  function texts.sizeTo(size)
    if size ~= shownSize then
      shownSize, row = size, resolve(settings, look, size, def.timeRole)
      byIcon = setmetatable({}, { __mode = "k" })
    end
  end

  function texts.of(own)
    if own == nil or own.labels == nil then
      return row
    end
    if byIcon[own] == nil then
      byIcon[own] = resolve(iconSettings(own, settings, def.namesAlike), look, shownSize, def.timeRole)
    end
    return byIcon[own]
  end

  return texts
end

return bufftexts

-- How the player changed an ability's icon: { icon, zoom, x, y, background, border, text, labels }, icon the sprite id,
-- or minus the item id, shown in place of its own, zoom a percent of the tile, x and y a nudge in percent of the tile,
-- background a src/lib/colour and border a src/settings/tileborder in place of its bar's, text the name its tile shows,
-- and labels = { [id] = setting }, a src/settings/labels setting for each label that no longer follows its bar's. All
-- but zoom, x and y are nil until set. A buff's or debuff's icon has one for its background, border, text and labels,
-- and for its alertBorder and alertFlash, which src/settings/alerts describes. Pure.
--
-- The on of such a label is true, false, or "bar" to show or not as its bar's does.
local alerts = require("src/settings/alerts")
local fields = require("src/settings/fields")
local ids = require("src/data/ids")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local tileicon = {}

tileicon.ZOOM = { min = 100, max = 300, step = 10 }
tileicon.NUDGE = { min = -50, max = 50 }
-- The longest name an icon can be given.
tileicon.TEXT_MAX = 12

-- The background behind every icon until the player picks another: a light stone, so the dark icons of potions,
-- weapons and ammo show on it.
tileicon.BACKGROUND = 0x8f8674
-- The background or border, by field, of an icon with none of its own nor of its bar's or row's, while the HUD's
-- borders take shape, a src/settings/savedappearance hudBorder.
function tileicon.default(field, shape)
  return field == "border" and tileborder.HUD[shape] or tileicon.BACKGROUND
end

-- The background or border, by field, that record, a cooldown bar's or the ammo icon's settings, gives its icons.
function tileicon.forRecord(record, field, shape)
  local value = record[field]
  return value == "default" and tileicon.default(field, shape) or value
end

-- The labels a cooldown bar's tiles draw, in the order its page lists them.
tileicon.LABELS = {
  labeldefs.new("buff", 5),
  labeldefs.new("seconds", 5),
  labeldefs.new("keybind", 7),
  labeldefs.new("count", 3),
  labeldefs.new("name", 2, false),
  labeldefs.new("itemName", 2),
}

-- The labels the icon of a buff or debuff draws, in the order the Buffs and debuffs page lists them.
tileicon.BUFF_LABELS = {
  labeldefs.new("Time", 5),
  labeldefs.new("Stacks", 3),
  labeldefs.new("Name", 8, false),
}
-- Every label an icon can have settings of its own for.
local ALL_LABELS = { table.unpack(tileicon.LABELS) }
table.move(tileicon.BUFF_LABELS, 1, #tileicon.BUFF_LABELS, #ALL_LABELS + 1, ALL_LABELS)

-- The settings of the labels in saved, a stored table, or nil with none.
local function ownLabels(saved)
  local own = {}
  for _, def in ipairs(ALL_LABELS) do
    local from = util.tableOr(saved)[def.id]
    if type(from) == "table" then
      local setting = labels.setting(from, def.default)
      own[def.id] = from.on == "bar" and labels.with(setting, "on", "bar") or setting
    end
  end
  return next(own) ~= nil and own or nil
end

-- The record of an icon the player has not changed.
tileicon.DEFAULT = { zoom = 100, x = 0, y = 0 }
local DEFAULT = tileicon.DEFAULT
local FIELDS = {
  icon = {
    check = function(value)
      value = type(value) == "number" and math.tointeger(value) or nil
      return value ~= 0 and value or nil
    end,
  },
  zoom = fields.number(tileicon.ZOOM, DEFAULT.zoom),
  x = fields.number(tileicon.NUDGE, DEFAULT.x),
  y = fields.number(tileicon.NUDGE, DEFAULT.y),
  background = { check = fields.rgb },
  border = { check = tileborder.check },
  alertBorder = { check = tileborder.check },
  alertFlash = {
    check = function(value)
      return value ~= "default" and alerts.FIELDS.alertFlash.check(value) or nil
    end,
  },
  text = {
    check = function(value)
      return util.title(value, tileicon.TEXT_MAX)
    end,
  },
  labels = { check = ownLabels },
}

-- value as field holds it, or nil when it is not one.
function tileicon.check(field, value)
  return FIELDS[field].check(value)
end

-- A record from saved, a stored table, dropping malformed fields, or nil when it changes nothing.
function tileicon.read(saved)
  local art = fields.read(FIELDS, saved)
  return fields.saving(FIELDS, art) ~= nil and art or nil
end

-- What an icon starts with until the player changes it, by key: the ammo's name along the top and its count at the
-- bottom left, which has no keybind.
tileicon.START = {
  [ids.AMMO_KEY] = tileicon.read({ labels = { itemName = { place = 2 }, count = { place = 7 } } }),
}

-- An icon that starts with changes and has none left, as it is saved, so it does not start with them again.
tileicon.UNCHANGED = { zoom = DEFAULT.zoom }

-- art as it is saved, only what it changes. A label's setting always holds its on, so one that matches the label's
-- default is still the icon's own.
function tileicon.saving(art)
  local out = fields.saving(FIELDS, art)
  if art.labels ~= nil then
    out.labels = {}
    for _, def in ipairs(ALL_LABELS) do
      local setting = art.labels[def.id]
      if setting ~= nil then
        local changes = labels.changes(setting, def.default) or {}
        changes.on = setting.on
        out.labels[def.id] = changes
      end
    end
  end
  return out
end

-- A copy of map, a table or nil, with value under key.
local function set(map, key, value)
  local copy = util.copy(map)
  copy[key] = value
  return copy
end

-- art, a record or nil, with field set to value, or nil when that leaves nothing changed.
function tileicon.with(art, field, value)
  return tileicon.read(set(art, field, value))
end

-- art, a record or nil, with setting as label id's own, nil to follow its bar's, or nil when that leaves nothing
-- changed.
function tileicon.withLabel(art, id, setting)
  return tileicon.with(art, "labels", set(art and art.labels, id, setting))
end

-- What label id of an icon drawn by art, a record or nil, draws by: setting, its bar's, or its own, with the bar's on
-- where that is "bar".
function tileicon.label(art, id, setting)
  local own = art and art.labels and art.labels[id]
  if own == nil then
    return setting
  end
  return own.on == "bar" and labels.with(own, "on", setting.on) or own
end

-- Whether art, a record or nil, draws its icon at another size or place than the whole tile, which needs a clip.
function tileicon.clips(art)
  return art ~= nil and (art.zoom ~= 100 or art.x ~= 0 or art.y ~= 0)
end

-- Where art, or nil for none, puts its icon in a tile side pixels square: its left, top and size.
function tileicon.box(side, art)
  art = art or DEFAULT
  local size = (side * art.zoom + 50) // 100
  return (side - size) // 2 + side * art.x // 100, (side - size) // 2 + side * art.y // 100, size
end

return tileicon

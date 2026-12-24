-- The options rows for the texts a HUD element draws. Each is a tick, or a list when the text has formats to pick from,
-- with the rest of its src/settings/labels setting behind its gear.
local labels = require("src/settings/labels")
local rows = require("src/options/rows")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")

local textrows = {}

local PLACEMENTS = { { id = false, label = "Inside" }, { id = true, label = "Outside" } }
local OFF = { id = "off", label = "Off" }
local BAR = { id = "bar", label = "Inherit (Bar)" }
local OWN = { BAR, { id = "on", label = "On" }, OFF }

-- A source of texts that draw in the font and colour of appearance, the saved one. get(id) gives a text's setting,
-- set(id, field, value, unsaved) saves one field of it, and points(id, step) says how big it draws while it follows the
-- text size of appearance, step points from the size it was made for. icon says the texts are on an icon, which one can
-- also sit outside.
function textrows.source(appearance, get, set, points, icon)
  return {
    get = get,
    set = set,
    points = function(id)
      return points(id, appearance.textStep)
    end,
    family = appearance.font,
    rgb = (style.textRgb(appearance.textColour)),
    icon = icon,
  }
end

-- Makers of rows for the texts of source, as textrows.source gives it. Each takes a label, the text's id and last more,
-- optional, with placed or styled as false for a text whose place, or whose size and colour, are not its own to set.
function textrows.over(source)
  local function points(id)
    local size = source.get(id).size
    return size == "hud" and source.points(id) or size
  end

  -- The rows for where text id sits, how big it is and its colour.
  local function settingRows(id, more)
    local setting = source.get(id)
    more = more or {}
    local over = rows.over(function(field)
      return source.get(id)[field]
    end, function(field, value, unsaved)
      source.set(id, field, value, unsaved)
    end)
    local position = {
      kind = "places",
      label = "Position",
      picker = setting.outside and "outside" or "inside",
      get = function()
        return labels.shownPlace(source.get(id))
      end,
      set = function(place)
        source.set(id, "place", place)
      end,
    }
    return {
      rows.when(more.placed ~= false, {
        source.icon and over.pick("Placement", "outside", PLACEMENTS) or false,
        position,
        rows.when(labels.aligns(setting), { over.pick("Text align", "align", labels.ALIGNS) }),
        over.number("X offset", "x", labels.NUDGE),
        over.number("Y offset", "y", labels.NUDGE),
      }),
      rows.when(more.styled ~= false, {
        over.number("Text size", "size", labels.SIZE, {
          get = function()
            return points(id)
          end,
          drawn = function(size)
            return labels.fontAt(source.family, size)
          end,
        }),
        over.colour("Text colour", "colour", labels.COLOURS, function(value)
          return labels.rgb(value) or source.rgb
        end),
        over.tick("Inherit size from Global", "size", {
          get = function()
            return source.get(id).size == "hud"
          end,
          set = function(follows)
            source.set(id, "size", follows and "hud" or points(id))
          end,
        }),
      }),
    }
  end

  local texts = {}

  -- The row of a text that always shows, a gear alone.
  function texts.more(label, id, more)
    return {
      kind = "more",
      label = label,
      gear = function()
        return settingRows(id, more)
      end,
    }
  end

  -- The row that shows the text or not.
  function texts.tick(label, id, more)
    local row = texts.more(label, id, more)
    row.kind = "tick"
    row.get = function()
      return source.get(id).on
    end
    row.set = function(on)
      source.set(id, "on", on)
    end
    return row
  end

  -- The row of a text with formats, choices of { id, label }, which get() reads and set(format) saves. Off hides it.
  function texts.pick(label, id, choices, get, set, more)
    local row = texts.more(label, id, more)
    row.kind, row.choices = "pick", { OFF, table.unpack(choices) }
    row.get = function()
      return source.get(id).on and get() or OFF.id
    end
    row.set = function(format)
      source.set(id, "on", format ~= OFF.id)
      if format ~= OFF.id then
        set(format)
      end
    end
    return row
  end

  return texts
end

-- textrows.over for the texts saved with the appearance. roles names the src/settings/style role each draws in by id,
-- body for one it leaves out.
function textrows.element(ctx, roles)
  local saved = ctx.saved
  return textrows.over(textrows.source(
    saved.appearance(),
    function(id)
      return saved.appearance().labels[id]
    end,
    ctx.saves("setElementLabel"),
    function(id, step)
      return style.ROLES[roles[id] or "body"] + step
    end
  ))
end

-- Makers of rows for the texts of one icon, which follow its bar's until they have settings of their own. bar is the
-- source of the bar's texts, own(id) gives the icon's setting or nil, and put(id, setting, unsaved) saves one, nil to
-- follow the bar's again.
function textrows.icon(bar, own, put)
  local function get(id)
    return own(id) or bar.get(id)
  end
  local texts = textrows.over(setmetatable({
    get = get,
    set = function(id, field, value, unsaved)
      local setting = labels.with(get(id), field, value)
      -- A colour drag that is cancelled ends by showing the bar's colour again, which is not one of its own.
      local back = unsaved and labels.same(setting, bar.get(id))
      put(id, not back and setting or nil, unsaved)
    end,
  }, { __index = bar }))
  local icon = {}

  -- The list that has text id follow the bar's, shows it or hides it. more is as textrows.over takes it.
  function icon.pick(label, id, more)
    local row = texts.tick(label, id, more)
    row.kind, row.choices = "pick", OWN
    row.get = function()
      local held = own(id)
      return held == nil and BAR.id or held.on and "on" or OFF.id
    end
    row.set = function(choice)
      put(id, choice ~= BAR.id and labels.with(get(id), "on", choice == "on") or nil)
    end
    row.raw = {
      get = function()
        return own(id)
      end,
      set = function(setting)
        put(id, setting)
      end,
    }
    return row
  end

  -- The field for a name to show in place of the icon's own, named. read() gives the one set or nil, and save(name)
  -- saves one, nil for none. id is the text it draws in, which a name typed turns on, and clearing it again puts back.
  function icon.name(id, named, read, save)
    local shown = labels.with(bar.get(id), "on", true)
    return {
      kind = "field",
      label = "Custom name",
      max = tileicon.TEXT_MAX,
      empty = named,
      get = function()
        return read() or ""
      end,
      set = function(typed)
        local name, held = tileicon.check("text", typed), own(id)
        save(name)
        if name ~= nil and not get(id).on then
          put(id, labels.with(get(id), "on", true))
        elseif name == nil and held ~= nil and labels.same(held, shown) then
          put(id, nil)
        end
      end,
    }
  end

  return icon
end

return textrows

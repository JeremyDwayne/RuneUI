-- The options rows for the texts a HUD element draws. Each is a tick, or a list when the text has formats to pick from,
-- with the rest of its src/settings/labels setting behind its gear. The makers take a source of the texts:
--
-- appearance                        the saved appearance, whose font, text size and text colour the texts follow
-- font                              optional, the part's own, or "hud" to follow that one
-- colourOf(id)                      optional, the rgb text id draws in with none of its own, nil for the text colour
-- get(id)                           the setting of the text called id
-- set(id, field, value, unsaved)    saves one field of it
-- points(id, step)                  its size while it follows the text size, step points from what it was made for
-- onIcon                            true for texts on an icon, which can also sit outside it
-- onBar                             true for texts that go at any place on and round a bar
-- anySize                           true for texts in Noto Sans past their font's largest size
local labels = require("src/settings/labels")
local rows = require("src/options/rows")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local textrows = {}

-- The colours of a text that draws in one of its part's until it has its own.
local DEFAULT_COLOURS = { { id = labels.COLOURS[1].id, label = "Default" }, table.unpack(labels.COLOURS, 2) }
local OFF = { id = "off", label = "Off" }
local BAR = rows.INHERIT_BAR
local OWN = { BAR, { id = "on", label = "On" }, OFF }

-- Makers of rows for the texts of source. Each takes a label, the text's id and last options, optional: { placed,
-- styled, named, more }, the first two false for a text whose place, or whose size and colour, the player cannot set,
-- named true for the name of an icon beside others, and more the rows that go under those.
function textrows.over(source)
  local appearance = source.appearance
  local family = style.ownOr(source.font or "hud", appearance.font)
  local textRgb = (style.textRgb(appearance.textColour))

  -- How big text id draws now.
  local function points(id)
    local size = source.get(id).size
    return size == "hud" and source.points(id, appearance.textStep) or size
  end

  -- The row for where text id sits, by over, src/options/rows makers for it. Its raw holds the text's offsets too, so
  -- Apply to leaves one that has to sit on its frame where it is when the text copied is outside its own.
  local function placeRow(id, over)
    local function move(at)
      for field, value in pairs(at) do
        source.set(id, field, value)
      end
    end
    local function barPlace()
      return labels.barPlace(source.get(id))
    end
    local raw = {
      get = function()
        local at, setting = labels.atBarPlace(barPlace()), source.get(id)
        at.x, at.y = setting.x, setting.y
        return at
      end,
      set = function(at)
        if source.onBar or source.onIcon or not at.outside then
          move(at)
        end
      end,
    }
    if source.onBar then
      return over.places("Position", "place", "tags", {
        get = barPlace,
        set = function(place)
          move(labels.atBarPlace(place))
        end,
        raw = raw,
      })
    end
    return over.places("Position", "place", source.get(id).outside and "outside" or "inside", {
      get = function()
        return labels.shownPlace(source.get(id))
      end,
      raw = raw,
    })
  end

  -- The rows for where text id sits, how big it is and its colour.
  local function settingRows(id, options)
    local setting, partRgb = source.get(id), source.colourOf and source.colourOf(id)
    options = options or {}
    local over = rows.over(function(field)
      return source.get(id)[field]
    end, function(field, value, unsaved)
      source.set(id, field, value, unsaved)
    end)
    return {
      rows.when(nil, options.placed ~= false, {
        source.onIcon and over.pick("Placement", "outside", rows.PLACEMENTS) or false,
        placeRow(id, over),
        source.onIcon and rows.when("Placement", labels.aligns(setting), {
          over.pick("Text align", "align", labels.ALIGNS),
          options.named and over.tick("Shorten to fit", "full", {
            get = function()
              return not source.get(id).full
            end,
            set = function(shorten)
              source.set(id, "full", not shorten)
            end,
          }),
        }),
        over.number("X offset", "x", labels.NUDGE, { raw = false }),
        over.number("Y offset", "y", labels.NUDGE, { raw = false }),
      }),
      rows.when(nil, options.styled ~= false, {
        over.number("Text size", "size", labels.SIZE, {
          get = function()
            return points(id)
          end,
          fontOf = function(size)
            return labels.fontAt(source.anySize and style.familyFor(family, size) or family, size)
          end,
          raw = {
            get = function()
              return source.get(id).size
            end,
            set = function(size)
              source.set(id, "size", size)
            end,
          },
        }),
        over.colour("Text colour", "colour", partRgb and DEFAULT_COLOURS or labels.COLOURS, function(value)
          return labels.rgb(value) or partRgb or textRgb
        end),
        over.tick("Inherit size from Global", "size", {
          get = function()
            return source.get(id).size == "hud"
          end,
          set = function(follows)
            source.set(id, "size", follows and "hud" or points(id))
          end,
          raw = false,
        }),
      }),
      options.more or false,
    }
  end

  local texts = {}

  -- The row of a text that always shows, a gear alone.
  function texts.alwaysShown(label, id, options)
    return {
      kind = "gear",
      label = label,
      gear = function()
        return settingRows(id, options)
      end,
    }
  end

  -- The row that shows the text or not.
  function texts.tick(label, id, options)
    local row = texts.alwaysShown(label, id, options)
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
  function texts.pick(label, id, choices, get, set, options)
    local row = texts.alwaysShown(label, id, options)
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
-- body for one it leaves out. Optional are colours, the rgb of each that draws in one of its own, and more, any other
-- keys of the source.
function textrows.element(ctx, roles, colours, more)
  local saved = ctx.saved
  local source = util.copy(more)
  source.appearance = saved.appearance()
  source.get = function(id)
    return saved.appearance().labels[id]
  end
  source.set = ctx.saves("setElementLabel")
  source.points = function(id, step)
    return style.ROLES[roles[id] or "body"] + step
  end
  source.colourOf = function(id)
    return colours and colours[id]
  end
  return textrows.over(source)
end

-- The field for a name an icon shows in place of its own, named. read() gives the one set or nil, and save(name) saves
-- one, nil for none.
function textrows.customName(named, read, save)
  return {
    kind = "field",
    label = "Custom name",
    max = tileicon.TEXT_MAX,
    empty = named,
    get = function()
      return read() or ""
    end,
    set = function(typed)
      save(tileicon.check("text", typed))
    end,
    raw = { get = read, set = save },
  }
end

-- Makers of rows for the texts of one icon, which follow its bar's until they have settings of their own. bar is the
-- source of the bar's texts, record() gives the icon's src/settings/tileicon record or nil, and put(id, setting,
-- unsaved) saves the setting of one, nil to follow the bar's again.
function textrows.icon(bar, record, put)
  local function own(id)
    local art = record()
    return art and art.labels and art.labels[id]
  end
  local function get(id)
    return tileicon.label(record(), id, bar.get(id))
  end
  -- The bar's setting for text id, as one of the icon's own that shows or not as the bar's does.
  local function start(id)
    return labels.with(bar.get(id), "on", BAR.id)
  end
  -- Saves setting as the icon's own for text id, or none of its own when it says no more than the bar's.
  local function change(id, setting, unsaved)
    put(id, not labels.same(setting, start(id)) and setting or nil, unsaved)
  end
  local texts = textrows.over(setmetatable({
    get = get,
    set = function(id, field, value, unsaved)
      change(id, labels.with(own(id) or start(id), field, value), unsaved)
    end,
  }, { __index = bar }))
  local icon = {}

  -- The list that has text id show as the bar's does, always or never. Picking the first also takes away what the text
  -- has of its own. options is as textrows.over's makers take it.
  function icon.pick(label, id, options)
    local row = texts.tick(label, id, options)
    local behind = row.gear
    row.kind, row.choices = "pick", OWN
    -- A text that does not show has nothing to set.
    row.gear = function()
      return get(id).on and behind() or {}
    end
    row.get = function()
      local setting = own(id)
      if setting == nil or setting.on == BAR.id then
        return BAR.id
      end
      return setting.on and "on" or OFF.id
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

  -- textrows.customName for the icon, id being the text it draws in. Typing a name turns that on where the bar's is
  -- off, and clearing it has the text show as the bar's does again.
  function icon.name(id, named, read, save)
    local row = textrows.customName(named, read, save)
    local saveTyped = row.set
    row.set = function(typed)
      local setting = own(id)
      saveTyped(typed)
      local name = read()
      if name ~= nil and not get(id).on then
        put(id, labels.with(get(id), "on", true))
      elseif name == nil and setting ~= nil and setting.on == true and not bar.get(id).on then
        change(id, labels.with(setting, "on", BAR.id))
      end
    end
    return row
  end

  return icon
end

return textrows

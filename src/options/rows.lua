-- The settings of the options pages as rows: each { kind, label, get(), set(value, unsaved) } with what its kind takes,
-- which src/ui/form draws. unsaved only shows a value, as while it is dragged. Any row may also have:
--
-- gear()  the rows behind its gear, or for a colour at the foot of its popup
-- idle    true while it would change nothing, when its page leaves it out
-- id      what Apply to and Reset match it by, when another row of its part has its label
-- raw     { get(), set(value) }, all that it and its gear save, when get and set do not hold it
-- link    true when it only opens another page
--
-- A page builds its rows with the makers here, so one setting has the same name and control wherever it is.
local grows = require("src/lib/grows")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local rows = {}

-- list, rows with false and lists of rows among them as util.flat takes, each row marked idle unless shown.
function rows.when(shown, list)
  for _, row in ipairs(util.flat(list)) do
    row.idle = row.idle or not shown
  end
  return list
end

-- Makers of rows over saved settings that get(field) reads and set(field, value, unsaved) saves. Each takes a label, a
-- field, what its kind takes and more, any other keys of the row, whose own get and set come before the field's.
function rows.over(get, set)
  local function reads(field)
    return {
      get = function()
        return get(field)
      end,
      set = function(value, unsaved)
        set(field, value, unsaved)
      end,
    }
  end
  local function row(kind, label, field, more)
    local made = reads(field)
    made.kind, made.label = kind, label
    for key, value in pairs(more or {}) do
      made[key] = value
    end
    return made
  end
  local over = {}

  function over.tick(label, field, more)
    return row("tick", label, field, more)
  end

  -- limits: { min, max, step }.
  function over.number(label, field, limits, more)
    local made = row("number", label, field, more)
    made.limits = limits
    return made
  end

  -- choices: { id, label } each.
  function over.pick(label, field, choices, more)
    local made = row("pick", label, field, more)
    made.choices = choices
    return made
  end

  -- A src/options/colourpicker setting: rgbOf(value) is the colour a value stands for. more may have summary, the words
  -- its box shows in place of the colour's name, with summaries, { label } for each they can be.
  function over.colour(label, field, choices, rgbOf, more)
    local made = row("colour", label, field, more)
    made.choices, made.rgbOf = choices, rgbOf
    return made
  end

  -- The same for a colour that can change with health, by the src/lib/healthcolour value healthField keeps.
  function over.healthColour(label, field, healthField, choices, rgbOf)
    local made = over.colour(label, field, choices, rgbOf)
    made.health = reads(healthField)
    made.raw = {
      get = function()
        return { get(field), get(healthField) }
      end,
      set = function(both)
        set(field, both[1])
        set(healthField, both[2])
      end,
    }
    return made
  end

  return over
end

-- The rows for the way icons, bars or frames grow, a src/lib/grows id that source.get() reads and source.set(id) saves.
-- source.lines lists the directions, source.noun is what grows, such as "Icons", and source.per(column) makes the
-- number row for how many go in a line. source.id tells apart two such sets of one part.
function rows.grow(source)
  local prefix = source.id or ""
  local function held()
    return grows.BY_ID[source.get()] or { line = source.get(), wrap = "off" }
  end
  local way = held()
  local per = source.per(way.column)
  per.id, per.label = prefix .. "per line", source.noun .. (way.column and " per column" or " per row")
  local choices = grows.wraps(way.line)
  return {
    {
      kind = "pick",
      id = prefix .. "direction",
      label = "Grow direction",
      choices = source.lines,
      get = function()
        return held().line
      end,
      set = function(line)
        source.set(grows.with(line, held().wrap))
      end,
    },
    rows.when(#choices > 1, {
      {
        kind = "pick",
        id = prefix .. "wrap",
        label = "Wrap",
        choices = choices,
        get = function()
          return held().wrap
        end,
        set = function(wrap)
          source.set(grows.with(held().line, wrap))
        end,
      },
      rows.when(way.wrap ~= "off", { per }),
    }),
  }
end

-- The Width row of a part that can match the width of another. It shows drawn(), how wide the part is now, and a width
-- typed there becomes its own. get(field) reads and set(field, value) saves its width and match.
function rows.width(limits, get, set, drawn)
  return {
    kind = "number",
    label = "Width",
    limits = limits,
    get = drawn,
    set = function(width)
      set("match", false)
      set("width", width)
    end,
    raw = {
      get = function()
        return get("width")
      end,
      set = function(width)
        set("width", width)
      end,
    },
  }
end

-- The rows for when a part shows, over a src/track/showrules rule that get() reads and set(rule) saves: when at all,
-- and with which combat styles and weapon.
function rows.rule(get, set)
  local over = rows.over(function(field)
    return get()[field]
  end, function(field, value)
    set(showrules.with(get(), field, value))
  end)
  local styles = {
    kind = "styles",
    label = "Combat styles",
    get = get,
    set = function(rule)
      set(showrules.with(get(), "styles", rule.styles))
    end,
  }
  return {
    over.pick("Visibility", "show", showrules.SHOWS),
    styles,
    over.pick("Weapon type", "hands", showrules.HANDS),
  }
end

-- The last two of rows.rule, for what only follows the weapon.
function rows.weapon(get, set)
  local _, styles, hands = table.unpack(rows.rule(get, set))
  return { styles, hands }
end

-- A row for what is set on Global settings: a button that opens it.
function rows.onGlobal(ctx, label)
  return {
    kind = "button",
    label = label,
    text = "Global settings",
    link = true,
    press = function()
      ctx.open("global")
    end,
  }
end

-- Sets the rows that to() gives as from, another part's or profile's list of them, has them, each by the row of its id
-- or label, with what their gears hold. to() runs for each, as one row can change which others there are.
function rows.copy(from, to)
  for _, row in ipairs(util.flat(from)) do
    local key, other = row.id or row.label, nil
    for _, each in ipairs(util.flat(to())) do
      other = (each.id or each.label) == key and each or other
    end
    if other ~= nil and row.raw ~= nil then
      other.raw.set(row.raw.get())
    elseif other ~= nil then
      if row.set ~= nil then
        other.set(row.get())
      end
      if row.gear ~= nil then
        rows.copy(row.gear(), other.gear)
      end
    end
  end
end

return rows

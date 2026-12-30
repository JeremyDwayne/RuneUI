-- The settings of the options pages as rows, which src/ui/form draws. A page builds its rows with the makers here, so
-- one setting has the same name and control wherever it is. A row is { kind, label, get(), set(value, unsaved) }, where
-- unsaved only shows a value, as while it is dragged, with what its kind takes:
--
-- kind       control                       takes
-- tick       a check box
-- number     - field +                     limits { min, max, step }; fontOf(n), optional, as src/ui/controls' stepper
-- slider     a slider for a percent        limits
-- pick       a select list                 choices, { id, label } each
-- colour     a colour's box and popup      choices, rgbOf(value) and optionally summary, summaries and health, as
--                                          src/ui/swatch and src/options/colourpicker take them
-- swatches   a small box for each colour   gear(), colour rows that each have a combat style
--
-- styles     a toggle per combat style     its value is a src/track/showrules rule
-- places     a grid of squares             picker, a src/ui/placepicker one
-- field      a text field                  max, the most characters, and empty, what it reads while empty
-- button     a button                      text and press(), in place of get and set
-- gear       its gear alone                gear(), in place of get and set
-- note       words at the right            text, in place of get and set
-- heading    a heading over rows           its label alone
-- help       two lines of small text       its label alone
--
-- Any row may also have:
--
-- gear()     the rows behind its gear, or for a colour at the foot of its popup
-- idle       set while it would change nothing, as rows.when says: the label of the row it waits on, or true
-- id         what Apply to and Reset match it by, when another row of its part has its label
-- raw        { get(), set(value) }, all that it and its gear save, when get and set do not hold it, or false for a row
--            Apply to and Reset leave alone
-- link       true when it only opens another page
local grows = require("src/lib/grows")
local parts = require("src/editmode/parts")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local rows = {}

-- The choices that leave a setting to the bar the icon is on, and to Global settings, and those of whether a text or an
-- edge is in its icon.
rows.INHERIT_BAR = { id = "bar", label = "Inherit (Bar)" }
rows.INHERIT_GLOBAL = { id = "default", label = "Inherit (Global)" }
rows.PLACEMENTS = { { id = false, label = "Inside" }, { id = true, label = "Outside" } }

-- Marks the rows of list idle unless shown, such as those for icons while a bar shows as timer bars: the page and Apply
-- to leave them out, and Reset puts them back with the rest. on is the label of the row that brings them once changed,
-- which the search offers for them, or nil. For a row its part never has, write `has and row` in the list instead. list
-- may hold false and further lists, as util.flat takes, and is returned.
function rows.when(on, shown, list)
  for _, row in ipairs(util.flat(list)) do
    -- Where one call is inside another, its rows wait on the outer's row first.
    row.idle = not shown and (on or true) or row.idle
  end
  return list
end

-- Makers of rows over saved settings that get(field) reads and set(field, value, unsaved) saves, with those two. Each
-- takes a label, a field, what its kind takes and more, any other keys of the row, whose own get and set come before
-- the field's.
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
  local over = { get = get, set = set }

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

  -- picker: the src/ui/placepicker one that shows the places.
  function over.places(label, field, picker, more)
    local made = row("places", label, field, more)
    made.picker = picker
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
  -- The direction saved. A buff bar's can be Default, which is not one of src/lib/grows.
  local function saved()
    return grows.BY_ID[source.get()] or { line = source.get(), wrap = "off" }
  end
  local way = saved()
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
        return saved().line
      end,
      set = function(line)
        source.set(grows.with(line, saved().wrap))
      end,
    },
    rows.when("Grow direction", #choices > 1, {
      {
        kind = "pick",
        id = prefix .. "wrap",
        label = "Wrap",
        choices = choices,
        get = function()
          return saved().wrap
        end,
        set = function(wrap)
          source.set(grows.with(saved().line, wrap))
        end,
      },
      rows.when("Wrap", way.wrap ~= "off", { per }),
    }),
  }
end

-- The row for what the width of the element called name follows.
function rows.match(ctx, name)
  return {
    kind = "pick",
    label = "Match width",
    choices = parts.widths(ctx.saved, ctx.elements, name),
    get = function()
      return ctx.saved.matchOf(name)
    end,
    set = ctx.saves("setMatch", name),
  }
end

-- The number row size, for how wide the element called name is or each of its icons, which shows the width it draws at
-- while that follows another's. One typed there becomes its own. With apart, set where the HUD now shows the element by
-- other settings, the row has nothing to do with that width.
function rows.fitted(ctx, name, size, apart)
  local get, set = size.get, size.set
  size.raw = { get = get, set = set }
  size.get = function()
    return not apart and ctx.fitOf(name) or get()
  end
  size.set = function(value, unsaved)
    if not apart and ctx.saved.matchOf(name) ~= false then
      ctx.saved.setMatch(name, false)
    end
    set(value, unsaved)
  end
  return size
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

-- The row for which bar an icon is on, starting at the one called name. bars lists those it can be on, { id, label }
-- each, and move(from, to) moves it, or returns why it cannot.
function rows.bar(ctx, name, bars, move)
  local at = name
  return {
    kind = "pick",
    label = "Bar",
    choices = bars,
    get = function()
      return at
    end,
    set = function(to)
      if to == at then
        return
      end
      local why = move(at, to)
      if why then
        ctx.refuse(why)
        return
      end
      at = to
      ctx.changed()
    end,
    raw = false,
  }
end

-- Whether row has a value to copy, as a button that only opens or does something has not.
function rows.copied(row)
  return row.raw ~= false and (row.set ~= nil or row.gear ~= nil)
end

-- The row of list that sets what row does in another part or profile, by id, or by label with no id.
local function matching(row, list)
  for _, other in ipairs(util.flat(list)) do
    if (other.id or other.label) == (row.id or row.label) then
      return other
    end
  end
end

-- Copies the values of from to the matching rows of another part or profile, with what is behind their gears, and with
-- shown only those the page has. to() lists the other's rows and is asked again for each, since setting one, such as
-- Display mode, changes which others there are.
function rows.copy(from, to, shown)
  for _, row in ipairs(util.flat(from)) do
    local other = rows.copied(row) and not (shown and row.idle) and matching(row, to())
    if other and (row.raw or other.raw) then
      local into = other.raw or other
      into.set((row.raw or row).get())
    elseif other then
      if row.set ~= nil then
        other.set(row.get())
      end
      if row.gear ~= nil then
        rows.copy(row.gear(), other.gear, shown)
      end
    end
  end
end

return rows

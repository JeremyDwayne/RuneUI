-- The Resource bars page: adrenaline, the stack bars, the cast bar, the global cooldown and the familiar's two bars,
-- each a src/settings/bardefs bar.
local bardefs = require("src/settings/bardefs")
local barspreview = require("src/options/barspreview")
local boxborder = require("src/elements/boxborder")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")

local barspage = {}

-- What a bar's width can come from, by its match setting. Adrenaline has no width of its own to match.
local MATCHES = {
  { id = false, label = "Off" },
  { id = true, label = "Adrenaline" },
  { id = "parent", label = "Anchor" },
}

-- style.BAR_COLOURS with the first of them, Default, called label.
local function coloursFrom(label)
  return { { id = "default", label = label }, table.unpack(style.BAR_COLOURS, 2) }
end
local FULL_COLOURS, VALUE_COLOURS = coloursFrom("Inherit (Global)"), coloursFrom("White")

-- The part for the bar called name.
local function bar(ctx, name)
  local saved, look, def = ctx.saved, ctx.look, bardefs.BY_NAME[name]
  local stacks, fill, cast = def.kind == "stacks", def.kind == "fill", def.kind == "cast"

  local function record()
    return saved.bars()[name]
  end
  local function get(field)
    return record()[field]
  end
  local set = ctx.saves("setBar", name)
  local own = rows.over(get, set)
  local marks = rows.over(function(mark)
    return saved.markers()[mark]
  end, ctx.saves("setMarker"))

  -- A colour row, whose Default draws in default, an rgb.
  local function colour(label, field, choices, default)
    return own.colour(label, field, choices, function(value)
      return style.colourRgb(value, default, style.STYLE_COLOURS[ctx.style()] or default)
    end)
  end

  -- The colour a bar takes below, or at or above, some percent or number of stacks.
  local function byValue()
    return own.pick("Colour by value", "changeWhen", bardefs.CHANGES, {
      gear = function()
        return {
          own.number("Value", "changeAt", { min = 0, max = def.max or 100 }),
          colour("Colour", "changeColour", VALUE_COLOURS, bardefs.CHANGED),
        }
      end,
    })
  end

  local function texts()
    if bardefs.LABELS[def.kind][1] == nil then
      return {}
    end
    local appearance = saved.appearance()
    local source = textrows.source(
      appearance,
      function(id)
        return record().labels[id]
      end,
      ctx.saves("setBarLabel", name),
      function(_, step)
        return style.ROLES[def.role] + step
      end
    )
    source.family = style.ownOr(record().font or "hud", appearance.font)
    local text = textrows.over(source)
    if not cast then
      return { text.tick(stacks and "Stacks text" or "Percent text", "value") }
    end
    return {
      own.pick("Font", "font", style.OWN_FONTS),
      text.tick("Name text", "name"),
      text.tick("Duration text", "time"),
    }
  end

  local function inGroup()
    return {
      kind = "tick",
      label = "Group with stack bars",
      get = function()
        return not saved.stackAlone(name)
      end,
      set = function(grouped)
        ctx.saves("setStackAlone", name)(not grouped)
      end,
    }
  end

  local function sections()
    local appearance, adrenaline = saved.appearance(), name == "resource"
    return {
      layout = {
        stacks and own.pick("Display mode", "shape", bardefs.SHAPES),
        own.pick("Match width", "match", adrenaline and { MATCHES[1], MATCHES[3] } or MATCHES),
        rows.width(bardefs.WIDTH, get, set, function()
          return ctx.widthOf(name)
        end),
        own.number("Height", "height", bardefs.HEIGHTS[def.kind]),
        stacks and inGroup(),
      },
      style = {
        colour("Fill colour", "colour", style.BAR_COLOURS, def.rgb),
        stacks and colour("Full colour", "goldColour", FULL_COLOURS, style.highlightRgb(appearance, "nextColour")),
        def.ammo and colour("Duration colour", "timerColour", style.BAR_COLOURS, bardefs.GOLD),
        def.cooldown and colour("Cooldown colour", "cooldownColour", style.BAR_COLOURS, bardefs.COOLDOWN),
        (stacks or fill) and byValue(),
        adrenaline and {
          marks.number("Threshold marker", "threshold", savedappearance.MARKER),
          marks.number("Ultimate marker", "ultimate", savedappearance.MARKER),
        },
        (fill or cast) and own.pick("Bar texture", "texture", style.OWN_TEXTURES),
        -- Every border is square round a bar too thin for a rounded one.
        rows.when(record().height >= boxborder.MIN, { own.pick("Border style", "border", style.OWN_BORDERS) }),
      },
      text = texts(),
      visibility = {
        rows.rule(function()
          return record().rule
        end, function(rule)
          set("rule", rule)
        end),
        cast and look.tick("Hide game cast bar", "hideCastBar"),
        stacks and own.tick("Hide when empty", "hideEmpty"),
        record().keep ~= nil and own.tick("Keep after weapon swap", "keep"),
      },
    }
  end

  return {
    id = name,
    label = def.label,
    heading = showrules.STYLE_LABELS[def.style],
    group = stacks and "stack bars" or name:match("^familiar") and "familiar bars",
    element = name,
    enable = own.tick("Enable bar", "on"),
    fades = true,
    waits = function(state)
      local absent = not record().keep and ctx.barAway(name) and def.absent
      return absent or showrules.reason(record().rule, state)
    end,
    preview = barspreview.create,
    sections = sections,
  }
end

-- The stack bars by combat style, but for one whose item has never been worn.
local function stackBars(ctx)
  local parts, seen = {}, ctx.saved.seenBars()
  for _, combat in ipairs(showrules.STYLES) do
    for _, def in ipairs(bardefs.BARS) do
      if def.style == combat and (not def.untilWorn or seen[def.name]) then
        parts[#parts + 1] = bar(ctx, def.name)
      end
    end
  end
  return parts
end

function barspage.create(ctx)
  local function tab(id, label, ...)
    local parts = {}
    for i, name in ipairs({ ... }) do
      parts[i] = bar(ctx, name)
    end
    return { id = id, label = label, parts = parts }
  end
  return {
    id = "bars",
    label = "Resource bars",
    switch = ctx.switch("Resource bars", "resourceBars"),
    tabs = {
      tab("resource", "Adrenaline", "resource"),
      {
        id = "stacks",
        label = "Stack bars",
        parts = function()
          return stackBars(ctx)
        end,
      },
      tab("castbar", "Cast bar", "castbar"),
      tab("globalbar", "Global cooldown", "globalbar"),
      tab("familiar", "Familiar", "familiarLife", "familiarPoints"),
    },
  }
end

return barspage

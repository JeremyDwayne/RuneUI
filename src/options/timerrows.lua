-- The options rows for what shows as a list of timer bars, as a cooldown bar and a bar of buffs or debuffs can: the
-- fields of its src/settings/timerbars record. source is { get(field), set(field, value, unsaved), kind, width }, kind
-- being "cooldown", or "aura" for buffs and debuffs, and width() how wide the bars of those draw, which can be as wide
-- as what they are anchored to.
local grows = require("src/lib/grows")
local rows = require("src/options/rows")
local timerbars = require("src/settings/timerbars")

local timerrows = {}

local MATCHES = { { id = false, label = "Off" }, { id = true, label = "Anchor" } }

-- The Display mode row, Icons or Bars.
function timerrows.mode(source)
  return rows.over(source.get, source.set).pick("Display mode", "show", timerbars.SHOWS)
end

function timerrows.layout(source)
  local timer = rows.over(source.get, source.set)
  -- The record says whether the longest is at the bottom, which is where bars that grow up start.
  local up = grows.BY_ID[source.get("grow")].y == "up"
  return {
    source.width and timer.pick("Match width", "match", MATCHES) or false,
    source.width and rows.width(timerbars.WIDTH, source.get, source.set, source.width)
      or timer.number("Width", "width", timerbars.WIDTH),
    timer.number("Height", "height", timerbars.HEIGHT),
    rows.grow({
      id = "bars ",
      noun = "Bars",
      lines = grows.LINES,
      get = function()
        return source.get("grow")
      end,
      set = function(way)
        source.set("grow", way)
      end,
      per = function()
        return timer.number(nil, "barsPer", timerbars.PER)
      end,
    }),
    timer.pick("Sort by time", "longest", {
      { id = up, label = "Longest first" },
      { id = not up, label = "Shortest first" },
    }),
  }
end

-- The Style rows but for those of the bars' icons. A bar with no colour of its own or of its combat style takes the
-- fill colour.
function timerrows.style(ctx, source)
  local timer, buffs = rows.over(source.get, source.set), source.kind == "aura"
  return {
    timer.pick("Bar style", "style", timerbars.STYLES),
    buffs and timer.pick("Colour by", "colourBy", timerbars.COLOUR_BY) or false,
    timer.colour("Fill colour", "colour", timerbars.COLOURS, function(value)
      return timerbars.rgb(value, source.kind)
    end),
    buffs and rows.when(source.get("colourBy") == "style", { rows.onGlobal(ctx, "Combat style colours") }) or false,
    timer.tick("Show icon", "icon"),
  }
end

-- What the texts of a bar may set, as src/options/textrows' makers take it, from the bar's src/settings/timerbars
-- record: that of any text, then that of its stacks. A timer bar draws each text in a fixed place, so none can be
-- moved. With no icon it draws the stacks in the line of the name, in that line's size and colour.
function timerrows.textOptions(timers)
  local asIcons = timers.show ~= "bars"
  return { placed = asIcons }, { placed = asIcons, styled = asIcons or timers.icon }
end

return timerrows

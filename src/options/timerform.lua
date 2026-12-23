-- The settings rows of a src/settings/timerbars record, which the Buffs page's Display and the Cooldown manager's
-- Look tab share: Show as, Icons or Bars, then, while it is Bars, the bar style, width, height and way to grow down
-- the left and whether each bar shows its icon and name, which end the longest sits at, the bar colour and the icons'
-- background and border down the right.
--
-- An aura row's form also sets which way its icons grow, how many go in a line, and their background and border, while
-- it is Icons, and while it is Bars whether they match the width of what the row is anchored to, where each bar's
-- colour comes from and, while that is its combat style, each style's colour.
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grows = require("src/lib/grows")
local growrows = require("src/options/growrows")
local style = require("src/settings/style")
local timerbars = require("src/settings/timerbars")

local timerform = {}

-- The rows over the style colours.
local ROWS = 8
local SKIP = { kind = "skip", count = 1 }
local MATCHES = { { id = false, label = "Own width" }, { id = true, label = "Match anchored parent" } }
local MATCH_W = 190

-- The rows on parent in two columns over box, { x, y, w, rowH }, the right column's first left to the caller. popup
-- and view are as src/ui/form takes them. deps: { get(), the record shown; set(field, value, unsaved), saving one of
-- its fields; kind, "aura" or "cooldown", for the Default bar colour; look, the src/options/tilelook rows of the icons;
-- and for an aura row width(), how wide its bars draw, and styleColour, { get(name), set(name, rgb, unsaved) }, the
-- combat styles' colours }. Returns { show(), h() }: show draws the record, and h gives the height of the rows it
-- shows.
function timerform.create(parent, box, popup, deps, view)
  local field = form.fields(function(name)
    return deps.get()[name]
  end, deps.set)

  local function layerIn(outer)
    local layer = draw.new(ui.Layer, outer)
    -- Tall enough for a dropdown's list to open below the last row.
    draw.size(layer, box.x + box.w, box.y + 11 * box.rowH)
    return layer
  end

  local showAs = form.columns(parent, box, popup, {
    field("options", "Show as", "show", { choices = timerbars.SHOWS, optionW = 90, gap = 4 }),
  }, {}, view)
  local bars = layerIn(parent)
  local icons, iconRows = nil, nil
  if deps.kind == "aura" then
    icons = layerIn(parent)
    iconRows = form.columns(icons, box, popup, {
      SKIP,
      growrows.create(field, "Icons", { name = "iconGrow", row = { choices = timerbars.ICON_GROWS } }, {
        name = "iconsPer",
        row = { limits = timerbars.PER },
      }),
      deps.look,
    }, {}, view)
  end

  local styles, styleLayer = nil, nil
  if deps.styleColour ~= nil then
    local colour = form.fields(deps.styleColour.get, function(name, value, unsaved)
      deps.styleColour.set(name, style.colourRgb(value), unsaved)
    end)
    local function styleRow(label, name)
      return colour("colour", label, name, { choices = style.COLOURS, rgbOf = style.colourRgb })
    end
    -- Before the bars' rows, so the list of Colour from opens over it.
    styleLayer = layerIn(bars)
    local under = { x = box.x, y = box.y + ROWS * box.rowH, w = box.w, rowH = box.rowH }
    styles = form.columns(styleLayer, under, popup, {
      styleRow("Magic", "magic"),
      styleRow("Ranged", "ranged"),
      styleRow("Melee", "melee"),
    }, {
      styleRow("Necromancy", "necromancy"),
      styleRow("Defensive", "defensive"),
    }, view)
  end
  local width = { limits = timerbars.WIDTH }
  if deps.width ~= nil then
    -- A matching width shows as it draws, and typing over it gives the bars their own.
    width.get = deps.width
    width.set = function(n)
      deps.set("match", false)
      deps.set("width", n)
    end
    width.faded = function()
      return deps.get().match
    end
  end
  local rows = form.columns(bars, box, popup, {
    SKIP,
    field("dropdown", "Bar style", "style", { choices = timerbars.STYLES }),
    deps.width ~= nil and field("dropdown", "Width from", "match", { choices = MATCHES, boxW = MATCH_W }),
    field("stepper", "Bar width", "width", width),
    field("stepper", "Bar height", "height", { limits = timerbars.HEIGHT }),
    growrows.create(field, "Bars", { name = "grow", row = { choices = grows.WAYS } }, {
      name = "barsPer",
      row = { limits = timerbars.PER },
    }),
    styles ~= nil and field("dropdown", "Colour from", "colourBy", { choices = timerbars.COLOUR_BY }),
  }, {
    SKIP,
    field("check", "Show icon", "icon"),
    field("check", "Show name", "name"),
    field("check", function()
      return grows.BY_ID[deps.get().grow].y and "Longest at the bottom" or "Longest at the end"
    end, "longest"),
    field("colour", "Bar colour", "colour", {
      choices = timerbars.COLOURS,
      rgbOf = function(value)
        return timerbars.rgb(value, deps.kind)
      end,
    }),
    deps.look,
  }, view)

  return {
    h = function()
      local record = deps.get()
      if record.show ~= "bars" then
        return (iconRows or showAs).left.h
      end
      return math.max(rows.left.h, rows.right.h) + (styles ~= nil and record.colourBy == "style" and styles.left.h or 0)
    end,
    show = function()
      local record = deps.get()
      showAs.show()
      if icons ~= nil then
        draw.set(icons, "hidden", record.show == "bars")
        iconRows.show()
      end
      draw.set(bars, "hidden", record.show ~= "bars")
      rows.show()
      if styles ~= nil then
        draw.set(styleLayer, "hidden", record.colourBy ~= "style")
        styles.show()
      end
    end,
  }
end

return timerform

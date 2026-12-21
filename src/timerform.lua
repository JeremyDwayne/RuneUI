-- The settings rows of a src/timerbars record, which the Buffs page's Display and the Cooldown manager's Look tab
-- share: Show as, Icons or Bars, then, while it is Bars, the bar style, width, height and grow down the left and
-- whether each bar shows its icon and name, which end the longest sits at and the bar colour down the right. An aura
-- row's form then sets where each bar's colour comes from and, while that is its combat style, each style's colour.
local controls = require("src/controls")
local draw = require("src/draw")
local ruleform = require("src/ruleform")
local style = require("src/style")
local timerbars = require("src/timerbars")

local timerform = {}

-- The combat styles whose colours By combat style uses, in the order their rows show, and their names.
local STYLE_ORDER = { "magic", "ranged", "melee", "necromancy", "defensive" }
local STYLE_NAMES =
  { magic = "Magic", ranged = "Ranged", melee = "Melee", necromancy = "Necromancy", defensive = "Defensive" }

local OPTION_W = 90
local OPTION_H = 28
local PAD = 14

-- The rows on parent, each columnW by rowH, the left column at x and the right at rightX, from y down; the right
-- column's first row is left to the caller. popup is the page's src/colourpicker. deps: { value() giving the record
-- shown, set(field, value, preview) saving one of its fields, kind, "aura" or "cooldown", for the Default bar colour,
-- recent() and addRecent(rgb) for the custom colours, styleColour { value(name), set(name, rgb, preview) } for an
-- aura row's combat style colours, and on a page that scrolls wheel(c), which scrolls it by the wheel over c, and
-- lands(y), whether a click at y on parent lands in view }. Returns { show(), rows(), bars, fields, dropdowns }:
-- show draws the record, and hides every row but Show as while it shows icons; rows gives how many rows show; bars
-- is the layer of those rows; fields lists each stepper's number field as { y, h, clip(clipped) } and dropdowns each
-- dropdown's row as { y, h, list }, with y on parent, for a page that clips them.
function timerform.create(parent, x, rightX, y, columnW, rowH, popup, deps)
  local wheel = deps.wheel or function() end
  local lands = deps.lands or function()
    return true
  end
  local function rowY(i)
    return y + (i - 1) * rowH
  end
  local function save(field)
    return function(value)
      deps.set(field, value)
    end
  end

  ruleform.row(parent, 1, x, rowY(1), columnW, rowH, "Show as")
  local group = controls.optionGroup(parent)
  local shows = {}
  local showY = rowY(1) + (rowH - OPTION_H) // 2
  for i, choice in ipairs(timerbars.SHOWS) do
    local left = x + columnW - PAD - (#timerbars.SHOWS - i + 1) * (OPTION_W + 4) + 4
    shows[i] = controls.option(parent, choice.label, left, showY, OPTION_W, OPTION_H, function(_, cy)
      if lands(showY + cy) then
        deps.set("show", choice.id)
      end
    end, group)
    shows[i].id = choice.id
    wheel(shows[i].bg)
  end

  local bars = draw.new(ui.Layer, parent)
  -- Tall enough for a dropdown's list to open below the last row.
  draw.size(bars, rightX + columnW, rowY(12))
  local left = { "Bar style", "Bar width", "Bar height", "Grow" }
  local right = { "Show icon", "Show name", "Longest at the bottom", "Bar colour" }
  for i = 1, 4 do
    ruleform.row(bars, i + 1, x, rowY(i + 1), columnW, rowH, left[i])
    ruleform.row(bars, i + 1, rightX, rowY(i + 1), columnW, rowH, right[i])
  end
  local stepperX = x + columnW - PAD - controls.STEPPER_W
  local stepperY = (rowH - OPTION_H) // 2
  local limits = { width = timerbars.WIDTH, height = timerbars.HEIGHT }
  local steppers = {}
  local fields = {}
  for i, field in ipairs({ "width", "height" }) do
    local range = limits[field]
    local s = controls.stepper(bars, stepperX, rowY(i + 2) + stepperY, range.min, range.max, 1, save(field))
    steppers[field] = s
    fields[i] = { y = s.fieldY, h = s.fieldH, clip = s.clip }
    for _, c in ipairs({ s.field, s.buttons[1], s.buttons[2] }) do
      wheel(c)
    end
  end
  local checks = {}
  for i, field in ipairs({ "icon", "name", "longest" }) do
    checks[field] = ruleform.check(bars, rightX, rowY(i + 1), columnW, rowH, function(ticked)
      deps.set(field, ticked)
    end)
    wheel(checks[field].check)
  end
  local colour = ruleform.swatch(bars, rightX, rowY(5), columnW, rowH, popup, {
    choices = timerbars.COLOURS,
    value = function()
      return deps.value().colour
    end,
    rgbOf = function(value)
      return timerbars.rgb(value, deps.kind)
    end,
    preview = function(value)
      deps.set("colour", value, true)
    end,
    commit = function(value)
      if type(value) == "number" then
        deps.addRecent(value)
      end
      deps.set("colour", value)
    end,
    recent = deps.recent,
  })
  wheel(colour.edge)
  -- Where an aura row's bar colours come from, and the style colours in three rows of two under it.
  local colourFrom, styleLayer, styleSwatches = nil, nil, {}
  if deps.styleColour ~= nil then
    ruleform.row(bars, 6, x, rowY(6), columnW, rowH, "Colour from")
    styleLayer = draw.new(ui.Layer, bars)
    draw.size(styleLayer, rightX + columnW, rowY(10))
    local function rgbOf(value)
      return type(value) == "number" and value or style.find(style.COLOURS, value).rgb
    end
    for i, name in ipairs(STYLE_ORDER) do
      local row = 7 + (i - 1) % 3
      local rowX = i <= 3 and x or rightX
      ruleform.row(styleLayer, row, rowX, rowY(row), columnW, rowH, STYLE_NAMES[name])
      local swatch = ruleform.swatch(styleLayer, rowX, rowY(row), columnW, rowH, popup, {
        choices = style.COLOURS,
        value = function()
          return deps.styleColour.value(name)
        end,
        rgbOf = rgbOf,
        preview = function(value)
          deps.styleColour.set(name, rgbOf(value), true)
        end,
        commit = function(value)
          if type(value) == "number" then
            deps.addRecent(value)
          end
          deps.styleColour.set(name, rgbOf(value))
        end,
        recent = deps.recent,
      })
      wheel(swatch.edge)
      styleSwatches[i] = swatch
    end
    colourFrom = ruleform.dropdown(bars, x, rowY(6), columnW, rowH, timerbars.COLOUR_BY, save("colourBy"))
  end
  -- Built lowest first, so each opens over the rows under it.
  local grow = ruleform.dropdown(bars, x, rowY(5), columnW, rowH, timerbars.GROWS, save("grow"))
  local barStyle = ruleform.dropdown(bars, x, rowY(2), columnW, rowH, timerbars.STYLES, save("style"))

  local dropdowns = { { y = rowY(5), h = rowH, list = grow.list }, { y = rowY(2), h = rowH, list = barStyle.list } }
  if colourFrom ~= nil then
    dropdowns[3] = { y = rowY(6), h = rowH, list = colourFrom.list }
  end

  return {
    bars = bars,
    fields = fields,
    dropdowns = dropdowns,
    rows = function()
      local t = deps.value()
      if t.show ~= "bars" then
        return 1
      end
      if colourFrom == nil then
        return 5
      end
      return t.colourBy == "style" and 9 or 6
    end,
    show = function()
      local t = deps.value()
      for _, option in ipairs(shows) do
        controls.showOption(option, option.id == t.show)
      end
      draw.set(bars, "hidden", t.show ~= "bars")
      barStyle.show(t.style)
      grow.show(t.grow)
      for field, stepper in pairs(steppers) do
        stepper.show(t[field])
      end
      for field, check in pairs(checks) do
        check.show(t[field])
      end
      colour.show()
      if colourFrom ~= nil then
        colourFrom.show(t.colourBy)
        draw.set(styleLayer, "hidden", t.colourBy ~= "style")
        for _, swatch in ipairs(styleSwatches) do
          swatch.show()
        end
      end
    end,
  }
end

return timerform

-- The options rows for how icons look: their background and border, and the border and flash that mark a buff or debuff
-- missing or running out. Those of a cooldown bar, a buff row, the ammo icon and a single icon are all made here, and
-- so are the border and the texture of every frame and bar.
local alerts = require("src/settings/alerts")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local rows = require("src/options/rows")
local style = require("src/settings/style")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local tilelook = {}

local CLEAR = colour.with(0, 0)
local NONE = { id = "none", label = "None", rgb = CLEAR }
local WHITE = { id = "white", label = "White", rgb = 0xffffff }
-- What a frame or a bar takes while it follows Global settings, and the game's own frame, saved as those ids.
local GLOBAL = { id = "hud", label = "Inherit (Global)" }
local GAME = { id = "game", label = "Game frame", rgb = style.GAME_WINDOW.frame }
local CORNERS = { { id = true, label = "Rounded" }, { id = false, label = "Square" } }

-- Makers of rows for the size, placement and corners of the src/settings/tileborder that read() gives and save(border)
-- keeps, its size up to most pixels.
local function borderRows(read, save, most)
  most = most or tileborder.WIDTH.max
  local over = rows.over(function(field)
    -- One wider than fits draws as wide as does.
    return field == "width" and math.min(read().width, most) or read()[field]
  end, function(field, value)
    local border = read()
    if field == "width" then
      save(tileborder.new(border.colour, value, border.outside, border.rounded))
    elseif field == "outside" then
      save(tileborder.new(border.colour, border.width, value, border.rounded))
    else
      save(tileborder.shaped(border, value))
    end
  end)
  local size = over.number("Border size", "width", { min = 0, max = most })
  return size, over.pick("Corners", "rounded", CORNERS), over.pick("Placement", "outside", rows.PLACEMENTS)
end

local function same(rgb)
  return rgb
end

local function borderRgb(border)
  return border.width > 0 and border.colour or CLEAR
end

-- border in rgb, in a line that shows even if it had none.
local function borderIn(rgb, border)
  return tileborder.new(rgb, math.max(1, border.width), border.outside, border.rounded)
end

local function borderOff(border)
  return tileborder.new(border.colour, 0, border.outside, border.rounded)
end

-- How the row of each field reads and changes its value: rgbOf(value) gives the value's colour, with(rgb, value) the
-- same value in another colour, off(value) one that draws nothing, and gear(read, save, source) the rows for the rest
-- of the value that read() gives and save(value) keeps.
local FIELDS = {
  background = {
    rgbOf = same,
    with = same,
    off = function()
      return CLEAR
    end,
  },
  border = {
    rgbOf = borderRgb,
    with = borderIn,
    off = borderOff,
    gear = function(read, save, source)
      local size, corners, placement = borderRows(read, save)
      return { size, rows.when(nil, not source.onBar, { placement }), corners }
    end,
  },
  alertBorder = {
    rgbOf = borderRgb,
    with = borderIn,
    off = borderOff,
    gear = function(read, save)
      return { (borderRows(read, save)) }
    end,
  },
  alertFlash = {
    rgbOf = function(value)
      return alerts.rgb("alertFlash", value)
    end,
    with = same,
    off = function()
      return alerts.OFF.alertFlash
    end,
  },
}

-- A colour row for field of source, as tilelook.rows takes it, by def, FIELDS' when nil. more is one more choice.
local function colourRow(source, label, field, def, more)
  local follow = source.follow[field]
  def = def or FIELDS[field]
  local choices = util.flat({ follow or false, def.off and NONE or false, more or false, WHITE, style.COLOURS })
  -- What the part has of its own, or nil while it follows what is above it.
  local function own()
    local value = source.get(field)
    return value ~= source.unset and value or nil
  end
  -- What it draws by, or would without the game's own frame.
  local function read()
    local value = own()
    return value ~= GAME.id and value or source.above(field)
  end
  local function save(value, unsaved)
    if value == nil then
      value = source.unset
    end
    source.set(field, value, unsaved)
  end
  local function rgbOf(value)
    if follow and value == follow.id then
      return def.rgbOf(source.above(field))
    end
    local choice = style.find(choices, value)
    return choice and choice.rgb or value
  end
  return {
    kind = "colour",
    label = label,
    choices = choices,
    rgbOf = rgbOf,
    get = function()
      if follow and own() == nil then
        return follow.id
      elseif own() == GAME.id then
        return GAME.id
      end
      local rgb = def.rgbOf(read())
      for _, choice in ipairs(choices) do
        if choice.rgb == rgb and choice ~= GAME then
          return choice.id
        end
      end
      return rgb
    end,
    set = function(value, unsaved)
      if follow and value == follow.id then
        save(nil, unsaved)
      elseif value == GAME.id then
        save(value, unsaved)
      elseif value == NONE.id then
        save(def.off(read()), unsaved)
      else
        save(def.with(rgbOf(value), read()), unsaved)
      end
    end,
    -- One that follows makes the other follow too, or draw the same with nothing to follow.
    raw = {
      get = function()
        return { follows = follow ~= nil and own() == nil, value = own() or source.above(field) }
      end,
      set = function(from)
        save(not (follow and from.follows) and from.value or nil)
      end,
    },
    gear = def.gear and function()
      return def.gear(read, save, source)
    end,
  }
end

-- The rows { background, border } for the icons source describes. A field is background, border, alertBorder or
-- alertFlash, and source is
--
-- get(field)                    the icons' own, or "default" or nil while they follow what is above them
-- above(field)                  what they follow, left out with nothing to follow
-- set(field, value, unsaved)    saves their own
-- unset                         what is saved for them to follow again, "default" for a bar and nil for an icon
-- follow                        by field, the choice that has them follow, { id, label }, nil with nothing to follow
-- onBar                         true for what has its border always inside, such as the icons of timer bars
-- named                         true to say in each label that it is the icons', in a part with a border of its own
function tilelook.rows(source)
  return {
    colourRow(source, source.named and "Icon background" or "Background", "background"),
    colourRow(source, source.named and "Icon border" or "Border", "border"),
  }
end

-- The rows { border, flash } for what marks source's icons missing or running out.
function tilelook.alerts(source)
  return {
    colourRow(source, source.named and "Icon expiring border" or "Expiring border", "alertBorder"),
    colourRow(source, source.named and "Icon expiring flash" or "Expiring flash", "alertFlash"),
  }
end

-- The source of icons whose fields are saved under names that start with prefix, such as bossIconBorder, by over,
-- src/options/rows makers for those. more has the rest of the source.
function tilelook.prefixed(over, prefix, more)
  local source = util.copy(more)
  local function name(field)
    return prefix .. field:sub(1, 1):upper() .. field:sub(2)
  end
  function source.get(field)
    return over.get(name(field))
  end
  function source.set(field, value, unsaved)
    over.set(name(field), value, unsaved)
  end
  return source
end

-- The rows for the texture over a bar and, once it has one of its own, how strongly that shows. over is
-- src/options/rows makers, choices style.TEXTURES or OWN_TEXTURES, and prefix what the names of the fields start with,
-- nil for nothing.
function tilelook.texture(over, choices, prefix)
  local field = prefix and prefix .. "BarTexture" or "barTexture"
  return {
    over.pick("Bar texture", field, choices),
    rows.when("Bar texture", style.find(textures.LIST, over.get(field)) ~= nil, {
      over.number("Texture strength", field .. "Strength", textures.STRENGTH, { kind = "slider" }),
    }),
  }
end

-- The row for the border of a frame or a bar, which is always inside its edge, saved as field of over, src/options/rows
-- makers. It follows hudBorder, Global settings', until it has its own. more has one of the first two:
--
-- start    the border it starts with, for one that follows nothing, whose hudBorder is nil
-- side     how many pixels its shorter side is, which says how wide a border fits and whether a rounded one does
-- game     true for a unit frame, which can have the game's own frame too
function tilelook.box(over, field, hudBorder, more)
  local source = {
    follow = { [field] = hudBorder and GLOBAL },
    unset = hudBorder and GLOBAL.id,
    get = over.get,
    set = over.set,
    above = function()
      return hudBorder or more.start
    end,
  }
  local def = { rgbOf = borderRgb, with = borderIn, off = borderOff }
  function def.gear(read, save)
    local rounded, side = read().rounded, more.side
    local size, corners = borderRows(read, save, side and boxborder.widest(side, rounded))
    return rows.when("Border", over.get(field) ~= GAME.id, {
      size,
      rows.when(nil, side == nil or side >= boxborder.MIN, { corners }),
    })
  end
  if not more.start then
    return colourRow(source, "Border", field, def, more.game and GAME)
  end
  -- The colour the border starts with in the shape it has now.
  local function startRgb()
    return tileborder.shaped(more.start, over.get(field).rounded).colour
  end
  local start = { id = "default", label = "Default", rgb = startRgb() }
  function source.set(...)
    over.set(...)
    start.rgb = startRgb()
  end
  return colourRow(source, "Border", field, def, start)
end

return tilelook

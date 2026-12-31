-- The options rows for how icons look: their background and border, and the border and flash that mark a buff or debuff
-- missing or running out. Those of a cooldown bar, a buff row, the ammo icon and a single icon are all made here, and
-- so are the border and the texture of every frame and bar.
local alerts = require("src/settings/alerts")
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local outerborder = require("src/settings/outerborder")
local rows = require("src/options/rows")
local style = require("src/settings/style")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local tilelook = {}

local CLEAR = colour.with(0, 0)
local NONE = { id = "none", label = "None", rgb = CLEAR }
local WHITE = { id = "white", label = "White", rgb = 0xffffff }
-- What a frame or a bar takes while it follows Global settings, saved as that id.
local GLOBAL = { id = "hud", label = "Inherit (Global)" }
-- The border a part with nothing to follow starts with.
local DEFAULT = { id = "default", label = "Default" }
-- What the list of a part's borders has over those of src/settings/outerborder: the game's own frame, saved as that id,
-- and a plain line in each shape.
local GAME = { id = "game", label = "Game frame" }
local ROUNDED, SQUARE = { id = "rounded", label = "Rounded" }, { id = "square", label = "Square" }
-- Whether a frame has its name on a title bar.
local TITLES = { GLOBAL, { id = "on", label = "On" }, { id = "off", label = "Off" } }
-- What the colour of a border reads as while the border is not the part's own.
local INHERITED = "inherited"

local function same(rgb)
  return rgb
end

-- Makers of rows over the fields of the src/settings/tileborder that read() gives and save(border, unsaved) keeps, its
-- width no more than the most pixels that fit.
local function overBorder(read, save, most)
  return rows.over(function(field)
    local value = read()[field]
    return field == "width" and math.min(value, most) or value
  end, function(field, value, unsaved)
    -- A step at the end of the range gives the same width, which leaves a border that is inherited so.
    if field ~= "colour" and field ~= "tint" and value == read()[field] then
      return
    end
    local border = util.copy(read())
    border[field] = value
    save(tileborder.check(border), unsaved)
  end)
end

local function sizeRow(over, min, most, field)
  return over.number("Border size", field or "width", { min = min, max = most })
end

-- How the row of each field reads and changes its value: rgbOf(value) gives the value's colour, with(rgb, value) the
-- same value in another colour, off(value) one that draws nothing, and gear(read, save) the rows for the rest of the
-- value that read() gives and save(value) keeps.
local FIELDS = {
  background = {
    rgbOf = same,
    with = same,
    off = function()
      return CLEAR
    end,
  },
  alertBorder = {
    rgbOf = function(border)
      return border.width > 0 and border.colour or CLEAR
    end,
    with = function(rgb, border)
      return tileborder.new(rgb, math.max(1, border.width), border.outside, border.rounded)
    end,
    off = function(border)
      return tileborder.new(border.colour, 0, border.outside, border.rounded)
    end,
    gear = function(read, save)
      local most = tileborder.WIDTH.max
      return { sizeRow(overBorder(read, save, most), 0, most) }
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

-- How a part takes field of source, as tilelook.rows takes it. hud is Global settings' border, for a part that takes
-- one of the game's art from there while it has plain, the line it starts with, nil for the HUD's black one. Gives
--
-- own()                   what the part has itself, nil while it follows what is above it
-- above()                 that
-- now()                   the one of the two it draws
-- save(value, unsaved)    keeps one, nil to follow
-- raw                     what src/options/rows has it as
local function taken(source, field, hud, plain)
  local take = {}
  function take.own()
    local value = source.get(field)
    return value ~= source.unset and not outerborder.follows(value, hud, plain) and value or nil
  end
  function take.above()
    return outerborder.follows(nil, hud) and hud or source.above(field)
  end
  function take.now()
    return take.own() or take.above()
  end
  function take.save(value, unsaved)
    if value == nil then
      value = source.unset
    end
    source.set(field, value, unsaved)
  end
  -- One that follows makes the other follow too, or draw the same with nothing to follow.
  local follow = source.follow[field]
  take.raw = {
    get = function()
      return { follows = follow ~= nil and take.own() == nil, value = take.now() }
    end,
    set = function(from)
      take.save(not (follow and from.follows) and from.value or nil)
    end,
  }
  return take
end

-- The id of the choice in rgb, or rgb for a colour of the player's own.
local function choiceIn(choices, rgb)
  for _, choice in ipairs(choices) do
    if choice.rgb == rgb then
      return choice.id
    end
  end
  return rgb
end

-- A colour row for field of source, one of FIELDS.
local function colourRow(source, label, field)
  local follow, def, take = source.follow[field], FIELDS[field], taken(source, field)
  local choices = util.flat({ follow or false, NONE, WHITE, style.COLOURS })
  local function rgbOf(value)
    if follow and value == follow.id then
      return def.rgbOf(take.above())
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
      return follow and take.own() == nil and follow.id or choiceIn(choices, def.rgbOf(take.now()))
    end,
    set = function(value, unsaved)
      if follow and value == follow.id then
        take.save(nil, unsaved)
      elseif value == NONE.id then
        take.save(def.off(take.now()), unsaved)
      else
        take.save(def.with(rgbOf(value), take.now()), unsaved)
      end
    end,
    raw = take.raw,
    gear = def.gear and function()
      return def.gear(take.now, take.save)
    end,
  }
end

-- The row for the border that source has: a list of what it can be, with its colour and size, and the placement of a
-- plain line, behind its gear, or under it for a source that is flat. more has any of:
--
-- hud      as taken has it
-- start    the line the part starts with when that is not the HUD's black one, whose colour is then a choice
-- outers   true for a part that a border of the game's art can go round
-- game     true for one that can have the game's own frame
-- inside   true for one whose border is always inside it
-- side     how many pixels its shorter side is, which says how wide a border fits, nil for any
local function borderRow(source, field, more)
  local follow, start, side = source.follow[field], more.start, more.side
  local take = taken(source, field, more.hud, start)
  -- The line a part starts with follows a border of the game's art from Global settings, so one picked is saved a shade
  -- off it.
  local plain = start or tileborder.HUD.square
  local picked = tileborder.new(plain.colour + 1, plain.width, plain.outside, plain.rounded)
  -- What it draws as, by the id of its choice.
  local function shape()
    local border = take.now()
    if border == GAME.id then
      return GAME.id
    end
    return border.outer or border.width == 0 and NONE.id or border.rounded and ROUNDED.id or SQUARE.id
  end
  local function isLine(border)
    return border ~= nil and border ~= GAME.id and border.outer == nil
  end
  -- The plain line that is above it, and the one it has itself, or would without the game's art.
  local function lineAbove()
    local above = source.above and source.above(field)
    return isLine(above) and above or start or tileborder.HUD.rounded
  end
  local function line()
    local own = take.own()
    local border = isLine(own) and own or lineAbove()
    return border == picked and plain or border
  end
  local function save(border, unsaved)
    take.save(border == plain and outerborder.follows(nil, more.hud) and picked or border, unsaved)
  end
  local pick = {
    kind = "pick",
    label = source.named and "Icon border" or "Border",
    choices = util.flat({
      follow or false,
      NONE,
      ROUNDED,
      SQUARE,
      more.game and GAME or false,
      more.outers and outerborder.LIST or false,
    }),
    get = function()
      return follow and take.own() == nil and follow.id or shape()
    end,
    set = function(id)
      local border = line()
      if follow and id == follow.id then
        take.save(nil)
      elseif id == GAME.id then
        take.save(id)
      elseif id == NONE.id then
        save(tileborder.new(border.colour, 0, border.outside, border.rounded))
      elseif tileborder.OUTER[id] ~= nil then
        save(tileborder.OUTER[id])
      else
        local shaped = tileborder.shaped(border, id == ROUNDED.id)
        save(tileborder.new(shaped.colour, math.max(1, shaped.width), shaped.outside, shaped.rounded))
      end
    end,
    raw = take.raw,
  }
  local function behind()
    local drawn = shape()
    -- The choice of the game's art it draws, nil for a plain line, whose size has to fit inside it.
    local art = style.find(outerborder.LIST, drawn)
    local most = not art and side and boxborder.widest(side, line().rounded) or tileborder.WIDTH.max
    local over = overBorder(art and take.now or line, save, most)
    local colourIn = art and "tint" or "colour"
    local plainRgb = art and art.rgb or start and tileborder.shaped(start, line().rounded).colour
    local default = plainRgb and { id = DEFAULT.id, label = DEFAULT.label, rgb = plainRgb }
    -- The colours to pick, and those with the one it starts with. Art has that while no colour is saved, however alike.
    local picks = util.flat({ WHITE, style.COLOURS })
    local choices = util.flat({ default or false, picks })
    local function follows()
      return follow and take.own() == nil
    end
    local function rgbOf(value)
      if value == INHERITED then
        return (art and take.above() or lineAbove())[colourIn] or plainRgb
      end
      local choice = style.find(choices, value)
      return choice and choice.rgb or value
    end
    -- Art that a part cannot have itself is not its to change.
    local own = drawn ~= NONE.id and drawn ~= GAME.id and (more.outers or not art)
    return rows.when(pick.label, own, {
      over.colour("Border colour", colourIn, choices, rgbOf, {
        summary = follows() and follow.label or nil,
        get = function()
          local rgb = over.get(colourIn)
          return follows() and INHERITED or rgb == nil and DEFAULT.id or choiceIn(art and picks or choices, rgb)
        end,
        set = function(value, unsaved)
          -- What a drag that is cancelled puts back.
          if value == INHERITED then
            take.save(nil, unsaved)
          else
            over.set(colourIn, not (art and value == DEFAULT.id) and rgbOf(value) or nil, unsaved)
          end
        end,
      }),
      rows.when(nil, most > 1, { sizeRow(over, 1, most, art and "size") }),
      not (art or more.inside) and rows.when(nil, not source.onBar, {
        over.pick("Placement", "outside", rows.PLACEMENTS),
      }),
    })
  end
  if source.flat then
    return { pick, behind() }
  end
  pick.gear = behind
  return pick
end

-- The rows { background, border } for the icons source describes. A field is background, border, alertBorder or
-- alertFlash, and source is
--
-- get(field)                    the icons' own, or "default" or nil while they follow what is above them
-- above(field)                  what they follow, left out with nothing to follow
-- set(field, value, unsaved)    saves their own
-- unset                         what is saved for them to follow again
-- follow                        by field, the choice that has them follow, { id, label }, nil with nothing to follow
-- onBar                         true for what has its border always inside, such as the icons of timer bars
-- hud                           Global settings' border, for a row of icons, which game art can go round
-- named                         true for labels that name the icons
-- flat                          true for rows behind a gear themselves
function tilelook.rows(source)
  return {
    colourRow(source, source.named and "Icon background" or "Background", "background"),
    borderRow(source, "border", { hud = source.hud, outers = source.hud ~= nil }),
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

-- The row for whether the frame called name, such as "boss", has its name on a title bar, for one that can have it. The
-- rows are made by over, src/options/rows makers.
function tilelook.title(over, name, appearance)
  local waitsOn = outerborder.ofFrame(appearance, name) and "Name text" or "Border"
  return rows.when(waitsOn, outerborder.canTitle(appearance, name), {
    over.pick("Title bar", name .. "Title", TITLES),
  })
end

-- The row for the border of a frame or a bar, inside its edge or an outer one, saved as field of over, src/options/rows
-- makers. It follows hudBorder, Global settings', until it has its own. more has one of the first two:
--
-- start    the border it starts with, for one that follows nothing, whose hudBorder is nil
-- outer    Global settings', for one with a start that an outer border there goes round
-- side     how many pixels its shorter side is, for one that is not as large as what is in it
-- game     true for a unit frame, which can have the game's own frame too
function tilelook.box(over, field, hudBorder, more)
  local hud, start = hudBorder or more.outer, more.start
  local follows = outerborder.follows(nil, hud)
  local source = {
    follow = { [field] = hudBorder and GLOBAL or follows and DEFAULT or nil },
    unset = hudBorder and GLOBAL.id or follows and start or nil,
    get = over.get,
    set = over.set,
    above = function()
      return hudBorder or start
    end,
  }
  local takes = { hud = hud, start = start, outers = true, game = more.game, inside = true, side = more.side }
  return borderRow(source, field, takes)
end

return tilelook

-- Resolves the saved appearance settings into the look every HUD element draws with: font names per text role, text
-- edge and colour, unit frame colours, border and each frame's size, and each resource bar's size, colours and text.
-- Pure: fonts are client font names, which src/elements/hudparts turns into ids.
local alerts = require("src/settings/alerts")
local bardefs = require("src/settings/bardefs")
local buffrows = require("src/data/buffrows")
local colour = require("src/lib/colour")
local outerborder = require("src/settings/outerborder")
local party = require("src/track/party")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")

local style = {}

-- Each HUD text role's size in points at text step 0.
style.ROLES = { body = 13, small = 10, seconds = 17, smallSeconds = 15 }

-- Bold font names by point size.
local function sizes(pattern, list)
  local out = {}
  for _, size in ipairs(list) do
    out[size] = string.format(pattern, size)
  end
  return out
end

-- Past the HUD's own sizes, for a boss's nameplate zoomed in.
local noto = {}
for size = 10, 48 do
  noto[size] = "NOTOSANS_BOLD_" .. size
end
-- Museo Sans has no bold below 13, so its smaller text uses Noto Sans Bold.
local museo = sizes("MUSEO_SANS_%dPT_BOLD", { 13, 15, 17, 19, 21, 24, 27 })
for size = 10, 12 do
  museo[size] = noto[size]
end

-- HUD font families in menu order, with their bold fonts by size.
style.FAMILIES = {
  { id = "museo", label = "Museo Sans", sizes = museo },
  { id = "noto", label = "Noto Sans", sizes = noto },
  { id = "verdana", label = "Verdana", sizes = sizes("VERDANA_%dPT_BOLD", { 11, 13 }) },
  { id = "cinzel", label = "Cinzel", sizes = sizes("CINZEL_%dPT_BOLD", { 12, 13, 15, 18 }) },
  -- The game's own overhead text: bold in its one size, and plain below it.
  { id = "runescape", label = "RuneScape", sizes = { [11] = "P11_FULL", [12] = "B12_FULL" } },
}

-- Where to look for each font RuneUI draws with at another size, for src/ui/scaling: { size, lists }, its own size and
-- the font names by size that go with it, those first in the list before the rest. A Noto Sans font stays one, also
-- where Museo Sans borrows it.
style.SIZED = {}
local function sized(names, ...)
  for size, name in pairs(names) do
    style.SIZED[name] = { size = size, lists = { names, ... } }
  end
end
for _, family in ipairs(style.FAMILIES) do
  sized(family.sizes)
end
sized(noto)
local regular, semibold = { [9] = "NOTOSANS_9" }, {}
for size in pairs(noto) do
  regular[size], semibold[size] = "NOTOSANS_" .. size, "NOTOSANS_SEMIBOLD_" .. size
end
sized(regular)
sized(semibold, noto)

style.EDGES = {
  { id = "none", label = "None", outline = false, shadow = false },
  { id = "shadow", label = "Shadow", outline = false, shadow = true },
  { id = "outline", label = "Outline", outline = true, shadow = false },
  { id = "outlineShadow", label = "Outline, shadow", outline = true, shadow = true },
}

-- Auto draws white, and dark text over a fill colour.dark picks.
style.TEXT_COLOURS = {
  { id = "white", label = "White", rgb = 0xffffff },
  { id = "yellow", label = "Yellow", rgb = 0xffea00 },
  { id = "auto", label = "Auto", rgb = 0xffffff },
}
-- A bar's shading: one flat colour, or a gradient from top to bottom or across the bar.
style.SHADINGS = {
  { id = "flat", label = "Flat" },
  { id = "vertical", label = "Vertical" },
  { id = "horizontal", label = "Horizontal" },
}
-- The picture over a bar's colour and shading.
style.TEXTURES = { { id = "none", label = "None" }, table.unpack(textures.LIST) }
-- The fonts, edges, text colours, shading and textures of an element that can take its own or follow the HUD's.
local HUD = { id = "hud", label = "Inherit (Global)" }
style.OWN_FONTS = { HUD, table.unpack(style.FAMILIES) }
style.OWN_EDGES = { HUD, table.unpack(style.EDGES) }
style.OWN_TEXT_COLOURS = { HUD, table.unpack(style.TEXT_COLOURS) }
style.OWN_SHADINGS = { HUD, table.unpack(style.SHADINGS) }
style.OWN_TEXTURES = { HUD, table.unpack(style.TEXTURES) }

-- What an element draws with while its own setting is own and the global one is hud.
function style.ownOr(own, hud)
  return own == "hud" and hud or own
end
local ownOr = style.ownOr

style.LIGHT_EDGE = 0xffffff
style.DARK_EDGE = 0x000000

-- Fill colours by src/track/cooldowns combat style, shared by the cast bar, Combat style and buff bars coloured by
-- style, which also colour defensive buffs.
style.STYLE_COLOURS =
  { magic = 0x2a5fa8, ranged = 0x2f7a33, melee = 0x8e2a26, necromancy = 0x6b3fa0, defensive = 0xc8ccd2 }
-- Each frame's default colour: the game's red for the player's and party's lifepoints and green for the target's.
style.FRAME_COLOURS = { player = 0xb3160c, target = 0x38a02e, boss = 0x0a9900, party = 0xb3160c, prayer = 0x7b4fc0 }

-- The fixed colours every colour setting offers after Default and Combat style or Game.
style.COLOURS = {
  { id = "red", label = "Red", rgb = 0xc8281c },
  { id = "green", label = "Green", rgb = 0x2b8a1e },
  { id = "blue", label = "Blue", rgb = 0x3a8dde },
  { id = "purple", label = "Purple", rgb = 0x6b3fa0 },
  { id = "gold", label = "Gold", rgb = 0xf2c66d },
  { id = "steel", label = "Steel", rgb = 0x8a96a3 },
  { id = "charcoal", label = "Charcoal", rgb = 0x3a3a3a },
  { id = "black", label = "Black", rgb = 0x1a1a1a },
}
local DEFAULT = { id = "default", label = "Default" }
-- Combat style takes the worn style's colour on a unit frame and the target's nameplate, and each channel's style on
-- the cast bar.
style.BAR_COLOURS = { DEFAULT, { id = "style", label = "Combat style" }, table.unpack(style.COLOURS) }
-- The colours of names over heads and of the damage meter's background have no Combat style.
style.PLATE_COLOURS = { DEFAULT, table.unpack(style.COLOURS) }
-- Game leaves that part of a window as the game draws it, and Combat style takes the worn weapon's WINDOW_STYLES.
style.WINDOW_COLOURS =
  { DEFAULT, { id = "game", label = "Game" }, { id = "style", label = "Combat style" }, table.unpack(style.COLOURS) }
-- The same for one window, which can follow all of them.
style.OWN_WINDOW_COLOURS = { { id = "hud", label = "Inherit (All)" }, table.unpack(style.WINDOW_COLOURS) }
-- The colour each combat style gives a window. STYLE_COLOURS are too close to tell apart with red-green colour
-- blindness, so these differ in lightness as well as hue.
local WINDOW_STYLES = { magic = 0x4db8ff, ranged = 0x8ee65a, melee = 0xd8261f, necromancy = 0x8f3dff }
-- The line round a window at no brightness, a shade off the frame under it, and the alpha of the colour over its
-- background at full brightness, which leaves the items on it easy to read.
local WINDOW_DARK = 0x1c1814
local WINDOW_WASH = 0.5
-- About what the game draws a window in.
style.GAME_WINDOW = { frame = 0x8a7448, background = 0x1f1a12 }
-- What the game draws its ability tooltip in: the four lines of its edge, a pixel each from the outside in, then its
-- background. A window's frame has the same four.
style.GAME_TOOLTIP = { 0x2e251a, 0x665a3a, 0x59482e, 0x33281d, 0x0f0e0c }
-- The lines a window skin colours on such an edge: the pixels between each and the edge's outside, and its share of the
-- colour.
style.WINDOW_LINES = { { at = 1, share = 1 }, { at = 2, share = 0.8 } }
-- The tints that darken the game's own frame and background under what a skin draws over them.
style.WINDOW_TINTS = { frame = 0x606060, background = 0x808080 }
-- A highlight's colours, Default reading as Gold.
style.HIGHLIGHT_COLOURS = { { id = "default", label = "Gold" } }
for _, choice in ipairs(style.COLOURS) do
  if choice.id ~= "gold" then
    style.HIGHLIGHT_COLOURS[#style.HIGHLIGHT_COLOURS + 1] = choice
  end
end
-- The borders a highlight draws round an icon, each a fixed shape.
style.HIGHLIGHT_BORDERS = {
  { id = "solid", label = "Solid" },
  { id = "double", label = "Double" },
  { id = "dashed", label = "Dashed" },
  { id = "corners", label = "Corners" },
  { id = "none", label = "None" },
}
-- The running buff's borders, which can also be a thin band with a light running round it.
style.RUN_BORDERS = { { id = "light", label = "Running light" }, table.unpack(style.HIGHLIGHT_BORDERS) }
-- What every highlight's Default colour is.
style.HIGHLIGHT_GOLD = bardefs.GOLD

-- The empty part of a health bar.
style.EMPTY_HEALTH = 0x111111

-- What Default means for each colour field.
style.DEFAULT_COLOURS = {
  playerColour = style.FRAME_COLOURS.player,
  targetColour = style.FRAME_COLOURS.target,
  targetPlateColour = style.FRAME_COLOURS.target,
  prayerColour = style.FRAME_COLOURS.prayer,
  windowFrameColour = 0x3a8dde,
  windowBackgroundColour = 0x404040,
  meterBackground = 0x111417,
  -- Bosses' names in the game's overhead yellow, every other name in white.
  plateNameColour = 0xffffff,
  plateBossColour = 0xffff00,
  plateEnemyColour = 0xffffff,
  -- A party tier's own colour field, not the appearance's.
  partyColour = style.FRAME_COLOURS.party,
}

-- What the damage meter's rate counts damage over.
style.METER_RATES = {
  { id = "dps", label = "DPS" },
  { id = "dpm", label = "DPM" },
}

-- A saved colour setting as rgb: a number as is, Combat style as styleRgb at its opacity, a fixed colour's id as its
-- colour and Default or anything else as default.
function style.colourRgb(saved, default, styleRgb)
  if type(saved) == "number" then
    return saved
  end
  local id, opacity = colour.split(saved)
  if id == colour.STYLE then
    return styleRgb and colour.with(styleRgb, opacity)
  end
  local fixed = style.find(style.COLOURS, saved)
  return fixed and fixed.rgb or default
end

-- The saved value of a DEFAULT_COLOURS field as rgb, Combat style taking equippedStyle's colour.
function style.barRgb(field, saved, equippedStyle)
  local default = style.DEFAULT_COLOURS[field]
  return style.colourRgb(saved, default, style.STYLE_COLOURS[equippedStyle] or default)
end

-- The entry of list whose id is value, or nil.
function style.find(list, value)
  for _, entry in ipairs(list) do
    if entry.id == value then
      return entry
    end
  end
end

-- The font name for role in family, moved step points from the role's size and snapped to the nearest size the
-- family has, toward the step on a tie.
function style.font(family, role, step)
  local available = (style.find(style.FAMILIES, family) or style.FAMILIES[1]).sizes
  local want = style.ROLES[role] + step
  local best = nil
  local bestGap = math.huge
  for size in pairs(available) do
    local gap = math.abs(size - want)
    local better = gap < bestGap
    if gap == bestGap then
      better = (step < 0) == (size < best)
    end
    if better then
      best = size
      bestGap = gap
    end
  end
  return available[best]
end

-- family, or Noto Sans, which has every size, where the family's fonts stop short of size points.
function style.familyFor(family, size)
  for largest in pairs((style.find(style.FAMILIES, family) or style.FAMILIES[1]).sizes) do
    if largest >= size then
      return family
    end
  end
  return "noto"
end

-- The fonts of every text role in family at a text size of size points, as one string that differs where they do.
function style.fontsAt(family, size)
  local step, fonts = size - style.ROLES.body, {}
  for i, role in ipairs({ "body", "small", "seconds", "smallSeconds" }) do
    fonts[i] = style.font(family, role, step)
  end
  return table.concat(fonts, " ")
end

-- The font of a name at scale times the text size of plate, a kind of nameplate in a look's plates.
function style.plateFont(plate, scale)
  return style.font(plate.family, "body", math.floor(plate.size * scale + 0.5) - style.ROLES.body)
end

local OUTLINE_FONTS = {
  NOTOSANS_9 = "NOTO_SANS_09PT_REGULAR_OUTLINE",
  NOTOSANS_BOLD_11 = "NOTO_SANS_11PT_BOLD_OUTLINE",
  NOTOSANS_BOLD_13 = "NOTO_SANS_13PT_BOLD_OUTLINE",
  NOTOSANS_BOLD_21 = "NOTO_SANS_21PT_BOLD_OUTLINE",
}

-- A window colour field's saved value as rgb, Combat style taking equippedStyle's, or nil for Game.
function style.windowRgb(field, saved, equippedStyle)
  if saved == "game" then
    return nil
  end
  local default = style.DEFAULT_COLOURS[field]
  return style.colourRgb(saved, default, WINDOW_STYLES[equippedStyle] or default)
end

-- The rgb of one piece of a window, saved under colourField, nil for Game, and its brightness in percent. appearance
-- and own are as style.windowLook takes them.
local function windowPiece(appearance, own, equippedStyle, colourField, brightnessField)
  local from = own ~= nil and own[colourField] ~= "hud" and own or appearance
  local rgb = style.windowRgb(colourField, from[colourField], equippedStyle)
  return rgb, style.ownOr(from[brightnessField], appearance[brightnessField])
end

-- What appearance draws over the game's windows with a weapon of equippedStyle worn: the rgb of the lines round them,
-- the rgb over their background with its alpha, and how opaque that background is in percent. Each rgb is nil where the
-- game's own look stays. own, one window's src/settings/savedwindows style or nil, goes before appearance, and a colour
-- it follows takes appearance's brightness too.
function style.windowLook(appearance, equippedStyle, own)
  local line, lineBright = windowPiece(appearance, own, equippedStyle, "windowFrameColour", "windowFrameBrightness")
  local wash, washBright =
    windowPiece(appearance, own, equippedStyle, "windowBackgroundColour", "windowBackgroundBrightness")
  if line ~= nil then
    line = colour.with(colour.mix(WINDOW_DARK, line, lineBright / 100), colour.opacity(line))
  end
  local opacity = style.ownOr(own and own.windowOpacity or "hud", appearance.windowOpacity)
  return line, wash, wash and WINDOW_WASH * washBright / 100, opacity
end

-- The client's outlined copy of a font name, or nil when it has none.
function style.outlineFont(name)
  return OUTLINE_FONTS[name]
end

-- The rgb of the appearance's highlight colour field, such as "nextColour".
function style.highlightRgb(appearance, field)
  return style.colourRgb(appearance[field], style.HIGHLIGHT_GOLD, nil)
end

-- Each highlight's { rgb, border } by kind: run for a running buff, next for a buffed next hit or cast, ready for a
-- ready ability, queued for a queued ability or a pressed key, which keeps its own shapes and has no border, and
-- revolution for what marks an ability it presses, which has none either.
local function highlights(appearance)
  local out = {}
  for _, kind in ipairs({ "run", "next", "ready", "queued", "revolution" }) do
    out[kind] = { rgb = style.highlightRgb(appearance, kind .. "Colour"), border = appearance[kind .. "Border"] }
  end
  return out
end

-- The texture over a bar, a src/data/textures one or nil for none, and its strength in percent, by the barTexture
-- settings of record, whose names start with prefix when given. One that follows Global settings takes those of hud, an
-- appearance or a style.look.
function style.textureOf(record, hud, prefix)
  local field = prefix and prefix .. "BarTexture" or "barTexture"
  if record[field] == "hud" then
    record, field = hud, "barTexture"
  end
  return style.find(textures.LIST, record[field]), record[field .. "Strength"]
end

-- look with that texture and its strength.
local function textured(look, ...)
  look.texture, look.textureStrength = style.textureOf(...)
  return look
end

-- Each resource bar's look by name; see style.look. A stack bar's whole casts take the next hit highlight's colour
-- until it has its own, and the cast bar in Combat style has no rgb but the opacity of each cast's.
local function barLooks(bars, appearance, equippedStyle)
  local nextRgb = style.highlightRgb(appearance, "nextColour")
  local looks = {}
  for _, def in ipairs(bardefs.BARS) do
    local bar = bars and bars[def.name] or bardefs.defaults(def.name)
    local styleRgb = style.STYLE_COLOURS[equippedStyle] or def.rgb
    local function rgb(value, default)
      return style.colourRgb(value, default, styleRgb)
    end
    local look = {
      width = bar.width,
      height = bar.height,
      rgb = rgb(bar.colour, def.rgb),
      shading = ownOr(bar.texture, appearance.texture),
      border = ownOr(bar.border, appearance.hudBorder),
      shape = bar.shape,
      labels = bar.labels,
      family = ownOr(bar.font or "hud", appearance.font),
    }
    local id, opacity = colour.split(bar.colour)
    if def.kind == "cast" and id == colour.STYLE then
      look.rgb, look.opacity = nil, opacity
    end
    if bar.goldColour ~= nil then
      look.gold = rgb(bar.goldColour, nextRgb)
    end
    if bar.timerColour ~= nil then
      look.timer = {
        buff = rgb(bar.timerColour, bardefs.GOLD),
        cooldown = rgb(bar.cooldownColour or "default", bardefs.COOLDOWN),
      }
    end
    if bar.changeWhen ~= nil then
      look.change = { when = bar.changeWhen, at = bar.changeAt, rgb = rgb(bar.changeColour, bardefs.CHANGED) }
    end
    looks[def.name] = textured(look, bar, appearance)
  end
  return looks
end

-- What gives the missing health's colours as rgb: rgbOf, with Default the empty bar's.
function style.missingRgb(rgbOf)
  return function(value)
    return value == "default" and style.EMPTY_HEALTH or rgbOf(value)
  end
end

-- A src/lib/healthcolour value as a frame draws it, rgbOf giving each of the health left's colours as rgb: { left,
-- missing }, each part's stops, { at, rgb } from the highest percent down, or nil while it is off.
function style.healthLook(value, rgbOf)
  if not value or not value.on then
    return nil
  end
  local function stops(marks, rgb)
    local out = {}
    for i, mark in ipairs(marks) do
      out[i] = { at = mark.at, rgb = rgb(mark.colour) }
    end
    return out
  end
  return { left = stops(value.left, rgbOf), missing = stops(value.missing, style.missingRgb(rgbOf)) }
end

-- The colour of a part's stops in a healthLook at percent, blended between the two either side of it.
function style.stopRgb(stops, percent)
  for i, stop in ipairs(stops) do
    if percent >= stop.at then
      local over = stops[i - 1]
      if over == nil then
        return stop.rgb
      end
      local share = (percent - stop.at) / (over.at - stop.at)
      local opacity = lerp(colour.opacity(stop.rgb), colour.opacity(over.rgb), share)
      return colour.with(colour.mix(stop.rgb, over.rgb, share), math.floor(opacity + 0.5))
    end
  end
  return stops[#stops].rgb
end

-- The colours of the health left and the health missing in a frame of rgb filled to fill, 0 to 1, nil counting as
-- full: health's, a healthLook at the nearest whole percent, or rgb over the empty bar with none.
function style.healthRgb(rgb, health, fill)
  if health == nil then
    return rgb, style.EMPTY_HEALTH
  end
  local percent = math.floor((fill or 1) * 100 + 0.5)
  return style.stopRgb(health.left, percent), style.stopRgb(health.missing, percent)
end

-- The text role a party cell's label, "name" or "number", takes in tier id while its size follows the HUD.
function style.partyRole(id, label)
  return id == "duo" and label == "name" and "body" or "small"
end

-- The rgb of a saved text colour, a TEXT_COLOURS id or a colour, and whether it is Auto.
function style.textRgb(saved)
  local choice = style.find(style.TEXT_COLOURS, saved)
  return choice and choice.rgb or saved, saved == "auto"
end

-- Each party tier's look by id; see style.look.
local function partyLooks(tiers, appearance, equippedStyle)
  local looks = {}
  for id, tier in pairs(tiers) do
    local edge = style.find(style.EDGES, ownOr(tier.edge, appearance.edge))
    local text, auto = style.textRgb(ownOr(tier.textColour, appearance.textColour))
    looks[id] = textured({
      rgb = style.barRgb("partyColour", tier.colour, equippedStyle),
      health = style.healthLook(tier.healthColour, function(value)
        return style.barRgb("partyColour", value, equippedStyle)
      end),
      labels = tier.labels,
      family = ownOr(tier.font, appearance.font),
      tagFont = noto[tier.tagSize],
      outline = edge.outline,
      shadow = edge.shadow,
      text = text,
      auto = auto,
      border = ownOr(tier.border, appearance.hudBorder),
      outer = outerborder.of(tier.border, appearance.hudBorder),
    }, tier, appearance)
  end
  return looks
end

-- The fonts of every text role in family, step points from each role's size.
local function roleFonts(family, step)
  local fonts = {}
  for role in pairs(style.ROLES) do
    fonts[role] = style.font(family, role, step)
  end
  return fonts
end

-- How the names of a kind of nameplate, "target", "player" or "enemy", draw: { family, size, outline, shadow, rgb },
-- rgb being the colour saved as field, or nil with none.
local function plateLook(appearance, kind, field)
  local edge = style.find(style.EDGES, appearance[kind .. "PlateEdge"])
  return {
    family = appearance[kind .. "PlateFont"],
    size = appearance[kind .. "PlateTextSize"],
    outline = edge.outline,
    shadow = edge.shadow,
    rgb = field and style.barRgb(field, appearance[field]),
  }
end

-- A look's plates: how the names of the players, the enemies and the bosses among them draw, then the target's
-- nameplate.
local function plateLooks(appearance)
  local target = textured(plateLook(appearance, "target"), appearance, appearance, "targetPlate")
  target.step = target.size - style.ROLES.body
  target.fonts = roleFonts(target.family, target.step)
  -- The lifepoints text, one of frames.PLATE_LIFEPOINTS.
  target.health = appearance.targetPlateHealth
  target.border = ownOr(appearance.targetPlateBorder, appearance.hudBorder)
  -- Where the debuffs go, and in icons what a src/settings/timerbars record says of how a row's icons draw.
  target.debuffs = {
    side = appearance.targetPlateSide,
    align = appearance.targetPlateAlign,
    icons = {
      show = "icons",
      iconsPer = appearance.targetPlatePer,
      iconGap = appearance.targetPlateIconGap,
      iconBar = appearance.targetPlateIconBar,
      background = appearance.targetPlateIconBackground,
      border = appearance.targetPlateIconBorder,
      alertBorder = appearance.targetPlateIconAlertBorder,
      alertFlash = appearance.targetPlateIconAlertFlash,
    },
  }
  return {
    player = plateLook(appearance, "player", "plateNameColour"),
    enemy = plateLook(appearance, "enemy", "plateEnemyColour"),
    boss = plateLook(appearance, "enemy", "plateBossColour"),
    target = target,
    shortNames = appearance.shortBossNames,
  }
end

-- A resource bar's rgb at value, a percent or a number of stacks, from its style.look bar, whose changed colour takes
-- over below or at and above the value it names.
function style.barColourAt(look, value)
  local change = look.change
  if change.when == "below" and value < change.at or change.when == "above" and value >= change.at then
    return change.rgb
  end
  return look.rgb
end

-- background, one the game draws, under a window skin's wash at alpha, as src/game/windowskin has it: at half its
-- brightness, with the colour over it.
function style.washed(background, wash, alpha)
  return colour.mix(colour.mix(0x000000, background, 0.5), wash, alpha * colour.opacity(wash) / 100)
end

-- The most luminance a tooltip's background has, which its name is 4.5 times as light as.
local TOOLTIP_LUMINANCE = 0.085

-- A tooltip's colours, laid out as style.GAME_TOOLTIP is: the game's own, or while the player skins the game's windows,
-- the edge and the background every window has with a weapon of equippedStyle worn. So that its text stays easy to
-- read, the background is solid at any opacity, and a light one is darker than the windows'.
local function tooltipLook(appearance, equippedStyle)
  if not appearance.restyleWindows then
    return style.GAME_TOOLTIP
  end
  local line, wash, alpha = style.windowLook(appearance, equippedStyle)
  local out = { table.unpack(style.GAME_TOOLTIP) }
  if line ~= nil then
    for i = 1, #out - 1 do
      out[i] = colour.mix(0x000000, out[i], (style.WINDOW_TINTS.frame & 0xff) / 0xff)
    end
    for _, l in ipairs(style.WINDOW_LINES) do
      out[l.at + 1] = colour.mix(out[l.at + 1], colour.mix(0x000000, line, l.share), colour.opacity(line) / 100)
    end
  end
  if wash ~= nil then
    local face = style.washed(out[#out], wash, alpha)
    while colour.luminance(face) > TOOLTIP_LUMINANCE do
      face = colour.mix(face, 0x000000, 0.1)
    end
    out[#out] = face
  end
  return out
end

-- The rgb of the frame and the background of a panel that matches the game's windows, as appearance has them drawn with
-- a weapon of equippedStyle worn. The background is as see-through as theirs.
function style.windowPanel(appearance, equippedStyle)
  local frame, background = style.GAME_WINDOW.frame, style.GAME_WINDOW.background
  if not appearance.restyleWindows then
    return frame, background
  end
  local line, wash, alpha = style.windowLook(appearance, equippedStyle)
  if line ~= nil then
    frame = colour.mix(WINDOW_DARK, line, colour.opacity(line) / 100)
  end
  if wash ~= nil then
    background = style.washed(background, wash, alpha)
  end
  return frame, colour.with(background, appearance.windowOpacity)
end

-- What the damage meter's panel draws in: the rgb of its background and of the line over its abilities, and the
-- src/settings/tileborder round it. One that matches the game's windows has an edge as wide as theirs, with its corners
-- cut. In an outer border it has no other one, and that border's own background until the player picks one.
local function meterLook(appearance, equippedStyle, bordered)
  if appearance.meterMatchWindows then
    local frame, background = style.windowPanel(appearance, equippedStyle)
    return { background = background, line = frame, border = tileborder.new(frame, 2, false, true) }
  end
  local clear = bordered and appearance.meterBackground == "default"
  return {
    background = clear and colour.with(0, 0) or style.barRgb("meterBackground", appearance.meterBackground),
    line = tileborder.METER.colour,
    border = bordered and tileborder.NONE or appearance.meterBorder,
  }
end

-- The outerborder.ofFrame of each part it knows, as { outer, title } by name.
local function outerLooks(appearance)
  local out = {}
  for _, name in ipairs({ "player", "target", "boss", "meter", "targetPlate" }) do
    local outer, title = outerborder.ofFrame(appearance, name)
    out[name] = { outer = outer, title = title }
  end
  return out
end

-- The look every element's setLook takes, from src/settings/settings appearance, the worn weapon's combat style,
-- src/settings/savedresourcebars bars and src/settings/savedparty tiers, each at its defaults when nil. Build it only
-- when one of them changes, as setLook skips a look it already shows. A label with a size of its own takes its font
-- from family and step.
function style.look(appearance, equippedStyle, savedBars, savedTiers)
  local rowSizes = { targetPlate = { size = appearance.targetPlateIcon } }
  for _, row in ipairs(buffrows) do
    rowSizes[row.name] = { size = appearance[row.name .. "Icon"] }
  end
  local edge = style.find(style.EDGES, appearance.edge)
  local function healthLook(frame)
    return style.healthLook(appearance[frame .. "HealthColour"], function(value)
      return style.barRgb(frame .. "Colour", value, equippedStyle)
    end)
  end
  local text, auto = style.textRgb(appearance.textColour)
  local outers = outerLooks(appearance)
  return {
    -- By text role.
    fonts = roleFonts(appearance.font, appearance.textStep),
    -- Each src/settings/savedappearance label's setting, by id.
    labels = appearance.labels,
    family = appearance.font,
    step = appearance.textStep,
    outline = edge.outline,
    shadow = edge.shadow,
    auto = auto,
    text = text,
    player = style.barRgb("playerColour", appearance.playerColour, equippedStyle),
    target = style.barRgb("targetColour", appearance.targetColour, equippedStyle),
    targetPlate = style.barRgb("targetPlateColour", appearance.targetPlateColour, equippedStyle),
    prayer = style.barRgb("prayerColour", appearance.prayerColour, equippedStyle),
    -- The healthLook of each unit frame and of the target's nameplate.
    health = { player = healthLook("player"), target = healthLook("target"), targetPlate = healthLook("targetPlate") },
    shading = appearance.texture,
    -- What style.textureOf gives a list of timer bars that follows Global settings.
    barTexture = appearance.barTexture,
    barTextureStrength = appearance.barTextureStrength,
    -- The src/settings/tileborder that every part follows, and in frames each unit frame's, or "game" for the game's.
    hudBorder = appearance.hudBorder,
    frames = {
      player = textured({
        width = appearance.playerWidth,
        height = appearance.playerHeight,
        prayer = appearance.prayerHeight,
        border = ownOr(appearance.playerBorder, appearance.hudBorder),
        reversed = appearance.playerReversed,
      }, appearance, appearance, "player"),
      target = textured({
        width = appearance.targetWidth,
        height = appearance.targetHeight,
        border = ownOr(appearance.targetBorder, appearance.hudBorder),
        reversed = appearance.targetReversed,
      }, appearance, appearance, "target"),
      -- Its health takes the game's colours, so nothing here says those.
      boss = textured({
        width = appearance.bossWidth,
        height = appearance.bossHeight,
        icon = appearance.bossIcon,
        iconPlace = appearance.bossIconPlace,
        iconPer = appearance.bossIconPer,
        iconGap = appearance.bossIconGap,
        iconBackground = appearance.bossIconBackground,
        iconBorder = appearance.bossIconBorder,
        -- The src/elements/badge box of the number on an icon.
        order = { background = appearance.bossOrderBackground, border = appearance.bossOrderBorder, room = 1 },
        border = ownOr(appearance.bossBorder, appearance.hudBorder),
        reversed = appearance.bossReversed,
      }, appearance, appearance, "boss"),
    },
    -- The outer border and title bar of each frame, the target's nameplate and the damage meter.
    outers = outers,
    -- What src/elements/modesymbols shows: the combat mode's symbol, and auto retaliate's "always", "on" or "never".
    -- letter is the src/elements/badge box of Auto Revolution's.
    modes = {
      size = appearance.combatModeIcon,
      gap = appearance.combatModeGap,
      background = appearance.combatModeBackground,
      border = appearance.combatModeBorder,
      letter = {
        background = appearance.combatModeLetterBackground,
        border = appearance.combatModeLetterBorder,
        room = 2,
        rgb = style.highlightRgb(appearance, "revolutionColour"),
      },
      symbol = appearance.combatModeSymbol,
      retaliate = appearance.retaliateSymbol,
    },
    -- By src/settings/bardefs name, src/track/party tier id, and src/data/buffrows name or "targetPlate" for the
    -- debuffs on the target's nameplate.
    bars = barLooks(savedBars, appearance, equippedStyle),
    party = partyLooks(savedTiers or party.TIER_DEFAULTS, appearance, equippedStyle),
    buffRows = rowSizes,
    -- { rgb, border } for run, next, ready, queued and revolution.
    highlights = highlights(appearance),
    -- The src/settings/alerts border and flash of what is kept up.
    alerts = alerts.shared(appearance),
    -- By kind of nameplate, with whether a boss has its short name.
    plates = plateLooks(appearance),
    -- { background, line, border }.
    meter = meterLook(appearance, equippedStyle, outers.meter.outer ~= nil),
    tooltip = tooltipLook(appearance, equippedStyle),
  }
end

return style

-- Resolves the saved appearance settings into the look every HUD element draws with: font names per text role, text
-- edge and colour, unit frame colours, border and each frame's size, and each resource bar's size, colours and text.
-- Also parses and formats hex colours and converts them to and from hue, saturation and value for the colour picker.
-- Pure: fonts are client font names, which src/view turns into ids.
local bardefs = require("src/bardefs")
local party = require("src/party")

local style = {}

-- Each HUD text role's size in points at text step 0.
style.ROLES = { body = 13, small = 10, seconds = 17, smallSeconds = 15 }

-- Debuff icon edge colours in menu order.
style.DEBUFF_EDGES = {
  { id = "orange", label = "Orange", rgb = 0xff8a1f },
  { id = "yellow", label = "Yellow", rgb = 0xffea00 },
  { id = "white", label = "White", rgb = 0xffffff },
  { id = "blue", label = "Blue", rgb = 0x3a8dde },
}

-- Each aura row's time's text role on its timer bars. On its icons the time follows the icon's size, as
-- labels.timePoints says. Its stacks use the small role.
style.AURA_TEXT = { combatBuffs = "body", upkeepBuffs = "small", playerDebuffs = "small", targetDebuffs = "small" }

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

style.EDGES = {
  { id = "none", label = "None" },
  { id = "shadow", label = "Shadow" },
  { id = "outline", label = "Outline" },
  { id = "outlineShadow", label = "Outline + shadow" },
}

-- Auto draws white, and dark text over a fill style.dark picks.
style.TEXT_COLOURS = {
  { id = "white", label = "White", rgb = 0xffffff },
  { id = "yellow", label = "Game yellow", rgb = 0xffea00 },
  { id = "auto", label = "Auto", rgb = 0xffffff },
}
-- The fonts, edges and text colours of an element that can take its own or follow the HUD's.
local HUD = { id = "hud", label = "Match HUD" }
style.OWN_FONTS = { HUD, table.unpack(style.FAMILIES) }
style.OWN_EDGES = { HUD, table.unpack(style.EDGES) }
style.OWN_TEXT_COLOURS = { HUD, table.unpack(style.TEXT_COLOURS) }
style.DARK_TEXT = 0x111316
style.LIGHT_EDGE = 0xffffff
style.DARK_EDGE = 0x000000

-- Fill colours by src/cooldowns combat style, shared by the cast bar, Combat style and buff bars coloured by style,
-- which also colour defensive buffs.
style.STYLE_COLOURS =
  { magic = 0x2a5fa8, ranged = 0x2f7a33, melee = 0x8e2a26, necromancy = 0x6b3fa0, defensive = 0xc8ccd2 }
-- Each frame's default colour: the game's red for the player's and party's lifepoints and green for the target's.
style.FRAME_COLOURS = { player = 0xb3160c, target = 0x38a02e, party = 0xb3160c, prayer = 0x7b4fc0 }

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
-- Combat style takes the worn style's colour on a unit frame and each channel's style on the cast bar.
style.BAR_COLOURS = { DEFAULT, { id = "style", label = "Combat style" }, table.unpack(style.COLOURS) }
-- Nameplate colours have no Combat style.
style.PLATE_COLOURS = { DEFAULT, table.unpack(style.COLOURS) }
-- Game leaves a window's sprites untinted.
style.WINDOW_COLOURS = { DEFAULT, { id = "game", label = "Game" }, table.unpack(style.COLOURS) }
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

-- What Default means for each colour field of the appearance.
style.DEFAULT_COLOURS = {
  playerColour = style.FRAME_COLOURS.player,
  targetColour = style.FRAME_COLOURS.target,
  prayerColour = style.FRAME_COLOURS.prayer,
  windowFrameColour = 0x3a8dde,
  windowBackgroundColour = 0x404040,
  -- Bosses' names in the game's overhead yellow, players' and NPCs fighting the player in white and the rest grey.
  plateNameColour = 0xffffff,
  plateBossColour = 0xffff00,
  plateEnemyColour = 0xffffff,
  plateIdleColour = 0xa8a8a8,
}

-- What the damage meter's rate counts damage over.
style.METER_RATES = {
  { id = "dps", label = "DPS" },
  { id = "dpm", label = "DPM" },
}

-- The tint that leaves a game sprite as drawn.
style.NO_TINT = 0xffffff

-- A saved colour setting as rgb: a hex number as is, Combat style as styleRgb, Game as NO_TINT, a fixed colour's
-- id as its colour and Default or anything else as default.
function style.colourRgb(saved, default, styleRgb)
  if type(saved) == "number" then
    return saved
  end
  if saved == "style" then
    return styleRgb
  end
  if saved == "game" then
    return style.NO_TINT
  end
  local fixed = style.find(style.COLOURS, saved)
  return fixed and fixed.rgb or default
end

-- A unit frame colour field's saved value as rgb, Combat style taking equippedStyle's colour.
function style.barRgb(field, saved, equippedStyle)
  local default = style.DEFAULT_COLOURS[field]
  return style.colourRgb(saved, default, style.STYLE_COLOURS[equippedStyle] or default)
end

style.BORDERS = {
  { id = "runeui", label = "RuneUI" },
  { id = "game", label = "Game frame" },
  { id = "none", label = "None" },
}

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

-- The font of a name at scale times the text size of plates, a look's plates.
function style.plateFont(plates, scale)
  return style.font(plates.family, "body", math.floor(plates.size * scale + 0.5) - style.ROLES.body)
end

local OUTLINE_FONTS = {
  NOTOSANS_9 = "NOTO_SANS_09PT_REGULAR_OUTLINE",
  NOTOSANS_BOLD_11 = "NOTO_SANS_11PT_BOLD_OUTLINE",
  NOTOSANS_BOLD_13 = "NOTO_SANS_13PT_BOLD_OUTLINE",
  NOTOSANS_BOLD_21 = "NOTO_SANS_21PT_BOLD_OUTLINE",
}

-- The client's outlined copy of a font name, or nil when it has none.
function style.outlineFont(name)
  return OUTLINE_FONTS[name]
end

-- A typed "#RRGGBB" or "RRGGBB" as a number, or nil.
function style.parseHex(text)
  local digits = type(text) == "string" and text:match("^%s*#?(%x%x%x%x%x%x)%s*$")
  return digits and tonumber(digits, 16)
end

function style.formatHex(rgb)
  return string.format("#%06X", rgb)
end

local function channels(rgb)
  return (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF
end

-- Hue in degrees from 0 to 360, saturation and value from 0 to 1.
function style.hsv(rgb)
  local r, g, b = channels(rgb)
  local max = math.max(r, g, b)
  local min = math.min(r, g, b)
  local d = max - min
  local h = 0
  if d > 0 then
    if max == r then
      h = ((g - b) / d) % 6
    elseif max == g then
      h = (b - r) / d + 2
    else
      h = (r - g) / d + 4
    end
  end
  return h * 60, max > 0 and d / max or 0, max / 255
end

function style.rgb(h, s, v)
  local function channel(n)
    local k = (n + h / 60) % 6
    return math.floor((v - v * s * math.max(0, math.min(k, 4 - k, 1))) * 255 + 0.5)
  end
  return (channel(5) << 16) | (channel(3) << 8) | channel(1)
end

-- rgb with share, 0 to 1, of into mixed in.
function style.mix(rgb, into, share)
  local r, g, b = channels(rgb)
  local r2, g2, b2 = channels(into)
  local function channel(from, to)
    return math.floor(from + (to - from) * share + 0.5)
  end
  return (channel(r, r2) << 16) | (channel(g, g2) << 8) | channel(b, b2)
end

-- sRGB relative luminance above which a fill needs dark text.
local DARK_TEXT_LUMINANCE = 0.28

local function linear(c)
  c = c / 255
  return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

-- Whether Auto draws dark text over a fill of rgb.
function style.dark(rgb)
  local r, g, b = channels(rgb)
  return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > DARK_TEXT_LUMINANCE
end

-- The rgb of the appearance's highlight colour field, such as "nextColour".
function style.highlightRgb(appearance, field)
  return style.colourRgb(appearance[field], style.HIGHLIGHT_GOLD, nil)
end

-- Each highlight's { rgb, border } by kind: run for a running buff, next for a buffed next hit or cast, ready for a
-- ready ability, and queued for a queued ability or a pressed key, which keeps its own shapes and has no border.
local function highlights(appearance)
  local out = {}
  for _, kind in ipairs({ "run", "next", "ready", "queued" }) do
    out[kind] = { rgb = style.highlightRgb(appearance, kind .. "Colour"), border = appearance[kind .. "Border"] }
  end
  return out
end

-- Each resource bar's look by name; see style.look. A stack bar's whole casts take the next hit highlight's colour
-- until it has its own.
local function barLooks(bars, appearance, equippedStyle)
  local nextRgb = style.highlightRgb(appearance, "nextColour")
  local looks = {}
  for _, def in ipairs(bardefs.BARS) do
    local bar = bars and bars[def.name] or bardefs.defaults(def.name)
    local main = bars and bars.resource or bardefs.defaults("resource")
    local styleRgb = style.STYLE_COLOURS[equippedStyle] or def.rgb
    local function rgb(value, default)
      return style.colourRgb(value, default, styleRgb)
    end
    local look = {
      width = bar.match == true and main.width or bar.width,
      match = bar.match,
      height = bar.height,
      rgb = rgb(bar.colour, def.rgb),
      texture = bar.texture == "hud" and appearance.texture or bar.texture,
      shape = bar.shape,
      labels = bar.labels,
      family = (bar.font == nil or bar.font == "hud") and appearance.font or bar.font,
    }
    if def.kind == "cast" and bar.colour == "style" then
      look.rgb = nil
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
    looks[def.name] = look
  end
  return looks
end

-- A party tier's saved colour as rgb, Combat style taking equippedStyle's colour.
function style.partyRgb(saved, equippedStyle)
  local default = style.FRAME_COLOURS.party
  return style.colourRgb(saved, default, style.STYLE_COLOURS[equippedStyle] or default)
end

-- The text role a party cell's label, "name" or "number", takes in tier id while its size follows the HUD.
function style.partyRole(id, label)
  return id == "duo" and label == "name" and "body" or "small"
end

-- Each party tier's look by id; see style.look.
local function partyLooks(tiers, appearance, equippedStyle)
  local looks = {}
  for id, tier in pairs(tiers) do
    local family = tier.font == "hud" and appearance.font or tier.font
    local edge = tier.edge == "hud" and appearance.edge or tier.edge
    local textColour =
      style.find(style.TEXT_COLOURS, tier.textColour == "hud" and appearance.textColour or tier.textColour)
    local rgb = style.partyRgb(tier.colour, equippedStyle)
    looks[id] = {
      rgb = rgb,
      labels = tier.labels,
      family = family,
      tagFont = noto[tier.tagSize],
      outline = edge == "outline" or edge == "outlineShadow",
      shadow = edge == "shadow" or edge == "outlineShadow",
      text = textColour.rgb,
      bright = textColour.id == "auto" and style.dark(rgb),
    }
  end
  return looks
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

-- The look every element's setLook takes, from src/settings appearance and the worn weapon's combat style:
-- { fonts = { [role] = font name }, labels, family, step, outline, shadow, auto, text, player, target, prayer,
-- texture, border, frames, bars, party, auras, debuffEdge, highlights, upkeepBorder, endFlash, globalSwipe }.
-- labels holds the src/savedappearance labels' settings by id. family and step are the HUD's font family and text step,
-- which a label with a size of its own takes its font from.
-- frames holds the player and target frames' { width, height } by kind, the player's with its prayer bar's height.
-- bars holds each src/bardefs bar's look by name, from savedBars, src/savedbars bars, or the bars' defaults when nil:
-- { width, height, rgb, texture, labels, family, shape, gold, timer = { buff, cooldown }, change = { when, at,
-- rgb } }, labels its labels' settings by id and family the font family they take. The cast bar's rgb is nil for Combat
-- style, where it takes each channel's style colour. auras holds each aura row's { size }, its icon size. debuffEdge is
-- the rgb of debuff icons' edge. plates is the nameplates' { family, size, name, boss, enemy, idle, outline, shadow,
-- shortNames }: their font family and text size before scaling, the rgb of players', bosses', fighting and other NPCs'
-- names, their text edge, and whether a boss shows its short name.
-- party holds each src/party tier's look by id, from savedTiers, src/savedparty tiers, or their defaults when nil: {
-- rgb, labels, family, outline, shadow, text, bright }: labels holds its cells' label settings by id, family the font
-- family they take, and bright says whether Auto draws dark text over rgb.
-- highlights holds each highlight's { rgb, border } by kind: run, next, ready and queued. upkeepBorder says whether
-- a border marks what is missing or near its end, and endFlash whether what is kept up flashes then. globalSwipe is the
-- opacity of the global cooldown's wipe over the cooldown bars' icons, or false with none.
-- Build it only when one of them changes, as setLook skips a look it already shows.
function style.look(appearance, equippedStyle, savedBars, savedTiers)
  local fonts = {}
  for role in pairs(style.ROLES) do
    fonts[role] = style.font(appearance.font, role, appearance.textStep)
  end
  local auras = {}
  for row in pairs(style.AURA_TEXT) do
    auras[row] = { size = appearance[row .. "Icon"] }
  end
  local edge = appearance.edge
  local plateEdge = appearance.plateEdge
  local function plateRgb(field)
    return style.colourRgb(appearance[field], style.DEFAULT_COLOURS[field], nil)
  end
  local textColour = style.find(style.TEXT_COLOURS, appearance.textColour)
  return {
    fonts = fonts,
    labels = appearance.labels,
    family = appearance.font,
    step = appearance.textStep,
    outline = edge == "outline" or edge == "outlineShadow",
    shadow = edge == "shadow" or edge == "outlineShadow",
    auto = textColour.id == "auto",
    text = textColour.rgb,
    player = style.barRgb("playerColour", appearance.playerColour, equippedStyle),
    target = style.barRgb("targetColour", appearance.targetColour, equippedStyle),
    prayer = style.barRgb("prayerColour", appearance.prayerColour, equippedStyle),
    texture = appearance.texture,
    border = appearance.border,
    frames = {
      player = { width = appearance.playerWidth, height = appearance.playerHeight, prayer = appearance.prayerHeight },
      target = { width = appearance.targetWidth, height = appearance.targetHeight },
    },
    bars = barLooks(savedBars, appearance, equippedStyle),
    party = partyLooks(savedTiers or party.TIER_DEFAULTS, appearance, equippedStyle),
    auras = auras,
    debuffEdge = style.find(style.DEBUFF_EDGES, appearance.debuffEdge).rgb,
    highlights = highlights(appearance),
    upkeepBorder = appearance.upkeepBorder,
    endFlash = appearance.endFlash,
    globalSwipe = appearance.globalSwipe and appearance.swipeOpacity / 100,
    plates = {
      family = appearance.plateFont,
      size = appearance.plateTextSize,
      name = plateRgb("plateNameColour"),
      boss = plateRgb("plateBossColour"),
      enemy = plateRgb("plateEnemyColour"),
      idle = plateRgb("plateIdleColour"),
      outline = plateEdge == "outline" or plateEdge == "outlineShadow",
      shadow = plateEdge == "shadow" or plateEdge == "outlineShadow",
      shortNames = appearance.shortBossNames,
    },
  }
end

return style

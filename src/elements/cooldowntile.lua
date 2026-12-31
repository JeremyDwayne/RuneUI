-- One ability's tile on a cooldown bar: its icon or initials, dim while it cools, with labels for its keybind,
-- seconds left, count and name. Bars along one edge show its charges or stacks. A border marks it queued, its effect
-- running, whose time then shows large in the icon, or it ready, a ring a prayer that is on, a loop in a corner that
-- revolution presses it, and the global cooldown runs over it as a clock wipe.
-- Each label stays where its setting puts it, whatever else shows there.
local cooldowntile = {}

local alerts = require("src/settings/alerts")
local buffmatch = require("src/track/buffmatch")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local gameids = require("src/data/gameids")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local ids = require("src/data/ids")
local labels = require("src/settings/labels")
local paint = require("src/ui/paint")
local style = require("src/settings/style")
local swipe = require("src/elements/swipe")
local textfit = require("src/lib/textfit")
local tilebars = require("src/elements/tilebars")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")
local zoomicon = require("src/elements/zoomicon")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local addPart = icontile.add
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont

local NONE = {}
-- What each kind of thing a tile draws goes on, from the lowest up: icons for the icon and its border, edges for the
-- bars along an edge, times for the seconds left or an effect's time, names for the name or initials, texts for the
-- keybind and count, and lit for a pressed key.
local LAYERS = { "icons", "edges", "times", "names", "texts", "lit" }
-- Tiles at least this big show their seconds in the larger font.
local LARGE_TILE = 40
-- A tile whose ability can't be cast takes the native action bar's look: a dark icon tint and a faded grey
-- keybind.
local UNTINTED = 0xffffff
local BLOCKED_ICON = 0x333333
local BLOCKED_TEXT = 0xa5a5a5
local BLOCKED_ALPHA = 0.6
local COUNT_HEIGHT = 14
-- A queued tile's border: a steady band, BAND pixels wide, and a light segment that runs once around it each server
-- tick.
local BAND = 2
local CHASE = 0xfff1c4
local CHASE_SHARE = 0.3
-- A tile whose key is pressed: a thin frame and a wash over its icon in the queued highlight's colour, and its
-- keybind on a box of that colour KEY_H tall, KEY_CHAR wide for each character and KEY_PAD more, in dark or light
-- text as the colour needs.
local WASH = 0.25
local KEY_H = 14
local KEY_CHAR = 7
local KEY_PAD = 5
-- The light on a running buff's border: the seconds it takes to go round, each segment's share of the way round, and
-- how much white its colour takes.
cooldowntile.LAP = 2.4
local LIGHT_SHARE = 0.16
local LIGHT_PALE = 0.75

-- Each label's text role while it follows Global settings' size, by src/settings/tileicon LABELS id, but a buff's
-- time, which follows the tile's. The seconds take the larger seconds role on a tile at least LARGE_TILE big.
local ROLES = { seconds = "smallSeconds", keybind = "small", count = "body", name = "small", itemName = "small" }
-- Each label's box at that size on a size pixel tile, and how far in from the tile's sides it sits; see labels.place.
-- A buff's time takes its points.
local SPOTS = {
  buff = function(size, points)
    return { w = size - 4, h = points + 3, padX = 2, padY = 2 }
  end,
  seconds = function(size)
    return { w = size - 6, h = 18, padX = 3, padY = 2 }
  end,
  keybind = function()
    return { w = 21, h = 12, padX = 3, padY = 2 }
  end,
  count = function(size)
    return { w = size - 8, h = COUNT_HEIGHT, padX = 4, padY = 3 }
  end,
  name = function(size)
    return { w = size - 4, h = 12, padX = 2, padY = 2 }
  end,
}
SPOTS.itemName = SPOTS.name
-- The corners of an icon as labels.place squares, in the order the mark of revolution tries them, and its least side.
local CORNERS = { 1, 3, 9, 7 }
local LOOP_MIN = 10
-- The loop of that mark, the game's two arrows in a circle, which leave an eighth of the sprite clear on each side,
-- and about the colour the game has them in.
local LOOP, LOOP_RGB = gameids.Sprite.RS3_ICON_LOBBY_REFRESH_1, 0xfad394
-- The gold ring the game's action bar has behind the round icon of a prayer that is on, a line at the edge of a dark
-- disc. The icon shrinks by a RING_SHARE of its tile on each side, which clears the line.
local RING, RING_SHARE = gameids.Sprite.COMBATV2_PRAYERGLOW, 12
local MATCH_HUD = { size = "hud" }
local function role(id, size)
  return id == "seconds" and size >= LARGE_TILE and "seconds" or ROLES[id]
end

-- The points label id draws at on a size pixel tile while it follows look's text size.
function cooldowntile.points(id, size, look)
  return id == "buff" and labels.timePoints(MATCH_HUD, look, size) or style.ROLES[role(id, size)] + look.step
end

-- The hudparts.resolve style of label id by setting on a size pixel tile on layer in look, with its spot and grow as
-- labels.place takes them, and whether it takes a font the client has no outlined copy of while look outlines text. A
-- buff's time always has an outline.
local function labelStyle(layer, id, setting, size, look)
  local text
  if id == "buff" then
    text = hudparts.resolveTime(setting, look, size)
    text.grow = 0
  else
    text = hudparts.resolve(setting, look, role(id, size))
    text.grow = text.points - cooldowntile.points(id, size, look)
  end
  text.spot = SPOTS[id](size, text.points)
  return text, id ~= "buff" and look.outline and draw.outlineFont(layer, text.font) == nil
end

-- The first of CORNERS that no label of styles is in, or the first of all with one in each. A name is as wide as its
-- icon, so it takes both corners of its row. An item's does not count, since revolution presses no item.
local function freeCorner(styles)
  for _, corner in ipairs(CORNERS) do
    local free = true
    for id in pairs(SPOTS) do
      local r = styles[id]
      local inRow = id == "name" and (r.place - 1) // 3 == (corner - 1) // 3
      free = free and (id == "itemName" or not r.on or r.outside or not inRow and r.place ~= corner)
    end
    if free then
      return corner
    end
  end
  return CORNERS[1]
end

-- What the tiles of a bar on layer that shows by shown, as cooldowntile.show takes it, draw by: each label's labelStyle
-- by id, their labels.reach, their background and border, and the corner that marks revolution. Also returns whether a
-- label, or the initials, needs a copy of its text on each side for its outline.
function cooldowntile.styles(layer, shown)
  local display, look = shown.display, shown.look
  local out = {
    background = tileicon.forRecord(display, "background", look.hudBorder),
    border = tileicon.forRecord(display, "border", look.hudBorder),
    reach = labels.reach(display.labels),
  }
  local edged = look.outline and draw.outlineFont(layer, look.fonts.small) == nil
  for id, setting in pairs(display.labels) do
    local copied
    out[id], copied = labelStyle(layer, id, setting, shown.size, look)
    edged = edged or copied
  end
  out.corner = freeCorner(out)
  return out, edged
end

-- styles, the cooldowntile.styles of a bar on layer that draws by shown, with the background, border and labels
-- art, a src/settings/tileicon record, has of its own, and whether one of those labels needs copies for its outline.
function cooldowntile.ownStyles(layer, styles, art, shown)
  local out, edged = util.copy(styles), false
  out.background = art.background or out.background
  out.border = art.border or out.border
  local settings = {}
  for id, setting in pairs(shown.display.labels) do
    local own, copied = tileicon.label(art, id, setting), false
    settings[id] = own
    if own ~= setting then
      out[id], copied = labelStyle(layer, id, own, shown.size, shown.look)
    end
    edged = edged or copied
  end
  out.reach = labels.reach(settings)
  out.corner = freeCorner(out)
  return out, edged
end

-- The LAYERS of a cooldown bar on layer by name, with that as bar, all to be given its size, or nil when the client
-- refuses one. What is built on one of them later still draws under those over it.
function cooldowntile.layers(layer)
  local layers = { bar = layer }
  local whole = draw.whole(function()
    for _, name in ipairs(LAYERS) do
      layers[name] = draw.new(ui.Layer, layer)
    end
  end)
  if not whole then
    for _, name in ipairs(LAYERS) do
      draw.drop(layers[name])
    end
    return nil
  end
  return layers
end

-- Builds one cooldown tile, a src/elements/icontile, on layers, the cooldowntile.layers of its bar, or returns nil when
-- the client refuses a component. What few tiles show, such as initials, a count and a bar, is built when first needed.
-- edged builds labels that can take an outline, clipped an icon that can zoom, swiped the global cooldown's wipe, and
-- ringed the ring of a prayer.
--
-- Beside its components and what icontile.place sets, a tile holds, as last shown:
--   x, y, visible            where its bar puts it, and whether it shows
--   remaining, secondsShown  its cooldown's seconds left at the server tick, nil for none, and those its label says
--   cooling                  what it shows while it cools, which its bar flashes once ready
--   barEdge, keyed           the edge its bars are along, and the style of a keybind it shows
--   queued, lightOn          whether it is marked queued, as its bar sets, and whether the light on a running buff's
--                            border shows
--   swipeStart, swipeLength  the global cooldown its wipe last ran for
--   edges, lit               the LAYERS its bars and its pressed key go on
function cooldowntile.create(layers, edged, clipped, swiped, ringed)
  local icons, times, names, texts = layers.icons, layers.times, layers.names, layers.texts
  local parts
  local whole = draw.whole(function()
    parts = icontile.create(icons, false, clipped, layers.bar, ringed)
    if parts.ring ~= nil then
      draw.icon(parts.ringEdge, RING)
      set(parts.ringEdge, "rgb", COLOURS.border)
      draw.icon(parts.ring, RING)
    end
    parts.edged, parts.edges, parts.lit = edged, layers.edges, layers.lit
    parts.labelLayers =
      { seconds = times, buffTime = times, name = names, initials = names, keybind = texts, count = texts }
    parts.dim = addPart(parts, rect(icons, COLOURS.border, 0, 0, 0, 0))
    parts.swipe = swiped and addPart(parts, swipe.create(icons)) or nil
    icontile.label(parts, "keybind", false)
    icontile.label(parts, "seconds", false)
  end)
  if not whole then
    for _, part in ipairs(parts.all) do
      draw.drop(part)
    end
    return nil
  end
  parts.over = { parts.dim, parts.swipe }
  return parts
end

-- Puts a tile's initials at its bottom left, or its top left while its keybind is at the bottom left.
local function placeInitials(parts)
  local x, y, side = icontile.labelBox(parts, false)
  pos(parts.initials, x + 4, y + (parts.keyed ~= nil and parts.keyed.place == 7 and 3 or side - 15))
  draw.size(parts.initials, side - 8, 12)
end

-- Builds count pieces of a light that runs round a tile's border.
local function buildLight(parts, count)
  local pieces = {}
  for i = 1, count do
    pieces[i] = addPart(parts, rect(parts.layer, CHASE, 0, 0, 0, 0))
  end
  return pieces
end

-- Moves and sizes what is drawn over a tile's icon, but its labels and bars, to the box inside its border.
local function placeOver(parts)
  local x, y, side = parts.left, parts.top, parts.side
  for _, over in ipairs(parts.over) do
    pos(over, x, y)
    draw.size(over, side, side)
  end
  if parts.initials ~= nil then
    placeInitials(parts)
  end
  if parts.flash ~= nil then
    pos(parts.flash, x, y)
  end
end

-- Moves piece over the pixels from a to b of side, 1 to 4 clockwise from the top, of parts' queued border band,
-- measured from the corner the side starts at.
local function placePiece(piece, parts, side, a, b)
  local x, y, pixel = parts.left, parts.top, draw.px(piece, 1)
  local band = BAND * pixel
  local far, long = parts.side - band, (b - a) * pixel + band
  a, b = a * pixel, b * pixel
  set(piece, "hidden", false)
  if side == 1 then
    pos(piece, x + a, y)
    draw.size(piece, long, band)
  elseif side == 2 then
    pos(piece, x + far, y + a)
    draw.size(piece, band, long)
  elseif side == 3 then
    pos(piece, x + far - b, y + far)
    draw.size(piece, long, band)
  else
    pos(piece, x, y + far - b)
    draw.size(piece, band, long)
  end
end

-- Moves pieces, three at most, over share of a tile's band from phase of the way round it, clockwise from the top
-- left corner, split across the sides it spans, and hides the pieces it needs none of.
local function runSegment(parts, pieces, phase, share)
  local run = draw.pixels(parts.layer, parts.side) - BAND
  local around = run * 4
  local from = math.floor(around * phase)
  local left = math.floor(around * share)
  local used = 0
  while left > 0 and used < #pieces do
    local side = from // run % 4 + 1
    local a = from % run
    local b = math.min(run, a + left)
    used = used + 1
    placePiece(pieces[used], parts, side, a, b)
    left = left - (b - a)
    from = from + (b - a)
  end
  for i = used + 1, #pieces do
    set(pieces[i], "hidden", true)
  end
end

-- Shows a queued tile's running segment where it is since seconds after the server tick, once round the band each tick,
-- or hides it for a tile not queued. Built on the tile's first queue.
local function showChase(parts, since)
  if parts.queued then
    -- Of three pieces, as the segment can span as many sides.
    parts.chase = parts.chase or buildLight(parts, 3)
    runSegment(parts, parts.chase, (since % util.TICK) / util.TICK, CHASE_SHARE)
  elseif parts.chase ~= nil then
    draw.hideAll(parts.chase, true)
  end
end

-- Moves the light on a tile's running buff border to clock seconds into its laps: two segments half way round from
-- each other.
local function placeLight(parts, clock)
  local phase = clock % cooldowntile.LAP / cooldowntile.LAP
  runSegment(parts, parts.light[1], phase, LIGHT_SHARE)
  runSegment(parts, parts.light[2], phase + 0.5, LIGHT_SHARE)
end

-- Shows the light on a tile's running buff border in rgb's light shade, clock seconds into its laps, or hides it for
-- rgb nil. Built on the tile's first.
local function showLight(parts, rgb, clock)
  parts.lightOn = rgb ~= nil
  if rgb == nil then
    for _, segment in ipairs(parts.light or NONE) do
      draw.hideAll(segment, true)
    end
    return
  end
  parts.light = parts.light or { buildLight(parts, 2), buildLight(parts, 2) }
  for _, segment in ipairs(parts.light) do
    for _, piece in ipairs(segment) do
      set(piece, "rgb", colour.mix(rgb, COLOURS.highlight, LIGHT_PALE))
    end
  end
  placeLight(parts, clock)
end

-- Whether a tile of model is greyed out, as its bar, by shown, can do in Auto Revolution to one on no action bar.
function cooldowntile.greyed(model, shown)
  return model.offBar == true and shown.display.offBar == "grey"
end

-- Runs the wipe of the global cooldown shown holds over a tile of model, once for each global cooldown, or hides it.
-- A cooling tile shows its own time instead, a passive one, such as Ammo in use, or a greyed one casts nothing, and one
-- off the global cooldown, such as a prayer's, never waits for it.
local function showSwipe(parts, model, shown)
  local global = shown.global
  if
    global == nil
    or parts.swipe == nil
    or model.ready ~= true
    or model.passive
    or model.offGlobal
    or cooldowntile.greyed(model, shown)
  then
    if parts.swipeStart ~= nil then
      parts.swipeStart = nil
      set(parts.swipe, "hidden", true)
    end
    return
  end
  set(parts.swipe, "alpha", shown.display.swipeOpacity / 100)
  if parts.swipeStart ~= global.start or parts.swipeLength ~= global.length then
    parts.swipeStart, parts.swipeLength = global.start, global.length
    swipe.run(parts.swipe, global.length - global.remaining + shown.since, global.length, global.still)
  end
end

-- Draws the padlock of an ability the player has not unlocked in the corner of a tile's icon, or takes it off.
local function showLock(parts, locked)
  if parts.lock ~= nil and not locked then
    draw.drop(parts.lock)
    parts.lock = nil
  end
  if locked then
    parts.lock = parts.lock or draw.new(ui.Canvas, parts.layer)
    if draw.stale(parts.lock, parts.side) then
      parts.lockX, parts.lockY = paint.padlock(parts.lock, parts.side)
    end
    pos(parts.lock, parts.left + parts.lockX, parts.top + parts.lockY)
  end
end

-- Marks a tile with a loop in rgb on a black square in corner, its styles', as one that revolution presses, clear of
-- the bars along its edge while barred, or takes the mark off for rgb nil.
local function showLoop(parts, rgb, corner, barred)
  local shown = rgb ~= nil and LOOP ~= nil
  if parts.loop == nil then
    if not shown then
      return
    end
    parts.loopBack = addPart(parts, rect(parts.edges, COLOURS.border, 0, 0, 0, 0))
    parts.loop = addPart(parts, draw.new(ui.Sprite, parts.edges))
    draw.icon(parts.loop, LOOP)
  end
  set(parts.loopBack, "hidden", not shown)
  set(parts.loop, "hidden", not shown)
  if not shown then
    return
  end
  set(parts.loop, "rgb", colour.tint(rgb, LOOP_RGB))
  -- The arrows come to within a unit of the square's sides.
  local size = math.max(LOOP_MIN, parts.side * 3 // 8)
  local spriteSide = (size - 2) * 4 // 3
  draw.size(parts.loopBack, size, size)
  draw.size(parts.loop, spriteSide, spriteSide)
  local far, edge = parts.side - size, barred and parts.barEdge
  local x, y = corner % 3 == 0 and far or 0, corner > 3 and far or 0
  if edge == "left" or edge == "right" then
    x = clamp(x, edge == "left" and tilebars.DEEPEST or 0, edge == "right" and far - tilebars.DEEPEST or far)
  elseif edge then
    y = clamp(y, edge == "top" and tilebars.DEEPEST or 0, edge == "bottom" and far - tilebars.DEEPEST or far)
  end
  pos(parts.loopBack, parts.left + x, parts.top + y)
  local clear = (spriteSide - size) // 2
  pos(parts.loop, parts.left + x - clear, parts.top + y - clear)
end

-- Hides a tile with all that is drawn over it, and forgets that it was cooling, so showing it again never flashes.
function cooldowntile.hide(parts)
  icontile.hide(parts)
  showLock(parts, false)
  parts.visible, parts.queued, parts.lightOn = false, false, false
  parts.remaining, parts.charging, parts.cooling, parts.swipeStart = nil, nil, nil, nil
end

-- Destroys a tile's components.
function cooldowntile.destroy(parts)
  showLock(parts, false)
  for _, part in ipairs(parts.all) do
    draw.drop(part)
  end
end

-- Lights a tile in rgb while the key its keybind names is pressed, or puts it out with keybind nil. The box over the
-- keybind is where its label is, or at the top right with no label on the icon. The canvas is built on the tile's
-- first press, and redrawn only for another size, keybind, colour or label style.
function cooldowntile.showPressed(parts, keybind, rgb)
  local canvas = parts.pressed
  if keybind == nil then
    if canvas ~= nil then
      set(canvas, "hidden", true)
    end
    return
  end
  if canvas == nil then
    canvas = addPart(parts, draw.new(ui.Canvas, parts.lit))
    parts.pressed = canvas
  end
  pos(canvas, parts.left, parts.top)
  local size, keyed = parts.side, parts.keyed
  if draw.stale(canvas, size, keybind, keyed, rgb) then
    local solid = draw.rgba(rgb)
    draw.size(canvas, size, size)
    canvas:Clear()
    paint.rect(canvas, 0, 0, size, size, draw.rgba(colour.with(rgb, math.floor(colour.opacity(rgb) * WASH))))
    paint.frame(canvas, 0, 0, size, size, 1, solid)
    local w = math.min(size, #keybind * KEY_CHAR + KEY_PAD)
    local place = keyed ~= nil and not keyed.outside and keyed.place or 3
    local x = draw.trim(canvas, (size - w) * ((place - 1) % 3) / 2)
    local y = draw.trim(canvas, (size - KEY_H) * ((place - 1) // 3) / 2)
    paint.rect(canvas, x, y, w, KEY_H, solid)
    local dark = colour.dark(rgb)
    local textRgb = dark and COLOURS.border or COLOURS.highlight
    paint.edgedText(canvas, x, y, w, KEY_H, keybind, FONTS.small, textRgb, dark and rgb or COLOURS.border)
  end
  set(canvas, "hidden", false)
end

-- Shows a cooling tile's whole seconds left, since seconds after the server tick its model was read at, rounded
-- up so it reads 1 until the tick that readies it. Returns whether the label changed.
local function showSeconds(parts, since)
  local left = util.secondsLeft(parts.remaining, since)
  if left == parts.secondsShown then
    return false
  end
  parts.secondsShown = left
  set(parts.seconds, "content", tostring(left))
  return true
end

-- Shows a tile's label key with content, built when first needed, or hides it for nil content or while it is off. r is
-- the label's resolved style, whose colour is rgb unless it has its own. A time drawn large on the icon, whose style
-- has fonts, takes the one its text fits the tile in, always outlined.
local function showLabel(parts, key, r, content, look, rgb)
  if content == nil or not r.on then
    if parts[key] ~= nil then
      set(parts[key], "hidden", true)
    end
    return
  end
  local label = icontile.placeLabel(parts, key, r)
  set(label, "hidden", false)
  set(label, "content", content)
  local font = r.fonts and r.fonts[labels.timeShare(content)] or r.font
  styleFont(label, font, look, false, r.rgb or rgb, r.fonts ~= nil)
end

-- The src/track/bufftimes upkeep state a tile of model shows, or nil: a debuff's while the bar shows debuffs on the
-- target, and the spirits' while it shows running buffs.
function cooldowntile.upkeep(model, display)
  if buffmatch.DEBUFFS[model.key] ~= nil then
    return display.targetTime and model.upkeep or nil
  end
  return display.buffStyle ~= "off" and model.upkeep or nil
end

-- Draws the one border that marks a tile of model, the first it has of these: the queued highlight, alert, which is the
-- border it has for an effect kept up, by upkeep, that effect's state or nil, the running buff highlight while running,
-- and the ready highlight.
local function showMark(parts, model, shown, running, upkeep, alert)
  local kinds = shown.look.highlights
  local rgb, edge, width = nil, "none", nil
  if parts.queued then
    rgb, edge, width = kinds.queued.rgb, "solid", BAND
  elseif upkeep ~= nil then
    rgb, edge, width = highlight.alert(upkeep, alert)
  elseif running then
    rgb, edge = kinds.run.rgb, kinds.run.border
  end
  local usable = model.ready == true and not (model.empty or model.locked or cooldowntile.greyed(model, shown))
  if edge == "none" and shown.display.readyBorder and usable then
    rgb, edge = kinds.ready.rgb, kinds.ready.border
  end
  highlight.show(parts, "mark", rgb, edge, width)
  showLight(parts, edge == "light" and rgb or nil, shown.clock)
  showChase(parts, shown.since)
end

-- Whether the icon of model can have the ring of a prayer: that of a prayer or a curse, unless art, its
-- src/settings/tileicon record or nil, swaps or moves it, as it would then cover the ring.
function cooldowntile.ringed(model, art)
  local own = art == nil or art.icon == nil and not tileicon.clips(art)
  return RING ~= nil and model.on ~= nil and not ids.isItem(model.key) and own
end

-- How far the ring's dark edge reaches past the icon of model on layer, with art as cooldowntile.ringed takes it.
function cooldowntile.ringReach(layer, model, art)
  return cooldowntile.ringed(model, art) and draw.px(layer, 1) or 0
end

-- Shrinks the icon of a tile, size square, for its ring while on.
local function makeRoom(parts, size, on)
  parts.gap = on and draw.px(parts.layer, math.ceil(draw.pixels(parts.layer, size) / RING_SHARE)) or 0
end

-- Shows sprite on a placed tile while on, by in from each side of the box inside its border.
local function placeRing(parts, sprite, by, on)
  set(sprite, "hidden", not on)
  pos(sprite, parts.left + by, parts.top + by)
  draw.size(sprite, parts.side - 2 * by, parts.side - 2 * by)
end

-- Shows the ring behind a placed tile's icon while on, in a dark edge a pixel wide, which stays inside the tile's
-- border where it has one.
local function showRing(parts, on)
  if parts.ring == nil then
    return
  end
  local pixel = draw.px(parts.layer, 1)
  local by = parts.inset + parts.out > 0 and pixel or 0
  placeRing(parts, parts.ringEdge, by - pixel, on)
  placeRing(parts, parts.ring, by, on)
end

-- Shows a tile's icon, or its initials while it has none, on its background in its border. A running buff, or nil,
-- shows its own icon, such as Balance by Force's, whole and lit in place of its ability's, but not of an item or of one
-- the player chose in art. usable is false for an ability that can't be cast. styles and art are as cooldowntile.show
-- takes them.
local function showIcon(parts, model, shown, styles, art, buff, usable)
  local chosen = art and art.icon
  local buffIcon = chosen == nil and buff and not ids.isItem(model.key) and buff.sprite or nil
  local icon = chosen or buffIcon or model.large or model.icon
  local tint, background = usable and UNTINTED or BLOCKED_ICON, styles.background
  -- An empty tile, such as Ammo in use with none, dims as a cooling one does.
  local shade = nil
  if (not model.ready or model.empty == true) and buff == nil then
    tint, background, shade = icontile.dimmed(tint, background, 1 - shown.display.cooling / 100)
  end
  icontile.place(parts, parts.x, parts.y, shown.size, background, styles.border)
  placeOver(parts)
  if icon == nil and parts.initials == nil then
    draw.align(icontile.label(parts, "initials", false), ui.AlignMode.TOPLEFT)
    placeInitials(parts)
  end
  if parts.initials ~= nil then
    set(parts.initials, "hidden", icon ~= nil)
    set(parts.initials, "content", model.initials)
  end
  set(parts.icon, "hidden", icon == nil)
  if parts.clip ~= nil then
    set(parts.clip, "hidden", icon == nil)
    zoomicon.place(parts.icon, parts.side - 2 * parts.gap, buffIcon == nil and art or nil)
  end
  if icon ~= nil then
    draw.icon(parts.icon, icon)
  end
  set(parts.icon, "rgb", tint)
  set(parts.dim, "hidden", shade == nil)
  if shade ~= nil then
    set(parts.dim, "alpha", shade)
  end
end

-- Shows a tile's name in rgb: typed, the one the player gave the icon, as far as it fits, or else its ability's or its
-- item's short one. On the icon it shortens to fit, outside it is cut short of the next icon's, and an item's on the
-- icon, a dark item sprite, gives way to a time drawn there while timed. It is worked out again only as one of them
-- changes. shown is as cooldowntile.show takes it.
local function showName(parts, model, shown, styles, typed, timed, rgb)
  local item = model.item and true or false
  local r = item and styles.itemName or styles.name
  local name = r.on and (typed or item and model.short or model.name) or nil
  if item and timed and not r.outside and styles.buff.on and not styles.buff.outside then
    name = nil
  end
  if name ~= nil then
    local _, _, side = icontile.labelBox(parts, false)
    local room = r.outside and (shown.step or 0) or side
    if draw.stale(parts, name, typed ~= nil, item, room, r, draw.scaleOf(parts.icon)) then
      -- A short item name may reach the tile's edges.
      parts.fitted = r.outside and hudparts.outsideName(parts.icon, r, name, shown.step)
        or (typed and textfit.cut or textfit.fit)(name, item and side or side - 4, r.points)
    end
    name = parts.fitted
  end
  showLabel(parts, "name", r, name, shown.look, rgb)
end

-- Shows a src/track/cooldowns tile model on a tile, at the x and y its parts hold. shown is what every tile of its bar
-- draws by: { display, size, step, look, since, global, clock }, the bar's src/settings/savedcooldownbars record, the
-- side of a tile, how far on the one beside it is or nil, a src/settings/style look, the seconds since the server tick
-- the models were read at, the global cooldown running or nil, and how far the light on running buffs' borders is.
-- styles are the tile's cooldowntile.styles or ownStyles, and art a src/settings/tileicon record of how the player
-- changed the icon, or nil.
function cooldowntile.show(parts, model, shown, styles, art)
  local display, look = shown.display, shown.look
  local buff = display.buffStyle ~= "off" and model.buff or nil
  local debuff = buff == nil and display.targetTime and model.debuff or nil
  local barred = display.buffStyle == "bar" or model.recast == true
  local on = model.on == true and display.buffStyle ~= "off"
  local ringed = on and cooldowntile.ringed(model, art)
  -- The action bar marks an ability unusable while it cools, so a tile whose buff runs is drawn usable.
  local usable = model.usable ~= false and not cooldowntile.greyed(model, shown) or buff ~= nil or on
  parts.barEdge = display.indicators
  parts.keyed = model.keybind ~= nil and styles.keybind.on and styles.keybind or nil
  makeRoom(parts, shown.size, ringed)
  showIcon(parts, model, shown, styles, art, buff, usable)
  showRing(parts, ringed)
  showSwipe(parts, model, shown)
  parts.remaining = model.remaining
  if model.remaining ~= nil then
    showSeconds(parts, shown.since)
  end
  tilebars.charges(parts, model.charges, shown.since)
  tilebars.stacks(parts, model.stacks, look)
  local labelColour = COLOURS.dimText
  if not usable then
    labelColour = BLOCKED_TEXT
  elseif model.ready then
    labelColour = look.text
  end
  local labelAlpha = usable and 1 or BLOCKED_ALPHA
  if parts.initials ~= nil then
    styleFont(parts.initials, look.fonts.small, look, false, labelColour)
    set(parts.initials, "alpha", labelAlpha)
  end
  showLabel(parts, "keybind", styles.keybind, model.keybind, look, labelColour)
  set(parts.keybind, "alpha", labelAlpha)
  -- The time of a buff, or of a debuff on the target, takes the cooldown's place.
  local timed = buff ~= nil or debuff ~= nil and debuff.text ~= nil and styles.buff.on
  local seconds = not model.ready and not timed and parts.secondsShown and tostring(parts.secondsShown) or nil
  showLabel(parts, "seconds", styles.seconds, seconds, look)
  -- The spirits' tile counts those up while one is missing.
  local count = model.count or buff ~= nil and buff.partial and buff.stacks or nil
  showLabel(parts, "count", styles.count, count, look)
  showName(parts, model, shown, styles, art and art.text, timed, labelColour)
  if parts.name ~= nil then
    set(parts.name, "alpha", labelAlpha)
  end
  local upkeep = cooldowntile.upkeep(model, display)
  local alert = alerts.of("alertBorder", true, art, display.timers, look.alerts)
  -- A buff a bar shows has no border as well, and what is on has one where it has no ring.
  showMark(parts, model, shown, buff ~= nil and not barred or on and not ringed, upkeep, alert)
  -- A running buff's time takes the highlight's colour, and one kept up its alert's near its end.
  local run, timeColour = look.highlights.run.rgb, look.text
  if upkeep == nil and buff ~= nil then
    timeColour = run
  elseif upkeep == "ending" and alert ~= nil then
    timeColour = colour.plain(alert.colour)
  end
  showLabel(parts, "buffTime", styles.buff, buff and buff.text or debuff and debuff.text, look, timeColour)
  local drain = barred and buff ~= nil and buff.fill or nil
  tilebars.drain(parts, drain, run)
  local banded = model.charges ~= nil or model.stacks ~= nil or drain ~= nil
  local pressed = shown.display.revolution and model.revolution
  showLoop(parts, pressed and look.highlights.revolution.rgb or nil, styles.corner, banded)
  showLock(parts, model.locked)
end

-- Moves a shown tile's seconds left, charge bars and queued border on to since seconds after the server tick, its
-- flash by seconds, and the light on its border to clock, or not for nil. Returns whether its seconds left changed.
function cooldowntile.step(parts, since, seconds, clock)
  if parts.charging ~= nil then
    tilebars.step(parts, since)
  end
  if parts.lightOn and clock ~= nil then
    placeLight(parts, clock)
  end
  if parts.flashLeft ~= nil then
    flash.step(parts, seconds)
  end
  if parts.queued then
    showChase(parts, since)
  end
  return parts.remaining ~= nil and showSeconds(parts, since)
end

-- Whether a tile has anything for step to move.
function cooldowntile.moves(parts)
  return parts.remaining ~= nil or parts.charging ~= nil or parts.queued or parts.lightOn or parts.flashLeft ~= nil
end

return cooldowntile

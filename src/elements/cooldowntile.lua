-- One ability's tile on a cooldown bar: its icon or initials, dim while it cools, with labels for its keybind,
-- seconds left, count and name. Bars along one edge show its charges or stacks. Borders mark it ready, queued or
-- its effect running, whose time then shows large in the icon, and the global cooldown runs over it as a clock wipe.
local cooldowntile = {}

local alerts = require("src/settings/alerts")
local buffmatch = require("src/track/buffmatch")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")
local swipe = require("src/elements/swipe")
local util = require("src/lib/util")
local zoomicon = require("src/elements/zoomicon")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont
local STACK_COLOURS = hudparts.STACK_COLOURS

local NONE = {}
-- Tiles at least this big show their seconds in the larger font.
local LARGE_TILE = 40
-- A tile whose ability can't be cast takes the native action bar's look: a dark icon tint and a faded grey
-- keybind.
local UNTINTED = 0xffffff
local BLOCKED_ICON = 0x333333
local BLOCKED_TEXT = 0xa5a5a5
local BLOCKED_ALPHA = 0.6
-- A tile bar's height, and while any of it holds a whole cast.
local TILE_BAR = 3
local LIT_TILE_BAR = 5
-- The pixels between the bars of two charges, and what shows of a bar where it is not full.
local CHARGE_GAP = 2
local CHARGE_TRACK = 0x5a5a5a
-- How far past a bar a label along its edge sits, over the label's own distance from the edge. One under a bar at the
-- top sits closer, so a small icon's count stays clear of a long keybind at the bottom.
local PAST_BAR = { top = -2, bottom = 1, left = 1, right = 1 }
local COUNT_HEIGHT = 14
-- A queued tile's border: a steady band, and a light segment that runs once around it each server tick.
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
-- The bar under a buff's time, with the fill inset 1 px.
local DRAIN_H = 5
-- The light on a running buff's border: the seconds it takes to go round, each segment's share of the way round, and
-- how much white its colour takes.
cooldowntile.LAP = 2.4
local LIGHT_SHARE = 0.16
local LIGHT_PALE = 0.75

-- Each label's text role while it follows the Style page's size, by src/settings/tileicon LABELS id, but a buff's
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
local MATCH_HUD = { size = "hud" }
local function role(id, size)
  return id == "seconds" and size >= LARGE_TILE and "seconds" or ROLES[id]
end

-- The points label id draws at on a size pixel tile while it follows look's text size.
function cooldowntile.points(id, size, look)
  return id == "buff" and labels.timePoints(MATCH_HUD, look, size) or style.ROLES[role(id, size)] + look.step
end

-- The hudparts.resolve style of label id by setting on a size pixel tile in look, with its spot and grow as
-- labels.place takes them, and whether it takes a font the client has no outlined copy of while look outlines text. A
-- buff's time always has an outline.
local function labelStyle(id, setting, size, look)
  local text
  if id == "buff" then
    text = hudparts.resolveTime(setting, look, size)
    text.grow = 0
  else
    text = hudparts.resolve(setting, look, role(id, size))
    text.grow = text.points - cooldowntile.points(id, size, look)
  end
  text.spot = SPOTS[id](size, text.points)
  return text, id ~= "buff" and look.outline and style.outlineFont(text.font) == nil
end

-- What the tiles of a group showing display, a src/settings/savedgroups record, draw by in look: each label's
-- labelStyle by id, and the background and border from display or all, those of every bar. Also
-- returns whether a label, or the initials, needs a copy of its text on each side for its outline.
function cooldowntile.styles(display, all, look)
  local out = {
    background = savedgroups.tile(display, all, "background", look.hudBorder),
    border = savedgroups.tile(display, all, "border", look.hudBorder),
  }
  local edged = look.outline and style.outlineFont(look.fonts.small) == nil
  for id, setting in pairs(display.labels) do
    local copied
    out[id], copied = labelStyle(id, setting, display.size, look)
    edged = edged or copied
  end
  return out, edged
end

-- styles, a group's cooldowntile.styles, with the background, border and labels art, a src/settings/tileicon record,
-- has of its own, and whether one of those labels needs copies for its outline, for a size pixel tile in look.
function cooldowntile.ownStyles(styles, art, size, look)
  local out, edged = {}, false
  for id, held in pairs(styles) do
    out[id] = held
  end
  out.background = art.background or out.background
  out.border = art.border or out.border
  for id, setting in pairs(art.labels or NONE) do
    local copied
    out[id], copied = labelStyle(id, setting, size, look)
    edged = edged or copied
  end
  return out, edged
end

-- Adds part, built after the tile, to the parts hidden with it.
local function addPart(parts, part)
  parts.all[#parts.all + 1] = part
  return part
end

-- Builds one cooldown tile, a src/elements/icontile, or returns nil when the client refuses a component. What few tiles
-- show, such as initials, a count and a bar, is built when first needed. edged builds labels that can take an outline,
-- clipped an icon that can zoom, and swiped the global cooldown's wipe.
function cooldowntile.create(layer, edged, clipped, swiped)
  draw.refused()
  local label = edged and draw.edgedText or draw.text
  local parts = icontile.create(layer, false, clipped)
  parts.edged = edged
  parts.dim = rect(layer, COLOURS.border, 0, 0, 0, 0)
  parts.swipe = swiped and swipe.create(layer) or nil
  parts.keybind = label(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 21, 12)
  parts.seconds = label(layer, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  for _, part in ipairs({ parts.dim, parts.keybind, parts.seconds }) do
    addPart(parts, part)
  end
  parts.all[#parts.all + 1] = parts.swipe
  if draw.refused() then
    for _, part in ipairs(parts.all) do
      draw.drop(part)
    end
    return nil
  end
  parts.over = { parts.dim, parts.swipe }
  return parts
end

-- Builds a label of the tile's on layer, as hudparts.iconLabel asks. A buff's time always takes an outline.
local function buildLabel(parts, layer, key)
  local label = (parts.edged or key == "buffTime") and draw.edgedText or draw.text
  return addPart(parts, label(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0))
end

-- Puts a tile's initials at its bottom left, or its top left while its keybind is at the bottom left.
local function placeInitials(parts)
  local x, y, side = icontile.labelBox(parts, false)
  pos(parts.initials, x + 4, y + (parts.keyed ~= nil and parts.keyed.place == 7 and 3 or side - 15))
  draw.size(parts.initials, side - 8, 12)
end

-- Builds a tile's borders, before the first of the bars along its edge, which draw over them.
local function buildBorders(parts)
  highlight.canvas(parts, "ready")
  highlight.canvas(parts, "run")
end

-- Builds the bar of each charge an ability can have, over one dark strip along a tile's edge.
local function buildCharges(parts)
  buildBorders(parts)
  local layer = parts.layer
  parts.chargeStrip = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.charges = {}
  for i = 1, 2 do
    local track = addPart(parts, rect(layer, CHARGE_TRACK, 0, 0, 0, 0))
    parts.charges[i] = { track = track, fill = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0)) }
  end
end

-- Builds the bar of a spender's stacks along a tile's edge.
local function buildBar(parts)
  buildBorders(parts)
  local layer = parts.layer
  parts.track = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.fill = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.gold = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.notchEdge = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.notch = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
  parts.bar = { parts.track, parts.fill, parts.gold, parts.notchEdge, parts.notch }
end

-- Builds a tile's queued border on its first queue, over the tile's other parts: four band sides and the three
-- pieces the running segment can span.
local function border(layer)
  local sides, chase, all = {}, {}, {}
  for i = 1, 4 do
    sides[i] = rect(layer, COLOURS.highlight, 0, 0, 0, 0)
    all[i] = sides[i]
  end
  for i = 1, 3 do
    chase[i] = rect(layer, CHASE, 0, 0, 0, 0)
    all[4 + i] = chase[i]
  end
  return { sides = sides, chase = chase, all = all }
end

-- Parts drawn over all of a tile inside its border, each built when first shown.
local OVERLAYS = { "lit", "ready", "run", "flash" }

-- Sets where cooldowntile.show draws a tile: x, y in its layer, size pixels square.
function cooldowntile.place(parts, x, y, size)
  parts.x, parts.y, parts.size = x, y, size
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
  for _, over in ipairs(OVERLAYS) do
    if parts[over] ~= nil then
      pos(parts[over], x, y)
    end
  end
  local b = parts.border
  if b ~= nil then
    local sides, far = b.sides, side - BAND
    pos(sides[1], x, y)
    draw.size(sides[1], side, BAND)
    pos(sides[2], x + far, y)
    draw.size(sides[2], BAND, side)
    pos(sides[3], x, y + far)
    draw.size(sides[3], side, BAND)
    pos(sides[4], x, y)
    draw.size(sides[4], BAND, side)
  end
end

-- Moves piece over the part from a to b of side, 1 to 4 clockwise from the top, of parts' queued border band,
-- measured from the corner the side starts at.
local function placePiece(piece, parts, side, a, b)
  local x, y = parts.left, parts.top
  local far = parts.side - BAND
  local long = b - a + BAND
  set(piece, "hidden", false)
  if side == 1 then
    pos(piece, x + a, y)
    draw.size(piece, long, BAND)
  elseif side == 2 then
    pos(piece, x + far, y + a)
    draw.size(piece, BAND, long)
  elseif side == 3 then
    pos(piece, x + far - b, y + far)
    draw.size(piece, long, BAND)
  else
    pos(piece, x, y + far - b)
    draw.size(piece, BAND, long)
  end
end

-- Moves pieces, three at most, over share of a tile's band from phase of the way round it, clockwise from the top
-- left corner, split across the sides it spans, and hides the pieces it needs none of.
local function runSegment(parts, pieces, phase, share)
  local run = parts.side - BAND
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

-- Moves a queued tile's running segment to where it is since seconds after the server tick: once around the
-- band each tick.
local function showChase(parts, since)
  runSegment(parts, parts.border.chase, (since % util.TICK) / util.TICK, CHASE_SHARE)
end

-- Shows a tile's queued border as shown says, or hides it for nil, building it on the tile's first queue.
function cooldowntile.showQueued(parts, shown)
  parts.queued = shown ~= nil
  if shown == nil then
    if parts.border ~= nil then
      draw.hideAll(parts.border.all, true)
    end
    return
  end
  if parts.border == nil then
    parts.border = border(parts.layer)
    placeOver(parts)
  end
  for _, side in ipairs(parts.border.sides) do
    set(side, "rgb", shown.look.highlights.queued.rgb)
  end
  draw.hideAll(parts.border.sides, false)
  showChase(parts, shown.since)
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
    if parts.light ~= nil then
      draw.hideAll(parts.light.all, true)
    end
    return
  end
  if parts.light == nil then
    local all = {}
    for i = 1, 4 do
      all[i] = rect(parts.layer, CHASE, 0, 0, 0, 0)
    end
    parts.light = { { all[1], all[2] }, { all[3], all[4] }, all = all }
  end
  for _, piece in ipairs(parts.light.all) do
    set(piece, "rgb", style.mix(rgb, COLOURS.highlight, LIGHT_PALE))
  end
  placeLight(parts, clock)
end

-- Runs the wipe of the global cooldown shown holds over a tile of model, once for each global cooldown, or hides it.
-- A cooling tile shows its own time instead, and a passive one, such as Ammo in use, casts nothing.
local function showSwipe(parts, model, shown)
  local global = shown.global
  if global == nil or parts.swipe == nil or model.ready ~= true or model.passive then
    if parts.swipeStart ~= nil then
      parts.swipeStart = nil
      set(parts.swipe, "hidden", true)
    end
    return
  end
  set(parts.swipe, "alpha", shown.look.globalSwipe)
  if parts.swipeStart ~= global.start or parts.swipeLength ~= global.length then
    parts.swipeStart, parts.swipeLength = global.start, global.length
    swipe.run(parts.swipe, global.length - global.remaining + shown.since, global.length, global.still)
  end
end

-- Draws the padlock of an ability the player has not unlocked in the corner of a tile's icon, or takes it off.
local function showLock(parts, locked)
  if parts.lock ~= nil and not (locked and parts.lock.side == parts.side) then
    draw.drop(parts.lock.canvas)
    parts.lock = nil
  end
  if locked then
    if parts.lock == nil then
      local canvas, x, y = draw.padlock(parts.layer, 0, 0, parts.side)
      parts.lock = { canvas = canvas, x = x, y = y, side = parts.side }
    end
    pos(parts.lock.canvas, parts.left + parts.lock.x, parts.top + parts.lock.y)
  end
end

-- Hides a tile with all that is drawn over it, and forgets that it was cooling, so showing it again never flashes.
function cooldowntile.hide(parts)
  draw.hideAll(parts.all, true)
  cooldowntile.showQueued(parts, nil)
  highlight.hide(parts, "ready")
  highlight.hide(parts, "run")
  showLight(parts, nil)
  showLock(parts, false)
  flash.stop(parts)
  parts.visible = false
  parts.remaining, parts.charging, parts.cooling, parts.swipeStart = nil, nil, nil, nil
end

-- Destroys a tile's components.
function cooldowntile.destroy(parts)
  showLock(parts, false)
  for _, built in ipairs({ parts, parts.border or NONE, parts.light or NONE }) do
    for _, part in ipairs(built.all or NONE) do
      draw.drop(part)
    end
  end
  for _, over in ipairs(OVERLAYS) do
    if parts[over] ~= nil then
      draw.drop(parts[over])
    end
  end
end

-- How far in from its edge a label along the edge of a tile's bars sits over its own distance, past one deep deep.
local function pastBar(parts, deep)
  return deep > 0 and deep + PAST_BAR[parts.barEdge] or 0
end

-- Lights a tile in rgb while the key its keybind names is pressed, or puts it out with keybind nil. The box over the
-- keybind is where its label is, or at the top right with no label on the icon. The canvas is built on the tile's
-- first press, and redrawn only for another size, keybind, colour or label style.
function cooldowntile.showPressed(parts, keybind, rgb)
  local lit = parts.lit
  if keybind == nil then
    if lit ~= nil then
      set(lit, "hidden", true)
    end
    return
  end
  if lit == nil then
    lit = draw.new(ui.Canvas, parts.layer)
    parts.lit = lit
    pos(lit, parts.left, parts.top)
  end
  local size, keyed = parts.side, parts.keyed
  local same = parts.litSize == size and parts.litKey == keybind and parts.litStyle == keyed
  if not same or parts.litRgb ~= rgb then
    parts.litSize, parts.litKey, parts.litStyle, parts.litRgb = size, keybind, keyed, rgb
    local solid = draw.rgba(rgb)
    draw.size(lit, size, size)
    lit:Clear()
    lit:AddRectangle(0, 0, size, size, draw.rgba(colour.with(rgb, math.floor(colour.opacity(rgb) * WASH))))
    highlight.frame(lit, 0, 0, size, size, 1, solid)
    local w = math.min(size, #keybind * KEY_CHAR + KEY_PAD)
    local place = keyed ~= nil and not keyed.outside and keyed.place or 3
    local dx, dy = labels.inward(place, parts.barEdge, pastBar(parts, LIT_TILE_BAR))
    local x, y = (size - w) * ((place - 1) % 3) // 2 + dx, (size - KEY_H) * ((place - 1) // 3) // 2 + dy
    lit:AddRectangle(x, y, w, KEY_H, solid)
    local dark = style.dark(rgb)
    local textRgb = dark and COLOURS.border or COLOURS.highlight
    draw.addEdgedText(lit, x, y, w, KEY_H, keybind, FONTS.small, textRgb, dark and rgb or COLOURS.border)
  end
  set(lit, "hidden", false)
end

-- Shows a cooling tile's whole seconds left, since seconds after the server tick its model was read at, rounded
-- up so it reads 1 until the tick that readies it. Returns whether the label changed.
local function showSeconds(parts, since)
  local shown = util.secondsLeft(parts.remaining, since)
  if shown == parts.shown then
    return false
  end
  parts.shown = shown
  set(parts.seconds, "content", tostring(shown))
  return true
end

-- Puts part, a piece of a bar deep pixels deep, along the edge parts' bars are on, from pixels along it and long long,
-- off pixels in from it. A bar on the left or right runs up from the bottom.
local function along(parts, part, from, long, deep, off)
  local edge, side = parts.barEdge, parts.side
  local far = (edge == "bottom" or edge == "right") and side - deep - off or off
  if edge == "top" or edge == "bottom" then
    pos(part, parts.left + from, parts.top + far)
    draw.size(part, long, deep)
  else
    pos(part, parts.left + far, parts.top + side - from - long)
    draw.size(part, deep, long)
  end
end

-- Where the bar of charge i of count starts along a tile and how long it is full, the last taking what is left over.
local function chargeSpan(parts, i, count)
  local w = parts.side
  local each = (w - CHARGE_GAP * (count - 1)) // count
  local from = (i - 1) * (each + CHARGE_GAP)
  return from, i == count and w - from or each
end

-- Fills the bar of charge i of charges, a src/track/cooldowns tile's, as far as it is since seconds after the server
-- tick they were read at.
local function fillCharge(parts, charges, i, since)
  local from, full = chargeSpan(parts, i, #charges)
  local done = 1 - (charges[i].remaining - since) / charges[i].length
  along(parts, parts.charges[i].fill, from, math.floor(full * clamp(done, 0, 1)), TILE_BAR, 0)
end

-- Draws a white bar for each charge of a tile's ability one after another along its edge, full for one ready to use
-- and filling for one on its way back, or hides them for nil. Returns their depth, 0 with none.
local function showCharges(parts, charges, since)
  parts.charging = nil
  if charges == nil and parts.charges == nil then
    return 0
  end
  if parts.charges == nil then
    buildCharges(parts)
  end
  local count = charges and #charges or 0
  set(parts.chargeStrip, "hidden", count == 0)
  for i, bar in ipairs(parts.charges) do
    set(bar.track, "hidden", i > count)
    set(bar.fill, "hidden", i > count)
  end
  if count == 0 then
    return 0
  end
  along(parts, parts.chargeStrip, 0, parts.side, TILE_BAR, 0)
  for i, charge in ipairs(charges) do
    local from, full = chargeSpan(parts, i, count)
    along(parts, parts.charges[i].track, from, full, TILE_BAR, 0)
    fillCharge(parts, charges, i, since)
    if charge.remaining > 0 then
      parts.charging = charges
    end
  end
  return TILE_BAR
end

-- Draws the bar of a spender's stacks along its tile's edge, in its row colour with whole casts in the next hit
-- highlight's colour and a notch at one cast. Returns the bar's depth, 0 with none.
local function showBar(parts, stacks, shown)
  if stacks == nil then
    if parts.bar ~= nil then
      draw.hideAll(parts.bar, true)
    end
    return 0
  end
  if parts.bar == nil then
    buildBar(parts)
  end
  local w, notch = parts.side, stacks.notch
  local h = stacks.gold > 0 and LIT_TILE_BAR or TILE_BAR
  set(parts.track, "hidden", false)
  set(parts.fill, "hidden", false)
  set(parts.gold, "hidden", stacks.gold == 0)
  set(parts.notchEdge, "hidden", notch == nil)
  set(parts.notch, "hidden", notch == nil)
  along(parts, parts.track, 0, w, h, 0)
  set(parts.fill, "rgb", STACK_COLOURS[stacks.key])
  along(parts, parts.fill, 0, w * stacks.count // stacks.max, h, 0)
  if stacks.gold > 0 then
    set(parts.gold, "rgb", shown.look.highlights.next.rgb)
    along(parts, parts.gold, 0, w * stacks.gold // stacks.max, h, 0)
  end
  if notch ~= nil then
    local at = w * notch // stacks.max - 1
    along(parts, parts.notchEdge, at - 1, 4, h, 0)
    along(parts, parts.notch, at, 2, h, 0)
  end
  return h
end

-- How far a time in the middle of a size pixel tile moves for other, a label's style, to clear it with the bars near
-- pixels deep on its edge or far pixels deep on the one across from it, and with a name in the top named pixels, nil
-- for none.
local function clearOf(parts, time, other, size, near, far, named)
  if parts.barEdge == "left" or parts.barEdge == "right" then
    near, far = 0, 0
  elseif labels.onEdge(other.place, parts.barEdge) then
    far = 0
  else
    near = 0
  end
  if named ~= nil and other.place > 6 then
    far = math.max(far, named)
  end
  return labels.clearance(time, other, size, near, far)
end

-- Shows a tile's label key with content, built when first needed, or hides it for nil content or while it is off. r is
-- the label's resolved style, whose colour is rgb unless it has its own. A time drawn large on the icon, whose style
-- has fonts, takes the one its text fits the tile in, always outlined, and moves clear of the tile's count. The
-- seconds move clear of the keybind instead, unless there is a count. A label along the edge of the tile's bars clears
-- them, by parts.lift, but the keybind as if every tile had the deepest, so it sits at one spot on all of them.
local function showLabel(parts, key, r, content, look, rgb)
  if content == nil or not r.on then
    if parts[key] ~= nil then
      set(parts[key], "hidden", true)
    end
    return
  end
  local label = hudparts.iconLabel(parts, key, r.outside, buildLabel)
  set(label, "hidden", false)
  set(label, "content", content)
  local left, top, size = icontile.labelBox(parts, r.outside)
  local font, shift = r.font, 0
  if r.fonts ~= nil then
    local counted = not r.outside and parts.counted or nil
    local share = labels.timeShare(content, counted ~= nil)
    font = r.fonts[share]
    if counted ~= nil then
      local at = { place = r.place, points = r.shares[share] }
      shift = clearOf(parts, at, counted, size, parts.lift, parts.lift)
    end
  elseif key == "seconds" and parts.keyed ~= nil and parts.counted == nil then
    -- Over the room a bar takes even with none, so the seconds of icons side by side line up.
    shift = clearOf(parts, r, parts.keyed, size, pastBar(parts, LIT_TILE_BAR), TILE_BAR + 1, parts.named)
  end
  local lift = key == "keybind" and pastBar(parts, LIT_TILE_BAR) or parts.lift
  local x, y, w, h, column = hudparts.iconBox(r, r.spot, left, top, size, lift, r.grow, parts.barEdge)
  pos(label, x, y + shift)
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  styleFont(label, font, look, false, r.rgb or rgb, r.fonts ~= nil)
end

-- The src/track/auras upkeep state a tile of model shows, or nil: a debuff's while the group shows debuffs on the
-- target, and the spirits' while it shows running buffs.
function cooldowntile.upkeep(model, display)
  if buffmatch.DEBUFFS[model.key] ~= nil then
    return display.targetTime and model.upkeep or nil
  end
  return display.buffStyle ~= "off" and model.upkeep or nil
end

-- Marks a tile whose ability's buff is running with the running buff highlight, but not when barred, as a bar shows
-- it. One whose effect is kept up has alert in its place, its bar's border, by upkeep, its state or nil.
local function showRunning(parts, shown, running, barred, upkeep, alert)
  local run = shown.look.highlights.run
  local rgb, edge, width = run.rgb, running and not barred and run.border or "none", nil
  if upkeep ~= nil then
    rgb, edge, width = highlight.alert(upkeep, alert)
  end
  highlight.show(parts, "run", rgb, edge, width)
  showLight(parts, edge == "light" and rgb or nil, shown.clock)
end

-- Shows text, what is left of the effect on a tile or nil, large in the icon in rgb, by r as showLabel takes it. The
-- bar showDrain shows is built on the tile's first, under it.
local function showTime(parts, r, text, look, rgb)
  if parts.drainFill == nil and text ~= nil then
    buildBorders(parts)
    parts.drainTrack = addPart(parts, rect(parts.layer, COLOURS.border, 0, 0, 0, 0))
    parts.drainFill = addPart(parts, rect(parts.layer, COLOURS.highlight, 0, 0, 0, 0))
  end
  showLabel(parts, "buffTime", r, text, look, rgb)
end

-- Shows the bar along a tile's edge that empties as its buff runs, share of it full in rgb, or hides it for nil.
local function showDrain(parts, share, rgb)
  if parts.drainFill == nil then
    return
  end
  set(parts.drainTrack, "hidden", share == nil)
  set(parts.drainFill, "hidden", share == nil)
  if share ~= nil then
    along(parts, parts.drainTrack, 0, parts.side, DRAIN_H, 0)
    set(parts.drainFill, "rgb", rgb)
    along(parts, parts.drainFill, 1, math.floor((parts.side - 2) * clamp(share, 0, 1)), DRAIN_H - 2, 1)
  end
end

-- Shows a tile's icon, or its initials while it has none, on its background in its border. A running buff, or nil,
-- shows its own icon, such as Balance by Force's, whole and lit in place of its ability's, but not of one the player
-- chose in art. usable is false for an ability that can't be cast. styles and art are as cooldowntile.show takes them.
local function showIcon(parts, model, shown, styles, art, buff, usable)
  local chosen = art and art.icon
  local buffIcon = chosen == nil and buff and buff.sprite or nil
  local icon = chosen or buffIcon or model.icon
  local tint, background = usable and UNTINTED or BLOCKED_ICON, styles.background
  -- An empty tile, such as Ammo in use with none, dims as a cooling one does.
  local shade = nil
  if (not model.ready or model.empty == true) and buff == nil then
    tint, background, shade = icontile.dimmed(tint, background, 1 - shown.display.cooling / 100)
  end
  icontile.place(parts, parts.x, parts.y, parts.size, background, styles.border)
  placeOver(parts)
  if icon == nil and parts.initials == nil then
    parts.initials = buildLabel(parts, parts.layer)
    draw.align(parts.initials, ui.AlignMode.TOPLEFT)
    placeInitials(parts)
  end
  if parts.initials ~= nil then
    set(parts.initials, "hidden", icon ~= nil)
    set(parts.initials, "content", model.initials)
  end
  set(parts.icon, "hidden", icon == nil)
  if parts.clip ~= nil then
    set(parts.clip, "hidden", icon == nil)
    zoomicon.place(parts.icon, parts.side, buffIcon == nil and art or nil)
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
-- item's short one. On the icon it shortens to fit, and an item's, whose icon is a dark item sprite, gives way to a
-- time drawn there while timed.
local function showName(parts, model, styles, typed, timed, look, rgb)
  local r = model.item and styles.itemName or styles.name
  local name = r.on and (typed or model.item and model.short or model.name) or nil
  if name ~= nil and not r.outside then
    if model.item and timed and styles.buff.on and not styles.buff.outside then
      name = nil
    else
      -- A short item name may reach the tile's edges.
      local shorten = typed and labels.cut or labels.fit
      local _, _, side = icontile.labelBox(parts, false)
      name = shorten(name, model.item and side or side - 4, r.points)
    end
  end
  showLabel(parts, "name", r, name, look, rgb)
end

-- Shows a src/track/cooldowns tile model on a tile's parts. shown is what every tile of its group draws by: {
-- display, look, since, global, clock }, the group's src/settings/savedgroups record, a src/settings/style look, the
-- seconds since the server tick the models were read at, the global cooldown running or nil, and how far the light on
-- running buffs' borders is. styles are the tile's cooldowntile.styles or ownStyles, and art a src/settings/tileicon
-- record of how the player changed the icon, or nil.
function cooldowntile.show(parts, model, shown, styles, art)
  local display, look = shown.display, shown.look
  local buff = display.buffStyle ~= "off" and model.buff or nil
  local debuff = buff == nil and display.targetTime and model.debuff or nil
  local barred = display.buffStyle == "bar" or model.recast == true
  -- The action bar marks an ability unusable while it cools, so a tile whose buff runs is drawn usable.
  local usable = model.usable ~= false or buff ~= nil
  parts.barEdge = display.indicators
  parts.keyed = model.keybind ~= nil and styles.keybind.on and styles.keybind or nil
  showIcon(parts, model, shown, styles, art, buff, usable)
  showSwipe(parts, model, shown)
  parts.remaining = model.remaining
  if model.remaining ~= nil then
    showSeconds(parts, shown.since)
  end
  local deep = math.max(showCharges(parts, model.charges, shown.since), showBar(parts, model.stacks, shown))
  local drain = barred and buff ~= nil and buff.fill or nil
  parts.lift = pastBar(parts, drain ~= nil and math.max(deep, DRAIN_H) or deep)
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
  -- The spirits' tile counts those up while one is missing.
  local count = model.count or buff ~= nil and buff.partial and buff.stacks or nil
  parts.counted = count ~= nil and styles.count.on and not styles.count.outside and styles.count or nil
  local name = model.item and styles.itemName or styles.name
  parts.named = name.on and not name.outside and name.place <= 3 and name.spot.padY + name.spot.h or nil
  showLabel(parts, "keybind", styles.keybind, model.keybind, look, labelColour)
  set(parts.keybind, "alpha", labelAlpha)
  -- The time of a buff, or of a debuff on the target, takes the cooldown's place.
  local timed = buff ~= nil or debuff ~= nil and debuff.text ~= nil and styles.buff.on
  local seconds = not model.ready and not timed and parts.shown and tostring(parts.shown) or nil
  showLabel(parts, "seconds", styles.seconds, seconds, look)
  showLabel(parts, "count", styles.count, count, look)
  showName(parts, model, styles, art and art.text, timed, look, labelColour)
  if parts.name ~= nil then
    set(parts.name, "alpha", labelAlpha)
  end
  local readied = display.readyBorder and model.ready == true and not (model.empty or model.locked)
  local ready = look.highlights.ready
  highlight.show(parts, "ready", ready.rgb, readied and ready.border or "none")
  local upkeep = cooldowntile.upkeep(model, display)
  local alert = alerts.of("alertBorder", true, nil, display.timers, look.alerts)
  showRunning(parts, shown, buff ~= nil, barred, upkeep, alert)
  -- A running buff's time takes the highlight's colour, and one kept up its alert's near its end.
  local run, lit = look.highlights.run.rgb, look.text
  if upkeep == nil and buff ~= nil then
    lit = run
  elseif upkeep == "ending" and alert ~= nil then
    lit = colour.plain(alert.colour)
  end
  showTime(parts, styles.buff, buff and buff.text or debuff and debuff.text, look, lit)
  showDrain(parts, drain, run)
  showLock(parts, model.locked)
end

-- Moves a shown tile's seconds left, charge bars and queued border on to since seconds after the server tick, its
-- flash by seconds, and the light on its border to clock, or not for nil. Returns whether its seconds left changed.
function cooldowntile.step(parts, since, seconds, clock)
  if parts.charging ~= nil then
    for i in ipairs(parts.charging) do
      fillCharge(parts, parts.charging, i, since)
    end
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

-- A cooldown group: a grid of ability tiles, each with its icon or initials, labels for its keybind, seconds left
-- while cooling, count of charges, recast stages and spender stacks, and name, each placed, sized and coloured as the
-- group's src/labels settings say, a bar for charges and stacks, a border in the queued highlight's colour while its
-- ability is queued, and, where the group asks for them, the ready highlight while it is ready and a flash as it
-- becomes so. Where the look asks for it, the global cooldown darkens each ready tile a little and runs over it as a
-- clock wipe. While its ability's buff runs, a tile shows the buff's time in the group's buff style, with the running
-- buff highlight. Highlight colours and borders come from the look's highlights. A group whose src/timerbars record
-- shows bars is instead a src/timerlist of its cooling abilities.
local cooldowngroup = {}

local draw = require("src/draw")
local highlight = require("src/highlight")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local layout = require("src/layout")
local savedgroups = require("src/savedgroups")
local style = require("src/style")
local swipe = require("src/swipe")
local tileicon = require("src/tileicon")
local timerbars = require("src/timerbars")
local timerlist = require("src/timerlist")
local zoomicon = require("src/zoomicon")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleText = hudparts.styleText
local styleFont = hudparts.styleFont
local screenPos = hudparts.screenPos
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
local STACK_COLOURS = hudparts.STACK_COLOURS
-- Tile backgrounds are translucent so the game shows through empty tiles.
local TILE_ALPHA = 0.6
-- How far the global cooldown darkens a ready tile under its wipe.
local GLOBAL_DIM = 0.25

-- Tiles at least this big show their seconds in the larger font.
local LARGE_TILE = 40
-- The settings of a group that redraw its tiles when they change.
local DISPLAY = {
  "size",
  "perRow",
  "grow",
  "gap",
  "cooling",
  "abilities",
  "readyBorder",
  "readyFlash",
  "buffStyle",
}
-- A ready flash: white over the tile, stepping down from FLASH_ALPHA over FLASH seconds.
local FLASH = 0.4
local FLASH_STEPS = 5
local FLASH_ALPHA = 0.8
-- A tile whose ability can't be cast takes the native action bar's look: a dark icon tint and a faded grey
-- keybind.
local UNTINTED = 0xffffff
local BLOCKED_ICON = 0x333333
local BLOCKED_TEXT = 0xa5a5a5
local BLOCKED_ALPHA = 0.6
-- A tile bar's height, and while any of it holds a whole cast.
local TILE_BAR = 3
local LIT_TILE_BAR = 5
local COUNT_HEIGHT = 14
-- A queued tile's border: a steady band, and a light segment that runs once around it each server tick.
local SERVER_TICK = 0.6
local BAND = 2
local CHASE = 0xfff1c4
local CHASE_SHARE = 0.3
-- A tile whose key is pressed: a thin frame and a wash over its icon in the queued highlight's colour, and its keybind
-- on a box of that colour KEY_H tall, KEY_CHAR wide for each character and KEY_PAD more, in dark or light text as the
-- colour needs.
local WASH_ALPHA = 0x40
local KEY_H = 14
local KEY_CHAR = 7
local KEY_PAD = 5
-- A buff's plate height, and the bar under a buff's time in the Bar style, with the fill inset 1 px.
local PLATE_H = 15
local DRAIN_H = 5

-- Each label's text role while it follows the Style page's size, by src/savedgroups LABELS id. The seconds take the
-- larger seconds role on a tile at least LARGE_TILE big. A buff's time takes the body role on a plate, the seconds role
-- large and the small one over a bar.
local ROLES = { seconds = "smallSeconds", keybind = "small", count = "body", name = "small", itemName = "small" }
-- Each label's box at that size on a size pixel tile in a buff style, and how far in from the tile's sides it sits;
-- see labels.place.
local SPOTS = {
  buff = function(size, buffStyle)
    if buffStyle == "large" then
      return { w = size - 6, h = 18, padX = 3, padY = 2 }
    elseif buffStyle == "bar" then
      return { w = size - 4, h = 12, padX = 2, padY = 2 }
    end
    return { w = size, h = PLATE_H, padX = 0, padY = 0 }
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
-- The text role label id draws in on a size pixel tile in buffStyle while it follows the Style page's size.
function cooldowngroup.role(id, size, buffStyle)
  if id == "buff" then
    if buffStyle == "bar" then
      return "small"
    elseif buffStyle ~= "large" then
      return "body"
    end
    id = "seconds"
  end
  if id == "seconds" and size >= LARGE_TILE then
    return "seconds"
  end
  return ROLES[id]
end

-- The models of a group concealed while it shows bars, which keeps one bar's room.
local NO_MODELS = {}

-- The labels of a group not yet configured.
local DEFAULT_LABELS = {}
for _, def in ipairs(savedgroups.LABELS) do
  DEFAULT_LABELS[def.id] = def.default
end

-- Each label's { on, setting, spot, font, rgb, points, grow } for a group's labels, a src/savedgroups record's, on
-- size pixel tiles in buffStyle and look, and whether one of them, or the initials, takes a font the client has no
-- outlined copy of while look outlines text, which takes four more labels under each.
local function resolve(settings, size, look, buffStyle)
  local out = {}
  local edged = look.outline and style.outlineFont(look.fonts.small) == nil
  for _, id in ipairs({ "buff", "seconds", "keybind", "count", "name", "itemName" }) do
    local role = cooldowngroup.role(id, size, buffStyle)
    local setting = settings[id]
    local font = labels.font(setting, look, role)
    out[id] = {
      on = setting.on,
      setting = setting,
      spot = SPOTS[id](size, buffStyle),
      font = font,
      rgb = labels.rgb(setting.colour),
      points = labels.points(setting, look, role),
      grow = labels.points(setting, look, role) - style.ROLES[role] - look.step,
    }
    edged = edged or look.outline and style.outlineFont(font) == nil
  end
  return out, edged
end

-- Adds part, built after the tile, to the parts hidden with it.
local function addPart(parts, part)
  parts.all[#parts.all + 1] = part
  return part
end

-- Builds one cooldown tile's components, or returns nil when the client refuses one. placeTile positions and sizes
-- them. What few tiles show, such as initials, a count and a bar, is built when first needed. edged builds labels
-- that can take an outline, clipped an icon that can zoom, and swiped the global cooldown's wipe.
local function tile(layer, edged, clipped, swiped)
  draw.refused()
  local label = edged and draw.edgedText or draw.text
  local parts = {
    edged = edged,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    background = rect(layer, COLOURS.tile, 0, 0, 0, 0),
  }
  if clipped then
    parts.clip, parts.icon = zoomicon.create(layer)
  else
    parts.icon = draw.new(ui.Sprite, layer)
  end
  parts.dim = rect(layer, COLOURS.border, 0, 0, 0, 0)
  parts.swipe = swiped and swipe.create(layer) or nil
  parts.keybind = label(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 21, 12)
  parts.seconds = label(layer, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  -- The icon comes before the layer that holds it, as the parts are destroyed in this order.
  parts.all = { parts.edge, parts.background, parts.icon, parts.dim, parts.keybind, parts.seconds, parts.clip }
  if swiped then
    addPart(parts, parts.swipe)
  end
  if draw.refused() then
    for _, part in ipairs(parts.all) do
      draw.drop(part)
    end
    return nil
  end
  parts.inner = { parts.background, parts.clip or parts.icon, parts.dim, parts.swipe }
  set(parts.background, "alpha", TILE_ALPHA)
  return parts
end

local function labelOf(parts, layer, font, horizontal, width, height)
  local label = parts.edged and draw.edgedText or draw.text
  return addPart(parts, label(layer, font, horizontal, 0, 0, width, height))
end

local function placeInitials(parts)
  pos(parts.initials, parts.x + 4, parts.y + parts.size - 15)
  draw.size(parts.initials, parts.size - 8, 12)
end

-- Builds the bar along a tile's bottom edge.
local function buildBar(parts, layer)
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

-- Parts drawn over the whole tile, each built when first shown.
local OVERLAYS = { "lit", "ready", "run", "flash" }

-- Moves and sizes a tile's parts but its labels, which showTile places, for a size pixel tile at x, y.
local function placeTile(parts, x, y, size)
  parts.x = x
  parts.y = y
  parts.size = size
  pos(parts.edge, x, y)
  draw.size(parts.edge, size, size)
  for _, inner in ipairs(parts.inner) do
    pos(inner, x + 1, y + 1)
    draw.size(inner, size - 2, size - 2)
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
    local sides = b.sides
    pos(sides[1], x, y)
    draw.size(sides[1], size, BAND)
    pos(sides[2], x + size - BAND, y)
    draw.size(sides[2], BAND, size)
    pos(sides[3], x, y + size - BAND)
    draw.size(sides[3], size, BAND)
    pos(sides[4], x, y)
    draw.size(sides[4], BAND, size)
  end
end

-- Moves piece over the part from a to b of side, 1 to 4 clockwise from the top, of parts' queued border band,
-- measured from the corner the side starts at.
local function placePiece(piece, parts, side, a, b)
  local x = parts.x
  local y = parts.y
  local long = b - a + BAND
  set(piece, "hidden", false)
  if side == 1 then
    pos(piece, x + a, y)
    draw.size(piece, long, BAND)
  elseif side == 2 then
    pos(piece, x + parts.size - BAND, y + a)
    draw.size(piece, BAND, long)
  elseif side == 3 then
    pos(piece, x + parts.size - BAND - b, y + parts.size - BAND)
    draw.size(piece, long, BAND)
  else
    pos(piece, x, y + parts.size - BAND - b)
    draw.size(piece, BAND, long)
  end
end

-- Moves pieces, three at most, over share of a tile's band from phase of the way round it, clockwise from the top
-- left corner, split across the sides it spans, and hides the pieces it needs none of.
local function runSegment(parts, pieces, phase, share)
  local run = parts.size - BAND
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
  runSegment(parts, parts.border.chase, (since % SERVER_TICK) / SERVER_TICK, CHASE_SHARE)
end

-- Shows or hides a tile's queued border in rgb, building it on the tile's first queue.
local function showQueued(parts, layer, queued, since, rgb)
  if not queued then
    if parts.border ~= nil then
      draw.hideAll(parts.border.all, true)
    end
    return
  end
  if parts.border == nil then
    parts.border = border(layer)
    placeTile(parts, parts.x, parts.y, parts.size)
  end
  for _, side in ipairs(parts.border.sides) do
    set(side, "rgb", rgb)
  end
  draw.hideAll(parts.border.sides, false)
  showChase(parts, since)
end

-- Shows or hides a ready tile's highlight, a src/highlight border in its colour.
local function showReady(parts, layer, on, look)
  local ready = look.highlights.ready
  highlight.show(parts, "ready", layer, on, parts.x, parts.y, parts.size, parts.size, ready.rgb, ready.border)
end

-- Draws a tile's flash with left of its FLASH seconds to go, in FLASH_STEPS steps, or hides it once none is.
local function showFlash(parts, left)
  parts.flashLeft = left > 0 and left or nil
  if left > 0 then
    draw.size(parts.flash, parts.size, parts.size)
    set(parts.flash, "alpha", FLASH_ALPHA * math.ceil(left / FLASH * FLASH_STEPS - 1e-6) / FLASH_STEPS)
  end
  set(parts.flash, "hidden", left <= 0)
end

local function endFlash(parts)
  if parts.flashLeft ~= nil then
    showFlash(parts, 0)
  end
end

-- Whether the wipe of global, the global cooldown running or nil, shows on a tile of model: a cooling one shows its own
-- time, and a passive one, such as Ammo in use, casts nothing.
local function wiped(parts, model, global)
  return global ~= nil and parts.swipe ~= nil and model.ready == true and not model.passive
end

-- Runs the wipe of global over a tile from since seconds after the server tick it was read at, once for each global
-- cooldown, or hides it.
local function showSwipe(parts, on, global, since)
  if not on then
    if parts.swipeStart ~= nil then
      parts.swipeStart = nil
      set(parts.swipe, "hidden", true)
    end
  elseif parts.swipeStart ~= global.start or parts.swipeLength ~= global.length then
    parts.swipeStart, parts.swipeLength = global.start, global.length
    swipe.run(parts.swipe, global.length - global.remaining + since, global.length, global.still)
  end
end

-- Hides a tile with all that is drawn over it, and forgets that it was cooling, so showing it again never flashes.
local function hideTile(parts, layer)
  draw.hideAll(parts.all, true)
  showQueued(parts, layer, false)
  showReady(parts, layer, false, DEFAULT_LOOK)
  highlight.show(parts, "run", layer, false)
  endFlash(parts)
  parts.visible = false
  parts.remaining, parts.recharge, parts.cooling, parts.swipeStart = nil, nil, nil, nil
end

-- Lights a tile in rgb while the key its keybind names is pressed, or puts it out with keybind nil. The canvas is
-- built on the tile's first press, and redrawn only for another size, keybind or colour.
local function showLit(parts, layer, keybind, rgb)
  local lit = parts.lit
  if keybind == nil then
    if lit ~= nil then
      set(lit, "hidden", true)
    end
    return
  end
  if lit == nil then
    lit = draw.new(ui.Canvas, layer)
    parts.lit = lit
    pos(lit, parts.x, parts.y)
  end
  local size = parts.size
  if parts.litSize ~= size or parts.litKey ~= keybind or parts.litRgb ~= rgb then
    parts.litSize, parts.litKey, parts.litRgb = size, keybind, rgb
    local solid = draw.opaque(rgb)
    draw.size(lit, size, size)
    lit:Clear()
    lit:AddRectangle(0, 0, size, size, rgb << 8 | WASH_ALPHA)
    lit:AddRectangle(0, 0, size, 1, solid)
    lit:AddRectangle(0, size - 1, size, 1, solid)
    lit:AddRectangle(0, 0, 1, size, solid)
    lit:AddRectangle(size - 1, 0, 1, size, solid)
    local w = math.min(size, #keybind * KEY_CHAR + KEY_PAD)
    lit:AddRectangle(size - w, 0, w, KEY_H, solid)
    local dark = style.dark(rgb)
    local textRgb = dark and COLOURS.border or COLOURS.highlight
    draw.addEdgedText(lit, size - w, 0, w, KEY_H, keybind, FONTS.small, textRgb, dark and rgb or COLOURS.border)
  end
  set(lit, "hidden", false)
end

-- Shows a cooling tile's whole seconds left, since seconds after the server tick its model was read at, rounded
-- up so it reads 1 until the tick that readies it. Returns whether the label changed.
local function showSeconds(parts, since)
  local shown = math.max(1, math.ceil(parts.remaining - since - 1e-6))
  if shown == parts.shown then
    return false
  end
  parts.shown = shown
  set(parts.seconds, "content", tostring(shown))
  return true
end

-- Width of a recharge bar's white fill, since seconds after the server tick its model was read at.
local function rechargeWidth(parts, since)
  local recharge = parts.recharge
  local done = 1 - (recharge.remaining - since) / recharge.length
  return math.floor((parts.size - 2) * math.max(0, math.min(1, done)))
end

-- Draws a tile's bar along its bottom edge: a spender's stacks in its row colour with whole casts in the next hit
-- highlight's colour, nextRgb, and a notch at one cast, or a charge's recharge in white. Returns the bar's height, 0
-- with none.
local function showBar(parts, layer, model, since, size, nextRgb)
  local stacks = model.stacks
  parts.recharge = model.recharge
  if stacks == nil and model.recharge == nil then
    if parts.bar ~= nil then
      draw.hideAll(parts.bar, true)
    end
    return 0
  end
  if parts.bar == nil then
    buildBar(parts, layer)
  end
  local w = size - 2
  local h = (stacks ~= nil and stacks.gold > 0) and LIT_TILE_BAR or TILE_BAR
  local x = parts.x + 1
  local top = parts.y + size - 1 - h
  set(parts.track, "hidden", false)
  set(parts.fill, "hidden", false)
  pos(parts.track, x, top)
  draw.size(parts.track, w, h)
  pos(parts.fill, x, top)
  local notch = stacks and stacks.notch
  set(parts.gold, "hidden", stacks == nil or stacks.gold == 0)
  set(parts.notchEdge, "hidden", notch == nil)
  set(parts.notch, "hidden", notch == nil)
  if stacks == nil then
    set(parts.fill, "rgb", COLOURS.highlight)
    draw.size(parts.fill, rechargeWidth(parts, since), h)
    return h
  end
  set(parts.fill, "rgb", STACK_COLOURS[stacks.key])
  draw.size(parts.fill, w * stacks.count // stacks.max, h)
  if stacks.gold > 0 then
    set(parts.gold, "rgb", nextRgb)
    pos(parts.gold, x, top)
    draw.size(parts.gold, w * stacks.gold // stacks.max, h)
  end
  if notch ~= nil then
    local notchX = x + w * notch // stacks.max - 1
    pos(parts.notchEdge, notchX - 1, top)
    draw.size(parts.notchEdge, 4, h)
    pos(parts.notch, notchX, top)
    draw.size(parts.notch, 2, h)
  end
  return h
end

-- Shows one of a tile's labels with content, or as it reads for nil, when shown and the label is on, or hides it.
-- r is the label's resolved style from resolve, its colour rgb unless it has its own, drawn as Auto's dark text when
-- dark, and lift the height the bottom row clears. Returns the label's box, x, y, w and h, when it shows.
local function showLabel(parts, label, r, shown, content, lift, look, rgb, dark)
  local hidden = not (shown and r.on)
  set(label, "hidden", hidden)
  if hidden then
    return
  end
  if content ~= nil then
    set(label, "content", content)
  end
  local x, y, w, h, column = labels.place(r.setting, r.spot, parts.x, parts.y, parts.size, parts.size, lift, r.grow)
  pos(label, x, y)
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  styleFont(label, r.font, look, dark == true and r.rgb == nil, r.rgb or rgb)
  return x, y, w, h
end

-- Shows a tile's running buff, a src/auras model or nil, in buffStyle: the running buff highlight's border, and the
-- buff's time or count on a plate of its colour, large, or small over a bar that empties as a timed buff runs. A count
-- has no bar. The parts are built on the tile's first buff, after its other parts so they draw over them, and hidden
-- with no buff. r is the buff label's resolved style and lift the height its bottom row clears.
local function showBuff(parts, layer, buff, buffStyle, r, lift, look)
  local run = look.highlights.run
  local s = parts.size
  highlight.show(parts, "run", layer, buff ~= nil, parts.x, parts.y, s, s, run.rgb, run.border)
  if buff == nil then
    if parts.buffTime ~= nil then
      draw.hideAll(parts.buff, true)
    end
    return
  end
  if parts.buffTime == nil then
    parts.plate = addPart(parts, rect(layer, run.rgb, 0, 0, 0, 0))
    parts.drainTrack = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
    parts.drainFill = addPart(parts, rect(layer, run.rgb, 0, 0, 0, 0))
    parts.buffTime = labelOf(parts, layer, FONTS.body, ui.AlignMode.CENTRE, 0, 0)
    parts.buff = { parts.plate, parts.drainTrack, parts.drainFill, parts.buffTime }
  end
  local size = parts.size
  local plate = buffStyle == "plate"
  -- Text that follows the HUD reads dark or white on a plate, as its colour needs.
  local rgb = plate and COLOURS.highlight or look.text
  local x, y, _, h =
    showLabel(parts, parts.buffTime, r, true, buff.text, lift, look, rgb, plate and style.dark(run.rgb))
  set(parts.plate, "hidden", not plate or x == nil)
  if plate and x ~= nil then
    local plateH = math.min(h, r.spot.h + math.max(0, r.grow))
    set(parts.plate, "rgb", run.rgb)
    pos(parts.plate, parts.x, y + (h - plateH) // 2)
    draw.size(parts.plate, size, plateH)
  end
  local bar = buffStyle == "bar" and buff.fill ~= nil
  set(parts.drainTrack, "hidden", not bar)
  set(parts.drainFill, "hidden", not bar)
  if bar then
    local top = parts.y + size - 1 - DRAIN_H
    pos(parts.drainTrack, parts.x + 1, top)
    draw.size(parts.drainTrack, size - 2, DRAIN_H)
    set(parts.drainFill, "rgb", run.rgb)
    pos(parts.drainFill, parts.x + 2, top + 1)
    draw.size(parts.drainFill, math.floor((size - 4) * math.max(0, math.min(1, buff.fill or 0))), DRAIN_H - 2)
  end
end

-- Shows a src/cooldowns tile model on a tile's parts in a src/style look with a group's display settings and its
-- labels' resolved styles, since seconds after the server tick it was read at. While its buff runs, in any style but
-- Off, it shows the buff's icon lit with no cooldown shown, and its own icon dims with its cooldown once the buff
-- ends. art is the src/tileicon record of how the player changed its icon, or nil, and global the global cooldown
-- running, or nil.
local function showTile(parts, layer, model, since, look, display, styles, art, global)
  local size = display.size
  local buffStyle = display.buffStyle
  local buff = buffStyle ~= "off" and model.buff or nil
  set(parts.edge, "hidden", false)
  set(parts.edge, "rgb", display.border)
  set(parts.background, "hidden", false)
  set(parts.background, "rgb", model.item and display.itemBackground or display.background)
  -- A running buff shows its own icon, such as Balance by Force's, whole and in place of its ability's, but not of
  -- one the player chose.
  local chosen = art and art.icon
  local buffIcon = chosen == nil and buff and buff.sprite or nil
  local icon = chosen or buffIcon or model.icon
  if icon == nil and parts.initials == nil then
    parts.initials = labelOf(parts, layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 12)
    placeInitials(parts)
  end
  set(parts.icon, "hidden", icon == nil)
  if parts.clip ~= nil then
    set(parts.clip, "hidden", icon == nil)
    zoomicon.place(parts.icon, size - 2, buffIcon == nil and art or nil)
  end
  if icon ~= nil then
    draw.icon(parts.icon, icon)
  end
  -- An empty tile, such as Ammo in use with none, dims as a cooling one does.
  local wipe = wiped(parts, model, global)
  set(parts.dim, "hidden", not wipe and (model.ready and not model.empty or buff ~= nil))
  set(parts.dim, "alpha", wipe and GLOBAL_DIM or 1 - display.cooling / 100)
  showSwipe(parts, wipe, global, since)
  parts.remaining = model.remaining
  if model.remaining ~= nil then
    showSeconds(parts, since)
  end
  local barH = showBar(parts, layer, model, since, size, look.highlights.next.rgb)
  -- Labels along the bottom clear a bar that can show, by one more than its height.
  local lift = 0
  if model.charges ~= nil or model.stacks ~= nil then
    lift = math.max(barH, TILE_BAR) + 1
  end
  if buff ~= nil and buffStyle == "bar" and buff.fill ~= nil then
    lift = math.max(lift, DRAIN_H + 1)
  end
  -- The action bar marks an ability unusable while it cools, so a tile whose buff runs is drawn usable.
  local usable = model.usable ~= false or buff ~= nil
  set(parts.icon, "rgb", usable and UNTINTED or BLOCKED_ICON)
  local labelColour = COLOURS.dimText
  if not usable then
    labelColour = BLOCKED_TEXT
  elseif model.ready then
    labelColour = look.text
  end
  local labelAlpha = usable and 1 or BLOCKED_ALPHA
  if parts.initials ~= nil then
    set(parts.initials, "hidden", icon ~= nil)
    set(parts.initials, "content", model.initials)
    styleText(parts.initials, "small", look, false, labelColour)
    set(parts.initials, "alpha", labelAlpha)
  end
  showLabel(parts, parts.keybind, styles.keybind, model.keybind ~= nil, model.keybind, lift, look, labelColour)
  set(parts.keybind, "alpha", labelAlpha)
  showLabel(parts, parts.seconds, styles.seconds, not model.ready and buff == nil, nil, lift, look)
  if parts.count == nil and model.count ~= nil and styles.count.on then
    parts.count = labelOf(parts, layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, COUNT_HEIGHT)
  end
  if parts.count ~= nil then
    showLabel(parts, parts.count, styles.count, model.count ~= nil, model.count, lift, look)
  end
  -- An item tile, whose icon is a dark item sprite, shows its short name under the Item name label's settings.
  local nameStyle = model.item and styles.itemName or styles.name
  if parts.name == nil and nameStyle.on then
    parts.name = labelOf(parts, layer, FONTS.small, ui.AlignMode.CENTRE, 0, 12)
  end
  if parts.name ~= nil then
    local name = model.item and model.short or model.name
    if name ~= nil then
      -- A short item name may reach the tile's edges.
      name = labels.fit(name, model.item and size or size - 4, nameStyle.points)
    end
    showLabel(parts, parts.name, nameStyle, name ~= nil, name, lift, look, labelColour)
    set(parts.name, "alpha", labelAlpha)
  end
  showReady(parts, layer, display.readyBorder and model.ready == true and not model.empty, look)
  showBuff(parts, layer, buff, buffStyle, styles.buff, lift, look)
end

-- Whether a group set to show abilities, "all", "ready" or "cooling", shows model.
local function wanted(abilities, model)
  return abilities == "all" or (abilities == "ready") == (model.ready == true)
end

-- A cooldown group of any number of ability tiles laid out by layout.grid. configure takes a src/savedgroups record and
-- the tile colours of every bar, or nil for the defaults, returns whether its display settings changed, and redraws on
-- the next update. update takes src/cooldowns tiles, the seconds since the server tick they were read at and the global
-- cooldown running then, { start, remaining, length, still }, or nil, and returns whether bounds changed: start tells
-- one from the next, remaining and length are seconds, and still holds the wipe in place. bounds spans the shown tiles
-- from the group's place, which is origin inside its layer, and an empty group's sides meet at its axis.
-- conceal(count) hides the group in place of an update, keeping the room of count tiles, or none with nil, and
-- returns the same. step(since, seconds) counts the cooling tiles down, moves recharge bars and runs the queued
-- tile's border from that tick, plays flashes on by seconds, and returns at once when none moves.
-- Tiles are built as the group first needs them, inside its layer, and go with it on destroy; one the client refuses
-- is left out whole.
-- Ready tiles are bright with their keybind; cooling tiles are dimmed with whole seconds left; tiles whose ability
-- can't be cast are tinted dark. The queued ability's tile has a border with a light segment running round it.
-- press(keybind) lights the tiles with that keybind until the next press, nil for none. Hovering a tile shows its
-- tooltip, with the description describe(key) returns, when given. artOf(key), which may be left out, returns how the
-- player changed an ability's icon, a src/tileicon record or nil. setLook(look) restyles the tiles' text and
-- returns false, as it moves no bounds. shownBuffs holds as keys the buff sprites whose time or count a shown tile
-- shows. With its record showing bars, the group lists only its cooling abilities as bars, the soonest ready nearest
-- its place, each filling as its ability comes back, and step counts them down.
function cooldowngroup.create(root, tooltip, describe, artOf)
  local layer = draw.new(ui.Layer, root)
  local tiles = {}
  local display = nil
  local current = {}
  -- Shown tiles, how many of them are cooling, recharging, queued or flashing, and the queued tile's index or nil.
  local count = 0
  local moving = 0
  local queued = nil
  local pressed = nil
  -- The look shown and the seconds since the server tick of the models shown.
  local look = DEFAULT_LOOK
  local shownSince = 0
  local shownGlobal = nil
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local origin = { x = 0, y = 0 }
  local group = { layer = layer, bounds = bounds, origin = origin, inUse = true, shownBuffs = {} }
  -- The number of tiles asked for when the client last refused one, so a full pool is tried again only for another.
  local refusedFor = nil
  -- Each label's resolved style, and whether the tiles' labels need edge copies, for the display and look shown.
  local styles, edged = resolve(DEFAULT_LABELS, 0, look, "plate")
  -- Whether the tiles' icons can zoom, which takes a layer each, from the first shown that does.
  local clipped = false
  local restyle, updateList
  -- The timer bars, built on the first update that shows them, the entries they show and their sorted order, each
  -- reused, and the settings they draw with.
  local list = nil
  local entries = {}
  local sorted = {}
  local barText = {}
  local barSettings = { text = barText, edge = COLOURS.border }

  local function showTooltip(i)
    local model = current[i]
    if model == nil or not tiles[i].visible then
      tooltip.hide()
      return
    end
    local x, y = screenPos(layer, tiles[i].x, tiles[i].y)
    tooltip.show({
      title = model.name,
      left = model.cooldown and ("Cooldown " .. model.cooldown .. "s") or nil,
      right = model.keybind and ("Key " .. model.keybind) or nil,
      info = describe and describe(model.key),
      foot = model.ready and "Ready" or ("Ready in " .. tiles[i].shown .. "s"),
    }, x, y, display.size)
  end

  local hover = tooltip.hover({}, showTooltip)

  local function showPressed()
    for i, parts in ipairs(tiles) do
      local keybind = i <= count and parts.visible and current[i].keybind or nil
      showLit(parts, layer, keybind == pressed and pressed or nil, look.highlights.queued.rgb)
    end
  end

  function group.press(keybind)
    if keybind ~= pressed then
      pressed = keybind
      showPressed()
    end
  end

  function group.configure(d, all)
    local background = savedgroups.tileRgb(d, all, "background")
    local itemBackground = savedgroups.tileRgb(d, all, "background", savedgroups.ITEM_BACKGROUND)
    local edge = savedgroups.tileRgb(d, all, "border")
    local changed = display == nil
      or display.background ~= background
      or display.itemBackground ~= itemBackground
      or display.border ~= edge
    for _, field in ipairs(DISPLAY) do
      changed = changed or display[field] ~= d[field]
    end
    if not changed then
      for id, setting in pairs(display.labels) do
        changed = changed or not labels.same(setting, d.labels[id])
      end
      changed = changed or not timerbars.same(display.timers, d.timers)
    end
    if changed then
      display = {
        labels = {},
        background = background,
        itemBackground = itemBackground,
        border = edge,
        timers = timerbars.read(d.timers),
      }
      for _, field in ipairs(DISPLAY) do
        display[field] = d[field]
      end
      for id, setting in pairs(d.labels) do
        display.labels[id] = labels.read(setting, setting)
      end
      restyle()
    end
    return changed
  end

  -- Takes shown, the bounds layout.grid gives, or none at all for nil. Returns whether they changed.
  local function setBounds(shown)
    local x, y, w, h = 0, 0, 0, 0
    if shown ~= nil then
      x, y, w, h = shown.x, shown.y, shown.w, shown.h
    end
    local moved = bounds.x ~= x or bounds.y ~= y or bounds.w ~= w or bounds.h ~= h
    bounds.x, bounds.y, bounds.w, bounds.h = x, y, w, h
    return moved
  end

  local function grid(n)
    return layout.grid(n, display.size, display.gap, display.perRow, display.grow, layout.BASE_TILES)
  end

  function group.conceal(room)
    group.inUse = room ~= nil
    set(layer, "hidden", true)
    if list ~= nil then
      list.hide()
    end
    if count > 0 then
      for _, parts in ipairs(tiles) do
        hideTile(parts, layer)
      end
    end
    current = {}
    count = 0
    moving = 0
    queued = nil
    for sprite in pairs(group.shownBuffs) do
      group.shownBuffs[sprite] = nil
    end
    if hover.index ~= nil then
      hover.index = nil
      tooltip.hide()
    end
    showPressed()
    if display ~= nil and display.timers.show == "bars" and room ~= nil then
      return updateList(NO_MODELS, display.timers)
    end
    return setBounds(room and grid(room).bounds)
  end

  -- Builds tiles up to n, or as many as the client allows, and returns how many of the n there are.
  local function build(n)
    if refusedFor ~= n then
      refusedFor = nil
    end
    while #tiles < n and refusedFor == nil do
      local parts = tile(layer, edged, clipped, look.globalSwipe)
      if parts == nil then
        refusedFor = n
      else
        tiles[#tiles + 1] = parts
        hover.add(parts)
      end
    end
    return math.min(n, #tiles)
  end

  local function art(model)
    return artOf and artOf(model.key) or nil
  end

  -- Destroys every tile, for the next update to build again with what a new text edge or a zoomed icon needs.
  local function dropTiles()
    for _, parts in ipairs(tiles) do
      for _, part in ipairs(parts.all) do
        draw.drop(part)
      end
      for _, part in ipairs(parts.border and parts.border.all or {}) do
        draw.drop(part)
      end
      for _, over in ipairs(OVERLAYS) do
        if parts[over] ~= nil then
          draw.drop(parts[over])
        end
      end
    end
    tiles = {}
    hover = tooltip.hover({}, showTooltip)
    refusedFor = nil
  end

  -- Resolves the labels' styles for the display and look shown, building every tile again when their labels
  -- cannot take the edge the look needs, or hold copies they no longer need, and when the wipe was turned on or off.
  function restyle()
    local d = display or { labels = DEFAULT_LABELS, size = 0, buffStyle = "plate" }
    styles, edged = resolve(d.labels, d.size, look, d.buffStyle)
    if #tiles > 0 and (tiles[1].edged ~= edged or (tiles[1].swipe ~= nil) ~= look.globalSwipe) then
      dropTiles()
      group.update(current, shownSince, shownGlobal)
    end
  end

  -- Starts a tile's flash when its ability, the one it last showed, has just come off cooldown, where the group asks
  -- for flashes.
  local function flashReady(parts, model)
    if display.readyFlash and model.ready and parts.cooling == model.key then
      if parts.flash == nil then
        parts.flash = rect(layer, COLOURS.highlight, parts.x, parts.y, 0, 0)
      end
      showFlash(parts, FLASH)
    elseif not model.ready then
      endFlash(parts)
    end
    parts.cooling = not model.ready and model.key or nil
  end

  -- Shows the cooling abilities among models as timer bars by t, a src/timerbars record, centred on the icons' axis.
  -- Returns whether the bounds or origin moved.
  function updateList(models, t)
    for _, parts in ipairs(tiles) do
      if parts.visible then
        hideTile(parts, layer)
      end
    end
    if hover.index ~= nil then
      hover.index = nil
      tooltip.hide()
    end
    count, moving, queued = 0, 0, nil
    list = list or timerlist.create(layer)
    local n = 0
    for i, model in ipairs(models) do
      if model.remaining ~= nil then
        n = n + 1
        local e = entries[n] or {}
        entries[n] = e
        e.art = art(model)
        e.icon, e.name, e.stacks, e.rank = e.art and e.art.icon or model.icon, model.name, model.count, i
        e.left, e.full, e.count = model.remaining, model.cooldown, true
      end
    end
    timerlist.order(entries, n, t.longest, t.grow, sorted)
    barText.name, barText.time, barText.stacks = styles.name, styles.seconds, styles.count
    barSettings.t, barSettings.look = t, look
    barSettings.rgb = timerbars.rgb(t.colour, "cooldown")
    local x = (grid(0).w - t.width) // 2
    local _, w, h = list.update(sorted, n, barSettings, x, 0, math.max(1, #models), shownSince)
    draw.size(layer, w, h)
    local o, b = list.origin, list.bounds
    local moved = origin.x ~= o.x or origin.y ~= o.y or bounds.x ~= b.x or bounds.y ~= b.y
    moved = moved or bounds.w ~= b.w or bounds.h ~= b.h
    origin.x, origin.y = o.x, o.y
    bounds.x, bounds.y, bounds.w, bounds.h = b.x, b.y, b.w, b.h
    return moved
  end

  function group.update(models, since, global)
    group.inUse = true
    set(layer, "hidden", false)
    current = models
    shownSince = since or 0
    shownGlobal = global
    local shownBuffs = group.shownBuffs
    for sprite in pairs(shownBuffs) do
      shownBuffs[sprite] = nil
    end
    if display.timers.show == "bars" then
      return updateList(models, display.timers)
    end
    if list ~= nil then
      list.hide()
    end
    for _, model in ipairs(clipped and NO_MODELS or models) do
      if tileicon.clips(art(model)) then
        clipped = true
        dropTiles()
        break
      end
    end
    count = build(#models)
    moving = 0
    queued = nil
    local g = grid(count)
    draw.size(layer, g.w, g.h)
    local moved = setBounds(g.bounds)
    moved = moved or origin.x ~= g.originX or origin.y ~= g.originY
    origin.x, origin.y = g.originX, g.originY
    for i, parts in ipairs(tiles) do
      local model = i <= count and models[i] or nil
      if model == nil or not wanted(display.abilities, model) then
        hideTile(parts, layer)
        -- A group that shows only ready tiles still flashes one as it appears.
        parts.cooling = model ~= nil and not model.ready and model.key or nil
      else
        parts.visible = true
        placeTile(parts, g.tiles[i].x, g.tiles[i].y, display.size)
        showTile(parts, layer, model, shownSince, look, display, styles, art(model), global)
        flashReady(parts, model)
        if model.buff ~= nil and display.buffStyle ~= "off" and styles.buff.on then
          shownBuffs[model.buff.sprite] = true
        end
        local isQueued = model.queued == true and queued == nil
        if isQueued then
          queued = i
        end
        showQueued(parts, layer, isQueued, shownSince, look.highlights.queued.rgb)
        if model.remaining ~= nil or model.recharge ~= nil or isQueued or parts.flashLeft ~= nil then
          moving = moving + 1
        end
      end
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    showPressed()
    return moved
  end

  -- Forgets which abilities were cooling, so the next update flashes none, as after a weapon swap.
  function group.settle()
    for _, parts in ipairs(tiles) do
      parts.cooling = nil
    end
  end

  -- Lets the next update ask again for tiles the client refused, as once another bar has made room.
  function group.retry()
    refusedFor = nil
  end

  function group.setLook(newLook)
    if newLook == look then
      return false
    end
    look = newLook
    restyle()
    if display ~= nil and display.timers.show == "bars" then
      updateList(current, display.timers)
      return false
    end
    for i = 1, count do
      if tiles[i].visible then
        showTile(tiles[i], layer, current[i], shownSince, look, display, styles, art(current[i]), shownGlobal)
      end
    end
    if queued ~= nil then
      showQueued(tiles[queued], layer, true, shownSince, look.highlights.queued.rgb)
    end
    showPressed()
    return false
  end

  function group.step(since, seconds)
    if list ~= nil then
      list.step(since)
    end
    if moving == 0 then
      return
    end
    for i = 1, count do
      local parts = tiles[i]
      if parts.remaining ~= nil and showSeconds(parts, since) and hover.index == i then
        showTooltip(i)
      end
      if parts.recharge ~= nil then
        draw.width(parts.fill, rechargeWidth(parts, since))
      end
      if parts.flashLeft ~= nil then
        showFlash(parts, parts.flashLeft - seconds)
        if parts.flashLeft == nil and parts.recharge == nil and i ~= queued then
          moving = moving - 1
        end
      end
    end
    if queued ~= nil then
      showChase(tiles[queued], since)
    end
  end

  function group.destroy()
    if hover.index ~= nil then
      hover.index = nil
      tooltip.hide()
    end
    draw.destroy(layer)
  end

  return group
end

return cooldowngroup

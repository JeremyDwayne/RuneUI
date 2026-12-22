-- A cooldown group: a grid of ability tiles, each with its icon or initials, labels for its keybind, seconds left
-- while cooling, count of charges, recast stages and spender stacks, and name, each placed, sized and coloured as the
-- group's src/labels settings say, a bar for charges and stacks, a border in the queued highlight's colour while its
-- ability is queued, and, where the group asks for them, the ready highlight while it is ready and a flash as it
-- becomes so. Where the look asks for it, the global cooldown runs over each ready tile as a clock wipe. While
-- its ability's buff runs, a tile shows the buff's time large, with the running buff highlight or, in the bar style and
-- for an ability cast in stages, over a draining bar. An effect kept up, the necromancy spirits or an ability's debuff
-- on the target, shows its time plainly, with a solid border and a flash near its end and a dashed one while missing.
-- Highlight colours and borders come from the look's highlights. A group whose src/timerbars record shows bars is
-- instead a src/timerlist of its cooling abilities.
local cooldowngroup = {}

local buffmatch = require("src/buffmatch")
local draw = require("src/draw")
local flash = require("src/flash")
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

local styleFont = hudparts.styleFont
local screenPos = hudparts.screenPos
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
local STACK_COLOURS = hudparts.STACK_COLOURS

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
-- The bar under a buff's time, with the fill inset 1 px.
local DRAIN_H = 5
-- The light on a running buff's border: the seconds it takes to go round, how often it moves, each segment's share of
-- the way round, and how much white its colour takes.
local LAP = 2.4
local LIGHT_STEP = 0.04
local LIGHT_SHARE = 0.16
local LIGHT_PALE = 0.75

-- Each label's text role while it follows the Style page's size, by src/savedgroups LABELS id, but a buff's time, which
-- follows the tile's. The seconds take the larger seconds role on a tile at least LARGE_TILE big.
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
function cooldowngroup.points(id, size, look)
  return id == "buff" and labels.timePoints(MATCH_HUD, look, size) or style.ROLES[role(id, size)] + look.step
end

-- The models of a group concealed while it shows bars, which keeps one bar's room, and the bounds of one with no room.
local NO_MODELS = {}
local NO_ROOM = { x = 0, y = 0, w = 0, h = 0 }

-- Each label's hudparts.resolve style, with its spot and grow as labels.place takes them, for the tiles of a group
-- showing display, a src/savedgroups record, in look, with the tiles' background and border colours from it or all, the
-- tile colours of every bar. Also returns whether a label, or the initials, takes a font the client has no outlined
-- copy of while look outlines text, which takes four more labels under each. A buff's time always has an outline.
local function resolve(display, all, look)
  local size = display.size
  local out = {
    background = savedgroups.tileRgb(display, all, "background"),
    border = savedgroups.tileRgb(display, all, "border"),
  }
  local edged = look.outline and style.outlineFont(look.fonts.small) == nil
  for id, setting in pairs(display.labels) do
    local text
    if id == "buff" then
      text = hudparts.resolveTime(setting, look, size)
      text.grow = 0
    else
      text = hudparts.resolve(setting, look, role(id, size))
      text.grow = text.points - cooldowngroup.points(id, size, look)
      edged = edged or look.outline and style.outlineFont(text.font) == nil
    end
    text.spot = SPOTS[id](size, text.points)
    out[id] = text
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
    layer = layer,
    edged = edged,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0),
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
  return parts
end

local function labelOf(parts, font, horizontal, width, height)
  local label = parts.edged and draw.edgedText or draw.text
  return addPart(parts, label(parts.layer, font, horizontal, 0, 0, width, height))
end

local function placeInitials(parts)
  pos(parts.initials, parts.x + 4, parts.y + parts.size - 15)
  draw.size(parts.initials, parts.size - 8, 12)
end

-- Builds the bar along a tile's bottom edge.
local function buildBar(parts)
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

-- Parts drawn over all of a tile inside its black edge, each built when first shown.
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
      pos(parts[over], x + 1, y + 1)
    end
  end
  local b = parts.border
  if b ~= nil then
    local sides, inner, far = b.sides, size - 2, size - 1 - BAND
    pos(sides[1], x + 1, y + 1)
    draw.size(sides[1], inner, BAND)
    pos(sides[2], x + far, y + 1)
    draw.size(sides[2], BAND, inner)
    pos(sides[3], x + 1, y + far)
    draw.size(sides[3], inner, BAND)
    pos(sides[4], x + 1, y + 1)
    draw.size(sides[4], BAND, inner)
  end
end

-- Moves piece over the part from a to b of side, 1 to 4 clockwise from the top, of parts' queued border band,
-- measured from the corner the side starts at.
local function placePiece(piece, parts, side, a, b)
  local x, y = parts.x + 1, parts.y + 1
  local far = parts.size - 2 - BAND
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
  local run = parts.size - 2 - BAND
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

-- Shows a tile's queued border as shown says, or hides it for nil, building it on the tile's first queue.
local function showQueued(parts, shown)
  if shown == nil then
    if parts.border ~= nil then
      draw.hideAll(parts.border.all, true)
    end
    return
  end
  if parts.border == nil then
    parts.border = border(parts.layer)
    placeTile(parts, parts.x, parts.y, parts.size)
  end
  for _, side in ipairs(parts.border.sides) do
    set(side, "rgb", shown.look.highlights.queued.rgb)
  end
  draw.hideAll(parts.border.sides, false)
  showChase(parts, shown.since)
end

-- Moves the light on a tile's running buff border to clock seconds into its laps: two segments half way round from each
-- other.
local function placeLight(parts, clock)
  local phase = clock % LAP / LAP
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

-- Runs the wipe of the global cooldown shown holds over a tile of model, once for each global cooldown, or hides it. A
-- cooling tile shows its own time instead, and a passive one, such as Ammo in use, casts nothing.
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

-- Hides a tile with all that is drawn over it, and forgets that it was cooling, so showing it again never flashes.
local function hideTile(parts)
  draw.hideAll(parts.all, true)
  showQueued(parts, nil)
  highlight.hide(parts, "ready")
  highlight.hide(parts, "run")
  showLight(parts, nil)
  flash.stop(parts)
  parts.visible = false
  parts.remaining, parts.recharge, parts.cooling, parts.swipeStart = nil, nil, nil, nil
end

-- Lights a tile in rgb while the key its keybind names is pressed, or puts it out with keybind nil. The canvas is
-- built on the tile's first press, and redrawn only for another size, keybind or colour.
local function showLit(parts, keybind, rgb)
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
    pos(lit, parts.x + 1, parts.y + 1)
  end
  local size = parts.size - 2
  if parts.litSize ~= size or parts.litKey ~= keybind or parts.litRgb ~= rgb then
    parts.litSize, parts.litKey, parts.litRgb = size, keybind, rgb
    local solid = draw.opaque(rgb)
    draw.size(lit, size, size)
    lit:Clear()
    lit:AddRectangle(0, 0, size, size, rgb << 8 | WASH_ALPHA)
    highlight.frame(lit, 0, 0, size, size, 1, solid)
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
-- highlight's colour and a notch at one cast, or a charge's recharge in white. Returns the bar's height, 0 with none.
local function showBar(parts, model, shown)
  local stacks = model.stacks
  parts.recharge = model.recharge
  if stacks == nil and model.recharge == nil then
    if parts.bar ~= nil then
      draw.hideAll(parts.bar, true)
    end
    return 0
  end
  if parts.bar == nil then
    buildBar(parts)
  end
  local w = parts.size - 2
  local h = (stacks ~= nil and stacks.gold > 0) and LIT_TILE_BAR or TILE_BAR
  local x = parts.x + 1
  local top = parts.y + parts.size - 1 - h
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
    draw.size(parts.fill, rechargeWidth(parts, shown.since), h)
    return h
  end
  set(parts.fill, "rgb", STACK_COLOURS[stacks.key])
  draw.size(parts.fill, w * stacks.count // stacks.max, h)
  if stacks.gold > 0 then
    set(parts.gold, "rgb", shown.look.highlights.next.rgb)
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

-- Shows one of a tile's labels with content, or hides it for nil content or while it is off. r is the label's resolved
-- style, whose colour is rgb unless it has its own. A time drawn large, whose style has fonts, takes the one its text
-- fits the tile in, always outlined, and moves down clear of the tile's count. The bottom row clears parts.lift.
local function showLabel(parts, label, r, content, look, rgb)
  local hidden = content == nil or not r.on
  set(label, "hidden", hidden)
  if hidden then
    return
  end
  set(label, "content", content)
  local size, font, shift = parts.size, r.font, 0
  if r.fonts ~= nil then
    local share = labels.timeShare(content, parts.counted ~= nil)
    font = r.fonts[share]
    if parts.counted ~= nil then
      local at = { place = r.place, points = r.shares[share] }
      shift = labels.clearance(at, parts.counted, size, parts.lift)
    end
  end
  local x, y, w, h, column = labels.place(r.setting, r.spot, parts.x, parts.y, size, size, parts.lift, r.grow)
  pos(label, x, y + shift)
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  styleFont(label, font, look, false, r.rgb or rgb, r.fonts ~= nil)
end

-- The border of a tile whose effect is kept up, by its src/auras upkeep state.
local UPKEEP_EDGES = { on = "none", ending = "solid", missing = "dashed" }

-- The src/auras upkeep state a tile of model shows, or nil: a debuff's while the group shows debuffs on the target, and
-- the spirits' while it shows running buffs.
local function upkeepOf(model, display)
  if buffmatch.DEBUFFS[model.key] ~= nil then
    return display.targetTime and model.upkeep or nil
  end
  return display.buffStyle ~= "off" and model.upkeep or nil
end

-- Marks a tile whose ability's buff is running with the running buff highlight, but not when barred, as a bar shows it.
-- One whose effect is kept up has the border of upkeep, its state or nil, in the highlight's colour while ending.
local function showRunning(parts, shown, running, barred, upkeep)
  local run = shown.look.highlights.run
  local rgb, edge = run.rgb, running and not barred and run.border or "none"
  if upkeep ~= nil then
    rgb, edge = upkeep == "ending" and run.rgb or COLOURS.highlight, UPKEEP_EDGES[upkeep]
  end
  highlight.show(parts, "run", rgb, edge)
  showLight(parts, edge == "light" and rgb or nil, shown.clock)
end

-- Shows text, what is left of the effect on a tile or nil, large in the icon in rgb. Its label is built on the tile's
-- first, with the bar showDrain shows.
local function showTime(parts, shown, text, rgb)
  if parts.buffTime == nil and text ~= nil then
    local layer = parts.layer
    parts.drainTrack = addPart(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
    parts.drainFill = addPart(parts, rect(layer, COLOURS.highlight, 0, 0, 0, 0))
    parts.buffTime = addPart(parts, draw.edgedText(layer, FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0))
  end
  if parts.buffTime ~= nil then
    showLabel(parts, parts.buffTime, shown.styles.buff, text, shown.look, rgb)
  end
end

-- Shows the bar along a tile's bottom edge that empties as its buff runs, share of it full in rgb, or hides it for nil.
local function showDrain(parts, share, rgb)
  if parts.drainFill == nil then
    return
  end
  set(parts.drainTrack, "hidden", share == nil)
  set(parts.drainFill, "hidden", share == nil)
  if share ~= nil then
    local top, w = parts.y + parts.size - 1 - DRAIN_H, parts.size - 2
    pos(parts.drainTrack, parts.x + 1, top)
    draw.size(parts.drainTrack, w, DRAIN_H)
    set(parts.drainFill, "rgb", rgb)
    pos(parts.drainFill, parts.x + 2, top + 1)
    draw.size(parts.drainFill, math.floor((w - 2) * math.max(0, math.min(1, share))), DRAIN_H - 2)
  end
end

-- Shows a tile's icon, or its initials while it has none. A running buff, or nil, shows its own icon, such as Balance
-- by Force's, whole and lit in place of its ability's, but not of one the player chose in art, a src/tileicon record.
local function showIcon(parts, model, shown, art, buff)
  local chosen = art and art.icon
  local buffIcon = chosen == nil and buff and buff.sprite or nil
  local icon = chosen or buffIcon or model.icon
  set(parts.edge, "hidden", false)
  set(parts.edge, "rgb", shown.styles.border)
  set(parts.background, "hidden", false)
  set(parts.background, "rgb", art and art.background or shown.styles.background)
  if icon == nil and parts.initials == nil then
    parts.initials = labelOf(parts, FONTS.small, ui.AlignMode.TOPLEFT, 0, 12)
    placeInitials(parts)
  end
  if parts.initials ~= nil then
    set(parts.initials, "hidden", icon ~= nil)
    set(parts.initials, "content", model.initials)
  end
  set(parts.icon, "hidden", icon == nil)
  if parts.clip ~= nil then
    set(parts.clip, "hidden", icon == nil)
    zoomicon.place(parts.icon, parts.size - 2, buffIcon == nil and art or nil)
  end
  if icon ~= nil then
    draw.icon(parts.icon, icon)
  end
  -- An empty tile, such as Ammo in use with none, dims as a cooling one does.
  set(parts.dim, "hidden", (model.ready and not model.empty) or buff ~= nil)
  set(parts.dim, "alpha", 1 - shown.display.cooling / 100)
end

-- Shows a src/cooldowns tile model on a tile's parts. shown is what every tile of its group draws by: { display, look,
-- styles, since, global, clock }, the group's src/savedgroups record, a src/style look, its labels' styles as resolve
-- gives them, the seconds since the server tick the models were read at, the global cooldown running or nil, and how
-- far the light on running buffs' borders is. art is a src/tileicon record of how the player changed the icon, or nil.
local function showTile(parts, model, shown, art)
  local display, look, styles = shown.display, shown.look, shown.styles
  local buff = display.buffStyle ~= "off" and model.buff or nil
  local debuff = buff == nil and display.targetTime and model.debuff or nil
  local barred = display.buffStyle == "bar" or model.recast == true
  showIcon(parts, model, shown, art, buff)
  showSwipe(parts, model, shown)
  parts.remaining = model.remaining
  if model.remaining ~= nil then
    showSeconds(parts, shown.since)
  end
  -- Labels along the bottom clear a bar that can show, by one more than its height.
  local barH = showBar(parts, model, shown)
  parts.lift = (model.charges ~= nil or model.stacks ~= nil) and math.max(barH, TILE_BAR) + 1 or 0
  local drain = barred and buff ~= nil and buff.fill or nil
  if drain ~= nil then
    parts.lift = math.max(parts.lift, DRAIN_H + 1)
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
    styleFont(parts.initials, look.fonts.small, look, false, labelColour)
    set(parts.initials, "alpha", labelAlpha)
  end
  showLabel(parts, parts.keybind, styles.keybind, model.keybind, look, labelColour)
  set(parts.keybind, "alpha", labelAlpha)
  -- The time of a buff, or of a debuff on the target, takes the cooldown's place.
  local timed = buff ~= nil or debuff ~= nil and debuff.text ~= nil and styles.buff.on
  local seconds = not model.ready and not timed and parts.shown and tostring(parts.shown) or nil
  showLabel(parts, parts.seconds, styles.seconds, seconds, look)
  -- The spirits' tile counts those up while one is missing.
  local count = model.count or buff ~= nil and buff.partial and buff.stacks or nil
  if parts.count == nil and count ~= nil and styles.count.on then
    parts.count = labelOf(parts, FONTS.body, ui.AlignMode.TOPLEFT, 0, COUNT_HEIGHT)
  end
  if parts.count ~= nil then
    showLabel(parts, parts.count, styles.count, count, look)
  end
  parts.counted = count ~= nil and styles.count.on and styles.count or nil
  -- An item tile, whose icon is a dark item sprite, shows its short name under the Item name label's settings, until a
  -- time needs its room.
  local nameStyle = model.item and styles.itemName or styles.name
  if parts.name == nil and nameStyle.on then
    parts.name = labelOf(parts, FONTS.small, ui.AlignMode.CENTRE, 0, 12)
  end
  if parts.name ~= nil then
    local name = model.item and model.short or model.name
    if model.item and timed and styles.buff.on then
      name = nil
    elseif name ~= nil then
      -- A short item name may reach the tile's edges.
      name = labels.fit(name, model.item and parts.size or parts.size - 4, nameStyle.points)
    end
    showLabel(parts, parts.name, nameStyle, name, look, labelColour)
    set(parts.name, "alpha", labelAlpha)
  end
  local readied = display.readyBorder and model.ready == true and not model.empty
  local ready = look.highlights.ready
  highlight.show(parts, "ready", ready.rgb, readied and ready.border or "none")
  local upkeep = upkeepOf(model, display)
  if upkeep ~= nil and not (display.warn and look.upkeepBorder) then
    upkeep = "on"
  end
  showRunning(parts, shown, buff ~= nil, barred, upkeep)
  -- A running buff's time takes the highlight's colour, and one kept up only near its end.
  local run = look.highlights.run.rgb
  local lit = upkeep == "ending" or (upkeep == nil and buff ~= nil)
  showTime(parts, shown, buff and buff.text or debuff and debuff.text, lit and run or look.text)
  showDrain(parts, drain, run)
end

-- Whether a group set to show abilities, "all", "ready" or "cooling", shows model.
local function wanted(abilities, model)
  return abilities == "all" or (abilities == "ready") == (model.ready == true)
end

-- A cooldown group of any number of ability tiles laid out by layout.grid. configure takes the src/savedgroups record
-- it shows, which it reads from then on, and the tile colours of every bar, or nil for the defaults. Call it again
-- after a change to either, which the next update draws. It returns whether bounds changed. update takes src/cooldowns
-- tiles, the seconds since the server tick they were read at and the global
-- cooldown running then, { start, remaining, length, still }, or nil, and returns whether bounds changed: start tells
-- one from the next, remaining and length are seconds, and still holds the wipe in place. bounds spans the shown tiles
-- from the group's place, which is origin inside its layer, and an empty group's sides meet at its axis. One showing
-- fewer tiles than least, which the caller sets, takes the room of that many.
-- conceal(count) hides the group in place of an update, keeping the room of count tiles, or none with nil, and
-- returns the same. step(since, seconds) counts the cooling tiles down, moves recharge bars and runs the queued
-- tile's border from that tick, plays flashes and the light on running buffs' borders on by seconds, and returns at
-- once when none moves.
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
  -- The tile colours of every bar, or nil for the defaults, and what the tiles draw by; see showTile.
  local all = nil
  local shown = { display = savedgroups.bar(), look = DEFAULT_LOOK, since = 0, clock = 0 }
  local current = {}
  -- Shown tiles, how many of them are cooling, recharging, queued, flashing or lit round their border, and the queued
  -- tile's index or nil.
  local count = 0
  local moving = 0
  local queued = nil
  local pressed = nil
  local group = {
    layer = layer,
    bounds = { x = 0, y = 0, w = 0, h = 0 },
    origin = { x = 0, y = 0 },
    inUse = true,
    shownBuffs = {},
    least = 0,
  }
  -- The number of tiles asked for when the client last refused one, so a full pool is tried again only for another.
  local refusedFor = nil
  -- Whether the tiles' labels need edge copies in the look shown.
  local edged = false
  -- The step the light on running buffs' borders was last drawn at.
  local lightAt = 0
  -- The src/auras upkeep state each ability's effect kept up last had, by its key; see flash.due.
  local upkeeps = {}
  -- Whether the tiles' icons can zoom, which takes a layer each, from the first shown that does.
  local clipped = false
  local restyle, updateList
  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = { text = {} }

  local function showTooltip(i)
    local model = current[i]
    if model == nil or not tiles[i].visible or layer.hidden then
      tooltip.hide()
      return
    end
    local x, y = screenPos(layer, tiles[i].x, tiles[i].y)
    tooltip.show({
      title = model.name,
      left = model.cooldown and ("Cooldown " .. model.cooldown .. "s") or nil,
      right = model.keybind and ("Key " .. model.keybind) or nil,
      info = describe and describe(model.acting or model.key),
      foot = model.ready and "Ready" or ("Ready in " .. tiles[i].shown .. "s"),
    }, x, y, shown.display.size)
  end

  local hover = tooltip.hover({}, showTooltip)

  local function showPressed()
    for i, parts in ipairs(tiles) do
      local keybind = i <= count and parts.visible and current[i].keybind or nil
      showLit(parts, keybind == pressed and pressed or nil, shown.look.highlights.queued.rgb)
    end
  end

  function group.press(keybind)
    if keybind ~= pressed then
      pressed = keybind
      showPressed()
    end
  end

  function group.configure(record, colours)
    shown.display, all = record, colours
    return restyle()
  end

  local function grid(n)
    local display = shown.display
    return layout.grid(n, display.size, display.gap, display.perRow, display.grow, layout.BASE_TILES, group.least)
  end

  function group.conceal(room)
    group.inUse = room ~= nil
    set(layer, "hidden", true)
    if list ~= nil then
      list.hide()
    end
    if count > 0 then
      for _, parts in ipairs(tiles) do
        hideTile(parts)
      end
    end
    current = {}
    count = 0
    moving = 0
    queued = nil
    flash.forget(upkeeps, current, 0, "key")
    for sprite in pairs(group.shownBuffs) do
      group.shownBuffs[sprite] = nil
    end
    hover.clear()
    showPressed()
    local timers = shown.display.timers
    if timers.show == "bars" and room ~= nil then
      return updateList(NO_MODELS, timers)
    end
    local b = room and grid(room).bounds or NO_ROOM
    return hudparts.setBounds(group, b.x, b.y, b.w, b.h)
  end

  -- Builds tiles up to n, or as many as the client allows, and returns how many of the n there are.
  local function build(n)
    if refusedFor ~= n then
      refusedFor = nil
    end
    while #tiles < n and refusedFor == nil do
      local parts = tile(layer, edged, clipped, shown.look.globalSwipe)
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
      for _, built in ipairs({ parts.border or NO_MODELS, parts.light or NO_MODELS }) do
        for _, part in ipairs(built.all or NO_MODELS) do
          draw.drop(part)
        end
      end
      for _, over in ipairs(OVERLAYS) do
        if parts[over] ~= nil then
          draw.drop(parts[over])
        end
      end
    end
    tiles = {}
    hover.clear()
    hover = tooltip.hover({}, showTooltip)
    refusedFor = nil
  end

  -- Resolves the labels' styles for the display and look shown, building every tile again when their labels
  -- cannot take the edge the look needs, or hold copies they no longer need, and when the wipe was turned on or off.
  -- Returns whether bounds changed.
  function restyle()
    shown.styles, edged = resolve(shown.display, all, shown.look)
    if #tiles > 0 and (tiles[1].edged ~= edged or (tiles[1].swipe == nil) == (shown.look.globalSwipe ~= false)) then
      dropTiles()
      return group.update(current, shown.since, shown.global)
    end
    return false
  end

  -- Starts a tile's flash when its ability, the one it last showed, has just come off cooldown, where the group asks
  -- for flashes, or when its effect kept up, in state upkeep, nears its end or goes, where the look and the group do.
  local function flashTile(parts, model, upkeep)
    local due = flash.due(upkeeps, model.key, upkeep) and shown.look.endFlash and shown.display.warn
    if due or shown.display.readyFlash and model.ready and parts.cooling == model.key then
      flash.start(parts)
    elseif not model.ready and upkeep ~= "ending" then
      flash.stop(parts)
    end
    parts.cooling = not model.ready and model.key or nil
  end

  -- Shows the cooling abilities among models as timer bars by t, a src/timerbars record, centred on the icons' axis.
  -- Returns whether the bounds or origin moved.
  function updateList(models, t)
    for _, parts in ipairs(tiles) do
      if parts.visible then
        hideTile(parts)
      end
    end
    hover.clear()
    count, moving, queued = 0, 0, nil
    list = list or timerlist.create(group)
    local n = 0
    for i, model in ipairs(models) do
      if model.remaining ~= nil then
        n = n + 1
        local e = list.entry(n)
        e.art = art(model)
        e.icon, e.name, e.stacks, e.rank = e.art and e.art.icon or model.icon, model.name, model.count, i
        e.left, e.full, e.count = model.remaining, model.cooldown, true
      end
    end
    local s = barSettings
    local styles = shown.styles
    s.t, s.look, s.rgb, s.background = t, shown.look, timerbars.rgb(t.colour, "cooldown"), styles.background
    s.x, s.y, s.capacity, s.since = (grid(0).w - t.width) // 2, 0, math.max(1, #models), shown.since
    s.text.name, s.text.time, s.text.stacks = styles.name, styles.seconds, styles.count
    return list.show(n, s)
  end

  function group.update(models, since, global)
    group.inUse = true
    set(layer, "hidden", false)
    current = models
    shown.since, shown.global = since or 0, global
    local display, styles = shown.display, shown.styles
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
    local b = g.bounds
    local moved = hudparts.setBounds(group, b.x, b.y, b.w, b.h)
    moved = hudparts.setOrigin(group, g.originX, g.originY) or moved
    for i, parts in ipairs(tiles) do
      local model = i <= count and models[i] or nil
      if model == nil or not wanted(display.abilities, model) then
        hideTile(parts)
        -- A group that shows only ready tiles still flashes one as it appears.
        parts.cooling = model ~= nil and not model.ready and model.key or nil
      else
        parts.visible = true
        placeTile(parts, g.tiles[i].x, g.tiles[i].y, display.size)
        showTile(parts, model, shown, art(model))
        local upkeep = upkeepOf(model, display)
        flashTile(parts, model, upkeep)
        if model.buff ~= nil and display.buffStyle ~= "off" and styles.buff.on then
          shownBuffs[model.buff.sprite] = true
        elseif upkeep == "missing" and buffmatch.DEBUFFS[model.key] == nil and styles.buff.on then
          -- Marked missing here, the spirits' tracker is not needed in its row.
          shownBuffs[model.icon] = true
        end
        local isQueued = model.queued == true and queued == nil
        if isQueued then
          queued = i
        end
        showQueued(parts, isQueued and shown or nil)
        if model.remaining ~= nil or model.recharge ~= nil or isQueued or parts.lightOn or parts.flashLeft ~= nil then
          moving = moving + 1
        end
      end
    end
    flash.forget(upkeeps, models, count, "key")
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    showPressed()
    return moved
  end

  -- Forgets which abilities were cooling and which effects were ending, so the next update flashes none, as after a
  -- weapon swap.
  function group.settle()
    flash.forget(upkeeps, current, 0, "key")
    for _, parts in ipairs(tiles) do
      parts.cooling = nil
    end
  end

  -- Lets the next update ask again for tiles the client refused, as once another bar has made room.
  function group.retry()
    refusedFor = nil
  end

  function group.setLook(newLook)
    if newLook == shown.look then
      return false
    end
    shown.look = newLook
    restyle()
    if shown.display.timers.show == "bars" then
      updateList(current, shown.display.timers)
      return false
    end
    for i = 1, count do
      if tiles[i].visible then
        showTile(tiles[i], current[i], shown, art(current[i]))
      end
    end
    if queued ~= nil then
      showQueued(tiles[queued], shown)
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
    shown.clock = (shown.clock + (seconds or 0)) % LAP
    local lit = shown.clock // LIGHT_STEP ~= lightAt
    lightAt = shown.clock // LIGHT_STEP
    for i = 1, count do
      local parts = tiles[i]
      if parts.remaining ~= nil and showSeconds(parts, since) and hover.index == i then
        showTooltip(i)
      end
      if parts.recharge ~= nil then
        draw.width(parts.fill, rechargeWidth(parts, since))
      end
      if parts.lightOn and lit then
        placeLight(parts, shown.clock)
      end
      if parts.flashLeft ~= nil then
        flash.step(parts, seconds)
        local counting = parts.remaining ~= nil or parts.recharge ~= nil
        if parts.flashLeft == nil and not counting and i ~= queued and not parts.lightOn then
          moving = moving - 1
        end
      end
    end
    if queued ~= nil then
      showChase(tiles[queued], since)
    end
  end

  restyle()

  function group.destroy()
    hover.clear()
    draw.destroy(layer)
  end

  return group
end

return cooldowngroup

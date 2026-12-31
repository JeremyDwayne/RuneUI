-- The player, target and boss frames: a health bar with the name and value on it, a prayer bar under the player's, and
-- a trail after damage and phase marks on a boss's.
local unitframe = {}

local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local fillbar = require("src/ui/fillbar")
local healthmarks = require("src/elements/healthmarks")
local hudparts = require("src/elements/hudparts")
local id = require("src/data/gameids")
local labels = require("src/settings/labels")
local style = require("src/settings/style")
local textfit = require("src/lib/textfit")
local tileborder = require("src/settings/tileborder")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- The least height the prayer bar leaves the health bar, unless the frame is too short for that, where the prayer bar
-- takes a third.
local MIN_HEALTH = 12
-- Game frame: the 2 pixel window border the game draws round its action bars. The right side is the left one flipped.
local GAME_EDGE = 2
local GAME_SPRITES = {
  cornerTop = id.Sprite.RS3_HUD_WINDOW_COMPACT_CORNER_TOP,
  side = id.Sprite.RS3_HUD_WINDOW_COMPACT_SIDE_TILE,
  cornerBottom = id.Sprite.RS3_HUD_WINDOW_COMPACT_CORNER_BOTTOM,
  top = id.Sprite.RS3_HUD_WINDOW_COMPACT_TOP_TILE,
  bottom = id.Sprite.RS3_HUD_WINDOW_COMPACT_BOTTOM_TILE,
}

-- The eight sprites of a Game frame on layer, hidden. place(w, h) fits them to a w by h box.
local function gameFrame(layer)
  local parts = {}
  local function part(sprite, flipped, tiling)
    local c = draw.new(ui.Sprite, layer)
    set(c, "sprite", sprite)
    set(c, "isTiling", tiling)
    set(c, "isFlippedHorizontally", flipped)
    set(c, "hidden", true)
    parts[#parts + 1] = c
    return c
  end
  local S = GAME_SPRITES
  local topLeft = part(S.cornerTop, false, false)
  local topRight = part(S.cornerTop, true, false)
  local bottomLeft = part(S.cornerBottom, false, false)
  local bottomRight = part(S.cornerBottom, true, false)
  local top = part(S.top, false, true)
  local bottom = part(S.bottom, false, true)
  local left = part(S.side, false, true)
  local right = part(S.side, true, true)
  local frame = { parts = parts }

  function frame.place(w, h)
    local e = draw.px(layer, GAME_EDGE)
    for c, box in pairs({
      [topLeft] = { 0, 0, e, e },
      [topRight] = { w - e, 0, e, e },
      [bottomLeft] = { 0, h - e, e, e },
      [bottomRight] = { w - e, h - e, e, e },
      [top] = { e, 0, w - 2 * e, e },
      [bottom] = { e, h - e, w - 2 * e, e },
      [left] = { 0, e, e, h - 2 * e },
      [right] = { w - e, e, e, h - 2 * e },
    }) do
      pos(c, box[1], box[2])
      draw.size(c, box[3], box[4])
    end
  end

  return frame
end
-- The least width of the value label at the right of a unit frame, what the name leaves free besides, and how far both
-- sit in from the frame's sides.
local VALUE_WIDTH = 95
local VALUE_GAP = 15
local LABEL_PAD = 6
-- What the height of a label's box has over its points.
local TEXT_PAD = 4
local NO_MODEL = {}
-- What trails a boss's health after damage, the game's red as dark as it draws that.
local TRAIL = 0x8e1b12

-- The labels of a frame for kind on layer: the name and the value on healthBar, and with one the prayer on prayerBar.
-- Each has its saved setting's id, its bar, its text role and its box at the HUD's size; see labels.place.
local function labelParts(layer, kind, healthBar, prayerBar)
  local function part(name, align, bar, role, w, padY)
    return {
      label = draw.edgedText(layer, FONTS[role], ui.AlignMode[align], 0, 0, 0, 0),
      id = kind .. name,
      bar = bar,
      role = role,
      spot = { w = w, padX = LABEL_PAD, padY = padY },
    }
  end
  return {
    part("Name", "TOPLEFT", healthBar, "body", 0, 1),
    part("Value", "BOTTOMRIGHT", healthBar, "body", VALUE_WIDTH, 1),
    prayerBar and part("Prayer", "CENTRE", prayerBar, "small", VALUE_WIDTH, 0) or nil,
  }
end

-- A unit frame for kind, "player", "target" or "boss": a health bar with the name and value on it, the player's over a
-- prayer bar with a label of its own. A boss's takes its colours from its model and not the look. What a look's frames
-- holds for kind says its size, its border, a src/settings/tileborder or "game" for the game's window border, its bars'
-- texture and whether they empty from the left. Its value is the value label's least width, VALUE_WIDTH when nil.
local function unitFrame(root, kind)
  local hasPrayer, isBoss = kind == "player", kind == "boss"
  -- The labels go on layer, and the bars under them on a layer of their own.
  local layer = draw.new(ui.Layer, root)
  local body = draw.new(ui.Layer, layer)
  local border = boxborder.create(body)
  local track = rect(body, COLOURS.healthTrack, 1, 1, 0, 0)
  local trail = isBoss and fillbar.create(body, TRAIL, COLOURS.healthTrack, 1, 1, 0, 0) or nil
  local health = fillbar.create(body, style.FRAME_COLOURS[kind], COLOURS.healthTrack, 1, 1, 0, 0)
  local prayerTrack = hasPrayer and rect(body, COLOURS.healthTrack, 1, 0, 0, 0)
  local prayer = hasPrayer and fillbar.create(body, style.FRAME_COLOURS.prayer, COLOURS.healthTrack, 1, 0, 0, 0)
  local marks = isBoss and healthmarks.create(body) or nil
  border.cover()
  local game = gameFrame(body)
  -- The bars labels sit on, each with its top, height, the fill shown and whether that wants Auto's dark text. The
  -- health bar's last two are hudparts.colourHealth's, for the last model's fill, goal.
  local healthBar = { y = 0, h = 0, bright = false, clear = isBoss }
  local prayerBar = { y = 0, h = 0, bright = false }
  -- The title bar of the frame's outer border, for the name to sit on, and the look's title for it, nil without one.
  local titleBar, title = { y = 0, h = 0 }, nil
  local parts = labelParts(layer, kind, healthBar, hasPrayer and prayerBar)
  local namePart, valuePart, prayerPart = table.unpack(parts)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  -- How far in from the frame's sides its bars are.
  local edge = 1
  local frame = { layer = layer, bounds = bounds, origin = { x = 0, y = 0 } }
  -- The look shown, and the width frame.fit gave, or nil for the look's.
  local shown, fitted = nil, nil
  -- Whether the frame last showed a model, and that model's id.
  local live = false
  local shownID = nil
  -- The model whose value the labels last made room for, or NO_MODEL since the look changed.
  local fittedID = NO_MODEL

  -- Gives the value label room for text in look, as the client would wrap it at a space, and w at least, or none while
  -- it is off, and the name what that leaves of the frame. Returns whether that moved either.
  local function share(look, text, w)
    if not look.labels[valuePart.id].on then
      w = 0
    elseif text:find(" ", 1, true) then
      local points = labels.points(look.labels[valuePart.id], look, valuePart.role)
      w = math.max(w, textfit.numberWidth(text, points, look.family) + 1)
    end
    local nameW = math.max(0, bounds.w - (title and 0 or w) - VALUE_GAP)
    local moved = namePart.spot.w ~= nameW or valuePart.spot.w ~= w
    namePart.spot.w, valuePart.spot.w = nameW, w
    return moved
  end

  local function resize(w, h, prayerHeight, own, margin)
    local _
    _, _, w, h = draw.snap(layer, 0, 0, w, h)
    -- The game's border is drawn over a black line.
    edge = border.place(0, 0, w, h, own == "game" and tileborder.HUD.square or own)
    local inner, room = w - 2 * edge, h - 2 * edge
    -- A line a pixel thick parts the two bars.
    local line = draw.px(layer, 1)
    local most = math.max(room - line - MIN_HEALTH, (room - line) / 3)
    prayerBar.h = hasPrayer and draw.trim(layer, math.min(prayerHeight, most)) or 0
    healthBar.y, healthBar.h = edge, hasPrayer and room - prayerBar.h - line or room
    prayerBar.y = edge + healthBar.h + line
    hudparts.frame(layer, body, w, h, margin)
    pos(track, edge, edge)
    draw.size(track, inner, healthBar.h)
    health.setBox(edge, edge, inner, healthBar.h)
    if isBoss then
      trail.setBox(edge, edge, inner, healthBar.h)
      marks.setBox(edge, edge, inner, healthBar.h)
    end
    game.place(w, h)
    if hasPrayer then
      pos(prayerTrack, edge, prayerBar.y)
      draw.size(prayerTrack, inner, prayerBar.h)
      prayer.setBox(edge, prayerBar.y, inner, prayerBar.h)
    end
  end

  -- Places each label where its setting says on its bar, in its font, and notes where it ends, its middle when its text
  -- is centred and its start when its text is at the left. A bar shorter than its text gives it a box as tall as the
  -- text, up from the frame's foot, or over the middle of the title bar.
  local function placeLabels()
    for _, part in ipairs(parts) do
      local onTitle = part == namePart and title or nil
      local text = hudparts.resolve(shown.labels[part.id], shown, part.role, onTitle and onTitle.family)
      text.rgb = text.rgb or onTitle and onTitle.rgb
      part.style = text
      part.spot.h = text.points + TEXT_PAD
      local h = math.max(part.bar.h, part.spot.h)
      local y = onTitle and -hudparts.onTitle(onTitle, h) or math.min(part.bar.y, bounds.h - 1 - h)
      local margin = frame.origin.x
      local x, w, column = hudparts.placeLabel(part.label, text.setting, part.spot, margin, margin + y, bounds.w, h)
      x = x - margin
      part.w, part.right = w, x + w
      part.centre = column == 1 and x + w / 2 or nil
      part.left = column == 0 and x or nil
      set(part.label, "hidden", not text.on or w <= 0)
    end
  end

  -- Styles the labels, one with no colour of its own dark over a bright part of its bar.
  local function styleLabels()
    for _, part in ipairs(parts) do
      local on, text = part.bar, part.style
      local dark = false
      if text.rgb == nil and (on.bright or on.open) then
        local w = textfit.width(part.text or "", text.points)
        local right = part.centre and part.centre + w / 2 or part.right
        local left = part.left or right - w
        local inner = bounds.w - 2 * edge
        local from, to = (left - edge) / inner, (right - edge) / inner
        if shown.frames[kind].reversed then
          from, to = 1 - to, 1 - from
        end
        dark = hudparts.darkText(on, on.fill, from, to)
      end
      hudparts.styleFont(part.label, text.font, shown, dark, text.rgb)
    end
  end

  -- Colours the health bar for the last model, once as it changes and not as the bar eases to it.
  local function colourHealth()
    local left, missing
    if isBoss then
      left = healthBar.colour or style.FRAME_COLOURS.boss
      missing = healthBar.missing or COLOURS.healthTrack
    else
      left, missing = style.healthRgb(shown[kind], shown.health[kind], healthBar.goal)
    end
    hudparts.colourHealth(healthBar, health, track, left, missing, shown.auto)
  end

  -- Moves the health to fill, at once for jump. One with a trail drops at once, for that to ease down after it.
  local function moveHealth(fill, jump, trails)
    local dropped = trails and fill ~= nil and healthBar.fill ~= nil and fill < healthBar.fill
    if jump or dropped or healthBar.fill == nil or fill == nil then
      healthBar.fill = fill
      health.setFill(fill)
    else
      health.easeTo(fill)
    end
    if isBoss then
      trail[jump and "setFill" or "easeTo"](trails and fill or nil)
      marks.update(healthBar.marks, healthBar.left, shown.frames[kind].reversed)
    end
    healthBar.goal = fill
  end

  local function showText(part, content)
    part.text = content
    set(part.label, "content", content)
  end

  -- Shows whole as the name, cut where a word of it is wider than its room, as the client wraps text only at a space.
  local function showName(whole)
    if whole == namePart.whole and namePart.w == namePart.cutTo then
      return
    end
    namePart.whole, namePart.cutTo = whole, namePart.w
    local text = whole
    for word in (whole or ""):gmatch("%S+") do
      if textfit.cut(word, namePart.w, namePart.style.points) ~= word then
        text = textfit.cut(whole, namePart.w, namePart.style.points)
      end
    end
    showText(namePart, text)
  end

  -- Makes room for text as the value of the model whose id this is, never less than for its last. Returns the width the
  -- name has left. update runs it, and a caller first to cut the name to fit.
  function frame.makeRoom(modelID, text)
    local least = modelID == fittedID and valuePart.spot.w or shown.frames[kind].value or VALUE_WIDTH
    fittedID = modelID
    if share(shown, text, least) then
      placeLabels()
    end
    return namePart.spot.w
  end

  -- Shows a src/track/frames model, or a boss's src/track/bossmodel bar. The bars ease to its fills, or jump to them
  -- when the frame was hidden or model.id is new.
  function frame.update(model)
    set(layer, "hidden", model.hidden)
    local jump = not live or model.id ~= shownID
    live, shownID = not model.hidden, model.id
    if model.hidden then
      return
    end
    healthBar.colour, healthBar.missing, healthBar.marks = model.colour, model.missing, model.marks
    healthBar.left = model.left
    moveHealth(model.fill, jump, model.trails)
    colourHealth()
    frame.makeRoom(model.id, model.valueText)
    showName(model.name)
    showText(valuePart, model.valueText)
    if hasPrayer then
      set(prayerTrack, "hidden", model.prayerText == nil)
      showText(prayerPart, model.prayerText or "")
      if jump or prayerBar.fill == nil or model.prayerFill == nil then
        prayerBar.fill = model.prayerFill
        prayer.setFill(model.prayerFill)
      else
        prayer.easeTo(model.prayerFill)
      end
    end
    styleLabels()
  end

  -- Moves the bars on by seconds, doing nothing while they are still.
  function frame.ease(seconds)
    if not live then
      return
    end
    local now = health.step(seconds)
    if isBoss then
      trail.step(seconds)
    end
    local prayerNow = hasPrayer and prayer.step(seconds) or nil
    if now ~= nil or prayerNow ~= nil then
      healthBar.fill = now or healthBar.fill
      prayerBar.fill = prayerNow or prayerBar.fill
      styleLabels()
    end
  end

  function frame.width()
    return fitted or shown.frames[kind].width
  end

  -- Sizes and styles the frame for look. Returns whether its bounds or origin changed.
  local function apply(look)
    shown = look
    local size, width = look.frames[kind], frame.width()
    local moved = hudparts.setBounds(frame, 0, 0, width, size.height)
    local own = {}
    for i, part in ipairs(parts) do
      own[i] = look.labels[part.id]
    end
    title = hudparts.titleOf(look, kind, namePart.id)
    namePart.bar = title and titleBar or healthBar
    if title then
      titleBar.y, titleBar.h = -title.up, title.h
    end
    local name = title and hudparts.resolve(look.labels[namePart.id], look, namePart.role, title.family)
    local margin = hudparts.margin(layer, own, name and hudparts.onTitle(title, name.points + TEXT_PAD))
    moved = hudparts.setOrigin(frame, margin, margin) or moved
    resize(width, size.height, size.prayer, size.border, margin)
    share(look, valuePart.text or "", size.value or VALUE_WIDTH)
    fittedID = NO_MODEL
    health.setTexture(size.texture, size.textureStrength)
    colourHealth()
    health.setShading(look.shading)
    health.setReversed(size.reversed == true)
    if isBoss then
      trail.setReversed(size.reversed == true)
      marks.update(healthBar.marks, healthBar.left, size.reversed)
    end
    if hasPrayer then
      prayer.setTexture(size.texture, size.textureStrength)
      prayerBar.bright = look.auto and colour.dark(prayer.tone(look.prayer))
      prayer.setColour(look.prayer)
      prayer.setShading(look.shading)
      prayer.setReversed(size.reversed == true)
    end
    draw.hideAll(game.parts, size.border ~= "game")
    placeLabels()
    -- The text size may have changed with the look, and with it what fits.
    namePart.cutTo = nil
    showName(namePart.whole)
    styleLabels()
    return moved
  end

  -- Takes a src/settings/style look, returning at once for the one it shows. Returns whether its bounds or origin
  -- changed.
  function frame.setLook(look)
    return look ~= shown and apply(look)
  end

  -- Draws the frame w wide, or for nil as wide as its look says.
  function frame.fit(w)
    if w ~= fitted then
      fitted = w
      apply(shown)
    end
  end

  frame.setLook(DEFAULT_LOOK)
  return frame
end

-- The player's frame: health with name and "13.1K | 78%", prayer below with a label that starts off.
function unitframe.player(root)
  return unitFrame(root, "player")
end

-- The target's frame: health with name and "6,800 | 58%".
function unitframe.target(root)
  return unitFrame(root, "target")
end

-- One of a boss's bars: its health with name and "1.2M | 58%", phase marks, and a trail where damage took some.
function unitframe.boss(root)
  return unitFrame(root, "boss")
end

return unitframe

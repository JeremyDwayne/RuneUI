-- The player and target frames: a health bar with the name and value on it, and a prayer bar under the player's.
local unitframe = {}

local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- The least height the prayer bar leaves the health bar.
local MIN_HEALTH = 12
-- Game frame: the 2px window border the game draws round its action bars. The right side is the left one flipped.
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
  local e = GAME_EDGE
  local frame = { parts = parts }

  function frame.place(w, h)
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
-- The value label's width at the right of a unit frame, the space the name leaves for it, and how far both sit in
-- from the frame's sides.
local VALUE_WIDTH = 95
local VALUE_SPACE = 110
local LABEL_PAD = 6

-- A unit frame for kind, "player" or "target", at that kind's size in look.frames: a black border, the game's window
-- border over it or none as look.border picks, a health bar in the look's colour for kind, with the name and value
-- where the look's labels put them, left and right by default, and with power a prayer bar along the bottom inside the
-- same box, with its own label. Auto text goes dark over a bright fill once the fill reaches the label's right end,
-- unless the label has its own colour.
-- update(model) sets the bars easing to the model's fills, or jumps to them when the frame was hidden or shows
-- another model.id, and ease(seconds) moves them on, doing nothing while they are still.
local function unitFrame(root, kind, power)
  local layer = draw.new(ui.Layer, root)
  local border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  local track = rect(layer, COLOURS.healthTrack, 1, 1, 0, 0)
  local health = draw.bar(layer, style.FRAME_COLOURS[kind], COLOURS.healthTrack, 1, 1, 0, 0)
  local prayerTrack = power and rect(layer, COLOURS.healthTrack, 1, 0, 0, 0)
  local prayer = power and draw.bar(layer, style.FRAME_COLOURS.prayer, COLOURS.healthTrack, 1, 0, 0, 0)
  local game = gameFrame(layer)
  local name = draw.edgedText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local value = draw.edgedText(layer, FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  -- The bars labels sit on, each with its top, height, the fill shown and whether that wants Auto's dark text.
  local healthBar = { y = 1, h = 0, bright = false }
  local prayerBar = { y = 0, h = 0, bright = false }
  -- Each label with its saved setting's id, its bar, its text role and its box at the HUD's size; see labels.place.
  local parts = {
    { label = name, id = kind .. "Name", bar = healthBar, role = "body", spot = { w = 0, padX = LABEL_PAD, padY = 1 } },
    {
      label = value,
      id = kind .. "Value",
      bar = healthBar,
      role = "body",
      spot = { w = VALUE_WIDTH, padX = LABEL_PAD, padY = 1 },
    },
  }
  local prayerPart = nil
  if power then
    prayerPart = {
      label = draw.edgedText(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0),
      id = kind .. "Prayer",
      bar = prayerBar,
      role = "small",
      spot = { w = VALUE_WIDTH, padX = LABEL_PAD, padY = 0 },
    }
    parts[3] = prayerPart
  end
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local frame = { layer = layer, bounds = bounds }
  -- The look shown.
  local shown = nil
  -- Whether the frame last showed a model, and that model's id.
  local live = false
  local shownID = nil

  local function resize(w, h, prayerHeight)
    local inner = w - 2
    prayerBar.h = power and math.min(prayerHeight, h - 3 - MIN_HEALTH) or 0
    healthBar.h = power and h - prayerBar.h - 3 or h - 2
    prayerBar.y = healthBar.h + 2
    frame.width = w
    frame.height = h
    bounds.w = w
    bounds.h = h
    draw.size(layer, w, h)
    draw.size(border, w, h)
    draw.size(track, inner, healthBar.h)
    health.setBox(1, 1, inner, healthBar.h)
    parts[1].spot.w = w - VALUE_SPACE
    game.place(w, h)
    if power then
      pos(prayerTrack, 1, prayerBar.y)
      draw.size(prayerTrack, inner, prayerBar.h)
      prayer.setBox(1, prayerBar.y, inner, prayerBar.h)
    end
  end

  -- Places each label where its setting says on its bar, in its font, and notes where it ends, or its middle when its
  -- text is centred. A bar shorter than its text gives it a box as tall as the text, up from the frame's foot.
  local function placeLabels()
    for _, part in ipairs(parts) do
      local setting = shown.labels[part.id]
      part.points = labels.points(setting, shown, part.role)
      part.spot.h = part.points + 4
      local h = math.max(part.bar.h, part.spot.h)
      local y = math.min(part.bar.y, frame.height - 1 - h)
      local x, _, w, _, column = hudparts.placeLabel(part.label, setting, part.spot, 0, y, frame.width, h)
      part.right = x + w
      part.centre = column == 1 and x + w / 2 or nil
      part.font = labels.font(setting, shown, part.role)
      part.rgb = labels.rgb(setting.colour)
      set(part.label, "hidden", not setting.on)
    end
  end

  local function styleLabels()
    for _, part in ipairs(parts) do
      local on = part.bar
      local dark = false
      if part.rgb == nil and on.bright and on.fill ~= nil then
        local right = part.centre and part.centre + labels.width(part.text or "", part.points) / 2 or part.right
        dark = on.fill >= (right - 1) / (frame.width - 2)
      end
      hudparts.styleFont(part.label, part.font, shown, dark, part.rgb)
    end
  end

  local function showText(part, content)
    part.text = content
    set(part.label, "content", content)
  end

  function frame.update(model)
    set(layer, "hidden", model.hidden)
    local jump = not live or model.id ~= shownID
    live, shownID = not model.hidden, model.id
    if model.hidden then
      return
    end
    if jump or healthBar.fill == nil or model.fill == nil then
      healthBar.fill = model.fill
      health.setFill(model.fill)
    else
      health.easeTo(model.fill)
    end
    showText(parts[1], model.name)
    showText(parts[2], model.valueText)
    if power then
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

  function frame.ease(seconds)
    if not live then
      return
    end
    local now = health.step(seconds)
    local prayerNow = power and prayer.step(seconds) or nil
    if now ~= nil or prayerNow ~= nil then
      healthBar.fill = now or healthBar.fill
      prayerBar.fill = prayerNow or prayerBar.fill
      styleLabels()
    end
  end

  -- Restyles the frame for a src/style look, returning at once for the look it shows. Returns whether its
  -- bounds changed.
  function frame.setLook(look)
    if look == shown then
      return false
    end
    shown = look
    local size = look.frames[kind]
    local moved = frame.width ~= size.width or frame.height ~= size.height
    if moved or frame.prayer ~= size.prayer then
      frame.prayer = size.prayer
      resize(size.width, size.height, size.prayer)
    end
    local rgb = look[kind]
    healthBar.bright = look.auto and style.dark(rgb)
    health.setColour(rgb)
    health.setTexture(look.texture)
    if power then
      prayerBar.bright = look.auto and style.dark(look.prayer)
      prayer.setColour(look.prayer)
      prayer.setTexture(look.texture)
    end
    set(border, "hidden", look.border == "none")
    draw.hideAll(game.parts, look.border ~= "game")
    placeLabels()
    styleLabels()
    return moved
  end

  frame.setLook(DEFAULT_LOOK)
  return frame
end

-- The player's frame: health with name and "13.1K | 78%", prayer below with a label that starts off.
function unitframe.player(root)
  return unitFrame(root, "player", true)
end

-- The target's frame: health with name and "6,800 | 58%".
function unitframe.target(root)
  return unitFrame(root, "target", false)
end

return unitframe

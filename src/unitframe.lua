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
local POWER_HEIGHT = 6
-- Game frame: the 2px window border the game draws round its action bars, from RS3_HUD_WINDOW_COMPACT_CORNER_TOP,
-- _TOP_TILE, _SIDE_TILE, _CORNER_BOTTOM and _BOTTOM_TILE. The right side is the left one flipped.
local GAME_EDGE = 2
local GAME_SPRITES = { cornerTop = 32990, side = 32991, cornerBottom = 32992, top = 32993, bottom = 32994 }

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

-- A unit frame of look.frameWidth by look.frameHeight: a black border, the game's window border over it or none as
-- look.border picks, a health bar in the look's colour for
-- kind, "player" or "target", with the name and value where the look's labels put them, left and right by default,
-- and with power a 6px prayer bar along the bottom. Both frames share one box height, whether or not a power bar
-- shows in it. Auto text goes dark over a bright fill once the fill reaches the label's right end, unless the label
-- has its own colour.
-- update(model) sets the bars easing to the model's fills, or jumps to them when the frame was hidden or shows
-- another model.id, and ease(seconds) moves them on, doing nothing while they are still.
local function unitFrame(root, kind, power)
  local layer = draw.new(ui.Layer, root)
  local border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  local track = rect(layer, COLOURS.healthTrack, 1, 1, 0, 0)
  local health = draw.bar(layer, style.FRAME_COLOURS[kind], COLOURS.healthTrack, 1, 1, 0, 0)
  local prayerTrack = power and rect(layer, COLOURS.healthTrack, 1, 0, 0, POWER_HEIGHT)
  local prayer = power and draw.bar(layer, COLOURS.prayer, COLOURS.healthTrack, 1, 0, 0, POWER_HEIGHT)
  local game = gameFrame(layer)
  local name = draw.edgedText(layer, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  local value = draw.edgedText(layer, FONTS.body, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  -- Each label with its saved setting's id and its box at the HUD's size; see labels.place.
  local parts = {
    { label = name, id = kind .. "Name", spot = { w = 0, padX = LABEL_PAD, padY = 1 } },
    { label = value, id = kind .. "Value", spot = { w = VALUE_WIDTH, padX = LABEL_PAD, padY = 1 } },
  }
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local frame = { layer = layer, bounds = bounds }
  -- The look shown, whether its fill wants Auto's dark text, the fill shown and the health bar's height.
  local shown = nil
  local bright = false
  local fill = nil
  local healthHeight = 0
  -- Whether the frame last showed a model, and that model's id.
  local live = false
  local shownID = nil

  local function resize(w, h)
    local inner = w - 2
    healthHeight = power and h - POWER_HEIGHT - 3 or h - 2
    frame.width = w
    frame.height = h
    bounds.w = w
    bounds.h = h
    draw.size(layer, w, h)
    draw.size(border, w, h)
    draw.size(track, inner, healthHeight)
    health.setBox(1, 1, inner, healthHeight)
    parts[1].spot.w = w - VALUE_SPACE
    game.place(w, h)
    if power then
      pos(prayerTrack, 1, healthHeight + 2)
      draw.width(prayerTrack, inner)
      prayer.setBox(1, healthHeight + 2, inner, POWER_HEIGHT)
    end
  end

  -- Places each label where its setting says on the health bar, in its font, and notes the fill at which it sits
  -- wholly on the fill.
  local function placeLabels()
    for _, part in ipairs(parts) do
      local setting = shown.labels[part.id]
      local points = labels.points(setting, shown, "body")
      part.spot.h = points + 4
      local x, _, w = hudparts.placeLabel(part.label, setting, part.spot, 0, 1, frame.width, healthHeight)
      part.at = (x + w - 1) / (frame.width - 2)
      part.font = labels.font(setting, shown, "body")
      part.rgb = labels.rgb(setting.colour)
      set(part.label, "hidden", not setting.on)
    end
  end

  local function styleLabels()
    for _, part in ipairs(parts) do
      local dark = part.rgb == nil and bright and fill ~= nil and fill >= part.at
      hudparts.styleFont(part.label, part.font, shown, dark, part.rgb)
    end
  end

  function frame.update(model)
    set(layer, "hidden", model.hidden)
    local jump = not live or model.id ~= shownID
    live, shownID = not model.hidden, model.id
    if model.hidden then
      return
    end
    if jump or fill == nil or model.fill == nil then
      fill = model.fill
      health.setFill(fill)
    else
      health.easeTo(model.fill)
    end
    set(name, "content", model.name)
    set(value, "content", model.valueText)
    styleLabels()
    if power then
      set(prayerTrack, "hidden", model.prayerText == nil)
      if jump then
        prayer.setFill(model.prayerFill)
      else
        prayer.easeTo(model.prayerFill)
      end
    end
  end

  function frame.ease(seconds)
    if not live then
      return
    end
    local now = health.step(seconds)
    if now ~= nil then
      fill = now
      styleLabels()
    end
    if power then
      prayer.step(seconds)
    end
  end

  -- Restyles the frame for a src/style look, returning at once for the look it shows. Returns whether its
  -- bounds changed.
  function frame.setLook(look)
    if look == shown then
      return false
    end
    shown = look
    local moved = frame.width ~= look.frameWidth or frame.height ~= look.frameHeight
    if moved then
      resize(look.frameWidth, look.frameHeight)
    end
    local rgb = look[kind]
    bright = look.auto and style.dark(rgb)
    health.setColour(rgb)
    health.setTexture(look.texture)
    if power then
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

-- The player's frame: health with name and "13.1K | 78%", prayer below.
function unitframe.player(root)
  return unitFrame(root, "player", true)
end

-- The target's frame: health with name and "6,800 | 58%", the same box height as the player frame.
function unitframe.target(root)
  return unitFrame(root, "target", false)
end

return unitframe

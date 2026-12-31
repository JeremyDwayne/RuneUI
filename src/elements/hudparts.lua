-- Pieces the HUD elements share: the look an element shows until it is given one, text styling for a look, placing a
-- label as its settings say, how a row of blocks divides its width, and the faint bar marks the adrenaline bar and
-- cast bar draw.
local hudparts = {}

local colours = require("src/lib/colour")
local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local labels = require("src/settings/labels")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local textfit = require("src/lib/textfit")
local set = draw.set
local rect = draw.rect
local COLOURS = draw.COLOURS

-- Screen position, in the client's pixels, of a point inside a layer of the HUD's.
function hudparts.screenPos(layer, x, y)
  return layer.x + draw.pixels(layer, x), layer.y + draw.pixels(layer, y)
end

-- The screen box, in the client's pixels, of a box inside a layer of the HUD's, as { x, y, w, h }: into, filled again,
-- when given.
function hudparts.screenBox(layer, x, y, w, h, into)
  into = into or {}
  into.x, into.y = hudparts.screenPos(layer, x, y)
  local right, foot = hudparts.screenPos(layer, x + w, y + h)
  into.w, into.h = right - into.x, foot - into.y
  return into
end

local function setSprite(c, image)
  c.sprite = image
end

-- Shows image, a resource of the plugin's, on the ui.Sprite c. Returns whether the client took it as a sprite.
function hudparts.showImage(c, image)
  return (pcall(setSprite, c, image))
end

-- Draws RuneUI's logo on layer, size wide in the middle of a tile box wide at 0, 0: image, the plugin's icon resource,
-- or a gold R where there is none or the client refuses it as a sprite. Returns the part and its x and y.
function hudparts.logo(layer, image, box, size)
  if image ~= nil then
    local inset = (box - size) // 2
    local sprite = draw.new(ui.Sprite, layer)
    draw.pos(sprite, inset, inset)
    draw.size(sprite, size, size)
    if hudparts.showImage(sprite, image) then
      return sprite, inset
    end
    draw.destroy(sprite)
  end
  local letter = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, box, box)
  set(letter, "content", "R")
  set(letter, "rgb", COLOURS.gold)
  return letter, 0
end

-- Sets element's bounds, the box its shown parts take up from its place, and first, the box of the first of them where
-- its anchor places that and not the whole, else nil. Returns whether they changed, which has what is anchored to the
-- element placed again.
function hudparts.setBounds(element, x, y, w, h, first)
  local b = element.bounds
  local was = b.first
  local moved = b.x ~= x or b.y ~= y or b.w ~= w or b.h ~= h
  if was ~= nil and first ~= nil then
    moved = moved or was.x ~= first.x or was.y ~= first.y or was.w ~= first.w or was.h ~= first.h
  else
    moved = moved or was ~= first
  end
  b.x, b.y, b.w, b.h, b.first = x, y, w, h, nil
  if first ~= nil then
    -- Its own, as first can be another element's bounds, which change in place.
    was = was or {}
    was.x, was.y, was.w, was.h = first.x, first.y, first.w, first.h
    b.first = was
  end
  return moved
end

-- Sets element's origin, the point in its layer that its place is, and returns as setBounds does.
function hudparts.setOrigin(element, x, y)
  local o = element.origin
  local moved = o.x ~= x or o.y ~= y
  o.x, o.y = x, y
  return moved
end

-- The look an element shows until it is given one.
hudparts.DEFAULT_LOOK = style.look(savedappearance.defaults(), nil)

-- The title bar in look for part, one of its outers, that its label called labelID goes on, a
-- src/settings/outerborder's, or nil. A label the player moved from where it starts stays there.
function hudparts.titleOf(look, part, labelID)
  local now, first = look.labels[labelID], hudparts.DEFAULT_LOOK.labels[labelID]
  local moved = now.place ~= first.place or (now.outside == true) ~= (first.outside == true)
  return not moved and look.outers[part].title or nil
end

-- Writes the font name font, a text colour and look's edge to a draw.edgedText label, or to a draw.text one, which
-- takes a shadow for an outline its font does not have. dark draws Auto's dark text with a light edge and no shadow;
-- rgb overrides the look's text colour. Every write skips an unchanged value.
function hudparts.styleFont(label, font, look, dark, rgb, outlined)
  outlined = outlined or look.outline
  local native = outlined and not dark and draw.outlineFont(label, font)
  set(label, "font", id.Font[native or font])
  local colour = rgb or look.text
  if dark then
    colour = colours.DARK_TEXT
  end
  set(label, "rgb", colour)
  local edgeless = outlined and not native and not draw.takesEdge(label)
  set(label, "isShadowed", (look.shadow or edgeless) and not dark)
  local edge = nil
  if outlined and not native then
    edge = dark and style.LIGHT_EDGE or style.DARK_EDGE
  end
  draw.setEdge(label, edge)
end

-- How a label draws by its src/settings/labels setting in look, a src/settings/style look, with a size that follows
-- role until the setting has its own: { on, setting, place, outside, points, font, rgb }, rgb being nil for the look's
-- text colour. family is the font family it takes, the look's when nil.
function hudparts.resolve(setting, look, role, family)
  return {
    on = setting.on,
    setting = setting,
    place = setting.place,
    outside = setting.outside == true,
    points = labels.points(setting, look, role),
    font = labels.font(setting, look, role, family),
    rgb = labels.rgb(setting.colour),
  }
end

-- resolve for a time drawn large on a size pixel icon, with its fonts as labels.timeFonts gives them.
function hudparts.resolveTime(setting, look, size)
  local text = hudparts.resolve(setting, look, "small")
  text.points = labels.timePoints(setting, look, size)
  text.fonts = labels.timeFonts(setting, look, size)
  return text
end

-- The space a name cut to fit keeps from the next icon's.
local NAME_GAP = 4
-- The size in pixels of the client's smallest font.
local SMALLEST = 9

-- What a name outside its icon reads in text, hudparts.resolve's, at the scale of layer: above or below it as much as
-- fits beside the name of the next icon, step on, unless it is set to show in full. Anywhere else, or with step nil for
-- no icon beside it, all of it.
function hudparts.outsideName(layer, text, name, step)
  if step == nil or text.setting.full or not labels.aligns(text.setting) then
    return name
  end
  -- A font that lacks the size asked for draws at one it has, and none draws smaller than the client's smallest.
  local points = math.max(style.SIZED[text.font].size, draw.px(layer, SMALLEST))
  return (textfit.cutIn(text.font, name, step - NAME_GAP, points):gsub("%s+$", ""))
end

-- units on layer up to the next whole pixel, for room at the left of or over what has to stay where it is.
function hudparts.whole(layer, units)
  return -draw.trim(layer, -units)
end

-- The margin layer needs round an icon or a bar on it for the labels of settings, src/settings/labels ones, nudged past
-- that, as a layer clips what it holds, and for spill, nil for 0, how far they reach past it unnudged.
function hudparts.margin(layer, settings, spill)
  return hudparts.whole(layer, labels.reach(settings) + (spill or 0))
end

-- How far over what a border holds a text tall high starts on title, one of src/settings/outerborder's, and how tall
-- its box is: the title bar's, or its own over the middle of that.
function hudparts.onTitle(title, tall)
  local h = math.max(title.h, tall)
  return title.up + (h - title.h) // 2, h
end

-- How far text, a hudparts.resolve drawn tall high, reaches past an icon that has room for it inside its border.
function hudparts.spill(text, tall, room)
  return text.on and not text.outside and math.max(0, tall - room) or 0
end

-- Sizes body, a layer on layer, w by h, and layer to have margin on every side of it.
function hudparts.frame(layer, body, w, h, margin)
  draw.size(layer, w + 2 * margin, h + 2 * margin)
  draw.pos(body, margin, margin)
  draw.size(body, w, h)
end

-- Moves, sizes and aligns label where its src/settings/labels setting puts it in the box bx, by, bw, bh, as
-- labels.place does with spot and no growth: its text aligns to its place's column. Every write skips an unchanged
-- value. Returns the label's x, width and column.
function hudparts.placeLabel(label, setting, spot, bx, by, bw, bh)
  local x, y, w, h, column = labels.place(setting, spot, bx, by, bw, bh, 0)
  draw.pos(label, x, y)
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  return x, w, column
end

-- Colours bar, a src/ui/fillbar of health over track, in left with the health missing in missing, and keeps on parts
-- whether Auto wants dark text over the health left, bright, over the missing health, open, and across the two, across.
-- auto says whether the text is Auto's. Nothing is written for the colours it shows. A bar with parts.clear leaves its
-- empty part see-through, for what is under it to show.
function hudparts.colourHealth(parts, bar, track, left, missing, auto)
  local tone = bar.tone(left)
  if left == parts.leftRgb and tone == parts.tone and missing == parts.missingRgb and auto == parts.auto then
    return
  end
  parts.leftRgb, parts.tone, parts.missingRgb, parts.auto = left, tone, missing, auto
  parts.bright, parts.open = auto and colours.dark(tone), auto and colours.dark(missing)
  parts.across = auto and colours.darkAcross(tone, missing)
  bar.setColour(left)
  bar.setTrack(parts.clear and colours.with(missing, 0) or missing)
  set(track, "rgb", missing)
end

-- Whether Auto draws dark text that runs from left to right, shares of a bar filled to fill, by what colourHealth
-- keeps on parts for the part of the bar under it, or for both.
function hudparts.darkText(parts, fill, left, right)
  if fill == nil then
    return false
  end
  if fill > left and fill < right then
    return parts.across == true
  end
  return (fill > left and parts.bright or fill <= left and parts.open) == true
end

-- The space between two blocks of a row.
local BLOCK_GAP = 2

-- Left edges and widths of count blocks spread evenly across width on canvas, using every pixel.
function hudparts.blockSpans(canvas, count, width)
  local spans, pixel = {}, draw.px(canvas, 1)
  local gap = draw.pixels(canvas, BLOCK_GAP)
  local wide = draw.pixels(canvas, width) + gap
  for i = 1, count do
    local left = math.floor((i - 1) * wide / count)
    local right = math.floor(i * wide / count) - gap
    spans[i] = { x = left * pixel, w = (right - left) * pixel }
  end
  return spans
end

-- Bar marks are faint lines across a bar, a pixel wide: dark where the fill has passed them, light ahead of it.
local MARK_DARK_ALPHA = 0.4
local MARK_LIGHT_ALPHA = 0.3

-- A bar mark at x, y as tall as height.
function hudparts.barMark(layer, x, y, height)
  local mark = rect(layer, COLOURS.highlight, x, y, draw.px(layer, 1), height)
  set(mark, "alpha", MARK_LIGHT_ALPHA)
  return mark
end

-- Shades a bar mark for whether the fill has passed it.
function hudparts.shadeMark(mark, passed)
  set(mark, "rgb", passed and COLOURS.border or COLOURS.highlight)
  set(mark, "alpha", passed and MARK_DARK_ALPHA or MARK_LIGHT_ALPHA)
end

return hudparts

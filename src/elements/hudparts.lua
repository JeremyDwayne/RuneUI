-- Pieces the HUD elements share: the look an element shows until it is given one, text styling for a look, placing a
-- label as its settings say, how a row of blocks divides its width, and the faint bar marks the adrenaline bar and
-- cast bar draw.
local hudparts = {}

local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local set = draw.set
local rect = draw.rect
local COLOURS = draw.COLOURS

-- Screen position of a point inside a layer of the HUD's.
function hudparts.screenPos(layer, x, y)
  return layer.x + x, layer.y + y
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
    sprite:Destroy()
  end
  local letter = draw.text(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, box, box)
  set(letter, "content", "R")
  set(letter, "rgb", COLOURS.gold)
  return letter, 0
end

-- Sets element's bounds, the box its shown parts take up from its place, with hold, the part of that its anchor
-- places, or nil for the whole. Or its origin, the point in its layer that place is. Both return whether that changed,
-- which has what is anchored to the element placed again.
function hudparts.setBounds(element, x, y, w, h, hold)
  local b = element.bounds
  local was = b.hold
  local moved = b.x ~= x or b.y ~= y or b.w ~= w or b.h ~= h
  if was ~= nil and hold ~= nil then
    moved = moved or was.x ~= hold.x or was.y ~= hold.y or was.w ~= hold.w or was.h ~= hold.h
  else
    moved = moved or was ~= hold
  end
  b.x, b.y, b.w, b.h, b.hold = x, y, w, h, hold
  return moved
end
function hudparts.setOrigin(element, x, y)
  local o = element.origin
  local moved = o.x ~= x or o.y ~= y
  o.x, o.y = x, y
  return moved
end

-- The look an element shows until it is given one.
hudparts.DEFAULT_LOOK = style.look(savedappearance.defaults(), nil)

-- Writes the font name font, a text colour and look's edge to a draw.edgedText label, or to a draw.text one, which
-- takes a shadow for an outline its font does not have. dark draws Auto's dark text with a light edge and no shadow;
-- rgb overrides the look's text colour. Every write skips an unchanged value.
function hudparts.styleFont(label, font, look, dark, rgb, outlined)
  outlined = outlined or look.outline
  local native = outlined and not dark and style.outlineFont(font)
  set(label, "font", id.Font[native or font])
  local colour = rgb or look.text
  if dark then
    colour = style.DARK_TEXT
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

-- resolve for a time drawn large on a size pixel icon, with its fonts and shares as labels.timeFonts gives them.
function hudparts.resolveTime(setting, look, size)
  local text = hudparts.resolve(setting, look, "small")
  text.points = labels.timePoints(setting, look, size)
  text.fonts, text.shares = labels.timeFonts(setting, look, size)
  return text
end

-- Moves, sizes and aligns label where its src/settings/labels setting puts it in the box bx, by, bw, bh, as
-- labels.place does with spot and no lift or growth: its text aligns to its place's column. Every write skips an
-- unchanged value. Returns the label's x, y, w, h and column.
function hudparts.placeLabel(label, setting, spot, bx, by, bw, bh)
  local x, y, w, h, column = labels.place(setting, spot, bx, by, bw, bh, 0, 0)
  draw.pos(label, x, y)
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  return x, y, w, h, column
end

-- The component that shows an icon's label key, where parts keeps it: on the icon's own layer, parts.layer, or while
-- outside is true on its draw.float. build(parts, layer, key) makes each on its first use, and the other one hides.
function hudparts.iconLabel(parts, key, outside, build)
  local sides = parts.sides and parts.sides[key]
  if sides == nil then
    if not outside then
      parts[key] = parts[key] or build(parts, parts.layer, key)
      return parts[key]
    end
    sides = { [false] = parts[key] }
    parts.sides = parts.sides or {}
    parts.sides[key] = sides
  end
  if sides[outside] == nil then
    sides[outside] = build(parts, outside and draw.float(parts.layer) or parts.layer, key)
  end
  if parts[key] ~= sides[outside] then
    if parts[key] ~= nil then
      set(parts[key], "hidden", true)
    end
    parts[key] = sides[outside]
  end
  return parts[key]
end

-- Where a label resolved as r draws on the hudparts.iconLabel layer of an icon whose src/elements/icontile labelBox is
-- side pixels square at x, y, as labels.place returns it and takes spot, lift, grow and edge.
function hudparts.iconBox(r, spot, x, y, side, lift, grow, edge)
  if r.outside then
    return labels.outside(r.setting, spot.h + math.max(0, grow), x + draw.FLOAT.x, y + draw.FLOAT.y, side, side)
  end
  return labels.place(r.setting, spot, x, y, side, side, lift, grow, edge)
end

-- Each stack's colour on the bar of a cooldown tile.
hudparts.STACK_COLOURS = {}
for _, def in ipairs(bardefs.BARS) do
  hudparts.STACK_COLOURS[def.name] = def.kind == "stacks" and def.rgb or nil
end

-- Colours bar, a draw.bar of health over track, as src/settings/style healthRgb does at fill, and keeps on parts
-- whether Auto wants dark text over the health left, bright, over the missing health, open, and across the two, across.
-- auto says whether the text is Auto's. Nothing is written for the colours it shows.
function hudparts.colourHealth(parts, bar, track, rgb, health, fill, auto)
  local left, missing = style.healthRgb(rgb, health, fill)
  if left == parts.leftRgb and missing == parts.missingRgb and auto == parts.auto then
    return
  end
  parts.leftRgb, parts.missingRgb, parts.auto = left, missing, auto
  parts.bright, parts.open = auto and style.dark(left), auto and style.dark(missing)
  parts.across = auto and style.darkAcross(left, missing)
  bar.setColour(left)
  bar.setTrack(missing)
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

-- Left edges and widths of count blocks spread evenly across width with 2px gaps, using every pixel.
function hudparts.blockSpans(count, width)
  local spans = {}
  for i = 1, count do
    local left = math.floor((i - 1) * (width + 2) / count)
    local right = math.floor(i * (width + 2) / count) - 2
    spans[i] = { x = left, w = right - left }
  end
  return spans
end

-- Bar marks are faint 1px lines across a bar: dark where the fill has passed them, light ahead of it.
local MARK_DARK_ALPHA = 0.4
local MARK_LIGHT_ALPHA = 0.3

-- A bar mark at x, y as tall as height.
function hudparts.barMark(layer, x, y, height)
  local mark = rect(layer, COLOURS.highlight, x, y, 1, height)
  set(mark, "alpha", MARK_LIGHT_ALPHA)
  return mark
end

-- Shades a bar mark for whether the fill has passed it.
function hudparts.shadeMark(mark, passed)
  set(mark, "rgb", passed and COLOURS.border or COLOURS.highlight)
  set(mark, "alpha", passed and MARK_DARK_ALPHA or MARK_LIGHT_ALPHA)
end

return hudparts

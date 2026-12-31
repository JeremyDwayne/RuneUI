-- The small marks on the options window's buttons and lists, such as a gear, drawn from boxes and lines.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")

local marks = {}

-- The side of the square each mark is drawn in.
marks.SIZE = 14

-- Each mark's boxes, { x, y, w, h }, and lines, { x1, y1, x2, y2, thickness }.
local SHAPES = {
  gear = {
    boxes = {
      -- Its ring, then its teeth.
      { 3, 3, 8, 2 },
      { 3, 9, 8, 2 },
      { 3, 5, 2, 4 },
      { 9, 5, 2, 4 },
      { 6, 0, 2, 3 },
      { 6, 11, 2, 3 },
      { 0, 6, 3, 2 },
      { 11, 6, 3, 2 },
      { 1, 1, 2, 2 },
      { 11, 1, 2, 2 },
      { 1, 11, 2, 2 },
      { 11, 11, 2, 2 },
    },
  },
  rename = { boxes = { { 1, 11, 2, 2 } }, lines = { { 4, 9, 11, 2, 3 } } },
  copy = {
    boxes = { { 1, 1, 8, 2 }, { 1, 7, 8, 2 }, { 1, 3, 2, 4 }, { 7, 3, 2, 4 }, { 5, 11, 8, 2 }, { 11, 5, 2, 6 } },
  },
  remove = { lines = { { 2, 2, 12, 12, 2 }, { 12, 2, 2, 12, 2 } } },
  down = { boxes = { { 2, 4, 10, 2 }, { 4, 6, 6, 2 }, { 6, 8, 2, 2 } } },
  right = { boxes = { { 4, 2, 2, 10 }, { 6, 4, 2, 6 }, { 8, 6, 2, 2 } } },
  -- Steps of dots up to a corner by which the mouse sizes what they are on, the bottom right one and the bottom left.
  gripRight = {
    boxes = { { 8, 0, 2, 2 }, { 4, 4, 2, 2 }, { 8, 4, 2, 2 }, { 0, 8, 2, 2 }, { 4, 8, 2, 2 }, { 8, 8, 2, 2 } },
  },
  gripLeft = {
    boxes = { { 4, 0, 2, 2 }, { 4, 4, 2, 2 }, { 8, 4, 2, 2 }, { 4, 8, 2, 2 }, { 8, 8, 2, 2 }, { 12, 8, 2, 2 } },
  },
}

-- Paints the mark called name in rgb on canvas, which is marks.SIZE wide and tall, in place of what is on it.
function marks.paint(canvas, name, rgb)
  -- In whole pixels, so that a mark's sides are as wide as each other at every scale.
  local function whole(units)
    return draw.px(canvas, math.max(1, draw.pixels(canvas, units)))
  end
  local shape = SHAPES[name]
  canvas:Clear()
  for _, box in ipairs(shape.boxes or {}) do
    paint.rect(canvas, box[1], box[2], whole(box[3]), whole(box[4]), draw.opaque(rgb))
  end
  for _, line in ipairs(shape.lines or {}) do
    paint.line(canvas, line[1], line[2], line[3], line[4], line[5], draw.opaque(rgb))
  end
end

-- Draws the mark called name in rgb, or a draw.WINDOW colour, on a canvas at x, y on parent, and returns it.
function marks.draw(parent, name, x, y, rgb)
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x, y)
  draw.size(canvas, marks.SIZE, marks.SIZE)
  local function redraw()
    marks.paint(canvas, name, rgb)
  end
  redraw()
  draw.onRecolour(canvas, redraw)
  return canvas
end

-- A button of size px at x, y on parent that shows the mark called name, on a lighter square while the mouse is over
-- it. onClick() runs on a click. Returns { hit, hide(hidden) }.
function marks.button(parent, name, x, y, size, rgb, onClick)
  local hit = draw.hitArea(draw.rect(parent, draw.WINDOW.buttonHover, x, y, size, size))
  local inset = (size - marks.SIZE) // 2
  local canvas = marks.draw(parent, name, x + inset, y + inset, rgb)
  draw.set(hit, "alpha", 0)
  draw.on(hit, "ONMOUSEOVER", function()
    draw.set(hit, "alpha", 1)
  end)
  draw.on(hit, "ONMOUSELEAVE", function()
    draw.set(hit, "alpha", 0)
  end)
  draw.on(hit, "ONCLICK", onClick)
  return {
    hit = hit,
    hide = function(hidden)
      draw.hideAll({ hit, canvas }, hidden)
    end,
  }
end

return marks

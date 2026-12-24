-- A popup of the options window: a box in a thin gold edge, with its title over it beside a close X. A click outside it
-- closes it. One in the middle of the window shades what is behind it.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local popup = require("src/ui/popup")

local panel = {}

local W = draw.WINDOW
panel.TITLE_H = 32
-- The space round what is on a popup.
panel.PAD = 8
local SHADE = 0.6

-- A popup on parent, a layer that spans the window. closed, optional, runs as it closes. Returns src/ui/popup's
-- isOpen() and close() with open(title, w, h, anchor), which shows it anew, w wide and h tall under its title, or with
-- no title for nil, and returns the layer its contents go on and where that sits on parent. anchor is what it opens
-- from, as popup.place takes it, or nil for the middle of the window.
function panel.create(parent, closed)
  local box = popup.create(parent, W.panel, W.accent, closed)
  local p = { isOpen = box.isOpen, close = box.close }

  function p.open(title, w, h, anchor)
    local layer = box.open(anchor == nil and SHADE or 0)
    local titleH = title and panel.TITLE_H or 0
    local middle = { x = ((parent.width or w) - w) // 2, y = ((parent.height or h) - h - titleH) // 2 }
    local x, y = box.place(anchor or middle, w, h + titleH)
    if title ~= nil then
      draw.rect(layer, W.popup, 1, 1, w - 2, titleH - 1)
      local textX, closeX = panel.PAD + controls.ROW_PAD, w - panel.PAD - controls.CLOSE_SIZE
      local text = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, textX, 1, closeX - textX, titleH - 1)
      draw.set(text, "content", title)
      controls.closeButton(layer, closeX, (titleH - controls.CLOSE_SIZE) // 2, p.close)
    end
    local content = draw.new(ui.Layer, layer)
    draw.pos(content, 0, titleH)
    draw.size(content, w, h)
    return content, x, y + titleH
  end

  return p
end

return panel

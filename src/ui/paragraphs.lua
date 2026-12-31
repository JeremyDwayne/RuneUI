-- Text that wraps, in paragraphs one under the other. The client reports no text's size, so the caller says how many
-- characters surely fit a line.
local draw = require("src/ui/draw")
local util = require("src/lib/util")

local paragraphs = {}

local set = draw.set
-- How tall a line of the game's tooltip text is.
paragraphs.LINE = 17

-- How many lines words take, wrapped at chars to a line. Tags such as <col=ffffff> count for nothing.
function paragraphs.lines(words, chars)
  local lines, width = 1, 0
  for word in util.plain(words):gmatch("%S+") do
    if width == 0 then
      width = #word
    elseif width + 1 + #word > chars then
      lines = lines + 1
      width = #word
    else
      width = width + 1 + #word
    end
  end
  return lines
end

-- A label width wide at x on parent that wraps from the top of its box down, so a line fewer than it has room for
-- leaves the space under it.
function paragraphs.label(parent, font, rgb, x, width)
  local label = draw.text(parent, font, ui.AlignMode.TOPLEFT, x, 0, width, 0)
  label:AlignTo(ui.AlignMode.TOPLEFT, ui.AlignMode.TOPLEFT)
  set(label, "rgb", rgb)
  return label
end

-- Paragraphs in the game's tooltip text on parent, in rgb, a label for each, built as a longer text first needs it.
-- place is { x, w, chars, space }: where they start, how wide they are, the characters that fit a line, and the space
-- between two. Returns show(parts, y), which lays the paragraphs out from y down and returns where they end.
function paragraphs.create(parent, rgb, place)
  local labels = {}
  return function(parts, y)
    for i = 1, math.max(#parts, #labels) do
      local part, label = parts[i], labels[i]
      if label == nil then
        label = paragraphs.label(parent, draw.FONTS.tipText, rgb, place.x, place.w)
        labels[i] = label
      end
      set(label, "hidden", part == nil)
      if part ~= nil then
        local h = paragraphs.LINE * paragraphs.lines(part, place.chars)
        y = y + (i > 1 and place.space or 0)
        set(label, "content", part)
        draw.pos(label, place.x, y)
        draw.size(label, place.w, h)
        y = y + h
      end
    end
    return y
  end
end

return paragraphs

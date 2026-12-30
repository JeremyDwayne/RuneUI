-- A box that shows the colour a src/options/colourpicker setting has, and opens the colour popup on a click.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local style = require("src/settings/style")

local swatch = {}

-- The side of the square of colour in a box with a name, and its gap from the name.
local SQUARE, NAME_GAP = 16, 6

-- setting's src/settings/style healthLook while its colour changes with health, and a key that changes with it, or
-- nil and "". setting.health is { get(), set(value, unsaved) } for a src/lib/healthcolour value, or nil for a colour
-- that never changes with health.
function swatch.blend(setting)
  local look = setting.health and style.healthLook(setting.health.get(), setting.rgbOf)
  if not look then
    return nil, ""
  end
  local key = {}
  for _, stops in ipairs({ look.left, look.missing }) do
    for _, stop in ipairs(stops) do
      key[#key + 1] = stop.at .. ":" .. stop.rgb
    end
    key[#key + 1] = "/"
  end
  return look, table.concat(key, " ")
end

-- What setting's box calls its value: the setting's own summary, a named colour's label, a see-through colour's
-- opacity or a hex.
local function nameOf(setting, value)
  if setting.summary then
    return setting.summary
  end
  local id = colour.split(value)
  local choice = type(id) == "string" and style.find(setting.choices, id)
  local opacity = colour.opacity(setting.rgbOf(value))
  if opacity < 100 and (not choice or id ~= value) then
    return (choice and "Style " or "") .. opacity .. "%"
  end
  return choice and choice.label or colour.formatHex(value)
end

-- A box w by h at x, y on parent: a square of the colour and its name, or with plain a square of colour alone.
-- onClick() runs on a click. Returns show(setting, lit), which draws setting's value, one that changes with health as
-- "By health" with the health left's colours over the missing health's, with a white edge while lit.
function swatch.create(parent, x, y, w, h, plain, onClick)
  local W, pixel = draw.WINDOW, draw.px(parent, 1)
  local inset = plain and 2 * pixel or (h - SQUARE) // 2
  local fillW, fillH = plain and w - 2 * inset or SQUARE, plain and h - 2 * inset or SQUARE
  local fillX, fillY
  fillX, fillY, fillW, fillH = draw.snap(parent, x + inset, y + inset, fillW, fillH)
  local edge = draw.hitArea(draw.rect(parent, W.bronze, x, y, w, h))
  draw.on(edge, "ONCLICK", onClick)
  local name
  if not plain then
    draw.inside(parent, W.border, x, y, w, h)
    draw.inside(parent, W.text, fillX, fillY, fillW, fillH, -1)
    local nameX = inset + SQUARE + NAME_GAP
    name = draw.windowText(parent, draw.FONTS.row, ui.AlignMode.TOPLEFT, x + nameX, y, w - nameX - 2, h)
  end
  local fill = draw.new(ui.Canvas, parent)
  draw.pos(fill, fillX, fillY)
  draw.size(fill, fillW, fillH)
  local drawn = nil
  return function(setting, lit)
    local value = setting.get()
    draw.set(edge, "rgb", lit and W.ring or W.bronze)
    local look, key = swatch.blend(setting)
    key = setting.rgbOf(value) .. key
    if key ~= drawn then
      drawn = key
      fill:Clear()
      if look ~= nil then
        paint.blend(fill, 0, 0, fillW, fillH // 2, look.left)
        paint.blend(fill, 0, fillH // 2, fillW, fillH - fillH // 2, look.missing)
      else
        paint.swatch(fill, 0, 0, fillW, fillH, setting.rgbOf(value))
      end
    end
    if name ~= nil then
      draw.set(name, "content", look and "By health" or nameOf(setting, value))
    end
  end
end

return swatch

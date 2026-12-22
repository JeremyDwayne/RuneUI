-- The ammo text: the src/track/ammo model of the ammo or spell in use as one line, its name with its stacks after it
-- as a number or under it as a row of blocks, while its earned buff runs that buff's name and time on a plate in the
-- next hit highlight, and while its cooldown runs the word cooldown and its time in place of the stacks.
local ammoelement = require("src/elements/ammoelement")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local labels = require("src/settings/labels")
local style = require("src/settings/style")

local ammotext = {}

local set = draw.set
local pos = draw.pos
local COLOURS = draw.COLOURS
-- The text's inset from its plate's sides, and the gap above the blocks.
local INSET = 4
local PAD = 2
-- The room it keeps before it first shows, so edit mode has something to drag.
local ROOM_W, ROOM_H = 60, 18

-- How far in from the box's left to start something wide of the inner width inner, by align.
local function lineUp(wide, inner, align)
  if align == "right" then
    return inner - wide
  end
  return align == "centre" and (inner - wide) // 2 or 0
end

-- The ammo text on root, the HUD layer: a src/elements/ammoelement taking the src/settings/savedammo text's settings.
-- It draws in its name label's size and colour, lined up with its blocks on the side its align setting names. Its
-- parts build on the first model.
function ammotext.create(root)
  local layer = draw.new(ui.Layer, root)
  local plate, blocks, label = nil, nil, nil

  local function paint(model, settings, look)
    if label == nil then
      plate = draw.rect(layer, COLOURS.highlight, 0, 0, 0, 0)
      blocks = ammoelement.blocks(layer)
      label = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
    end
    local text = hudparts.resolve(settings.labels.name, look, "body")
    local content = settings.short and model.short or model.name
    local earned = model.earned ~= nil
    if earned then
      content = content .. " " .. model.earned.text
    elseif model.cooldown ~= nil then
      content = content .. " cooldown " .. model.cooldown
    elseif settings.stacks == "number" and model.count ~= nil then
      content = content .. " " .. model.count
    end
    local textW, h = labels.width(content, text.points), text.points + 4
    local w = textW + 2 * INSET
    local buffed = look.highlights.next
    set(plate, "hidden", not earned)
    if earned then
      set(plate, "rgb", buffed.rgb)
      draw.size(plate, w, h)
    end
    local blocked = settings.stacks == "blocks" and model.max ~= nil and not earned
    local bw = blocked and model.max * ammoelement.BLOCK_W or 0
    local inner = math.max(textW, bw)
    set(label, "content", content)
    pos(label, INSET + lineUp(textW, inner, settings.align), 0)
    draw.size(label, textW, h)
    draw.align(label, draw.COLUMNS[0])
    local rgb = earned and COLOURS.highlight or text.rgb
    hudparts.styleFont(label, text.font, look, earned and style.dark(buffed.rgb), rgb)
    blocks(blocked and model or nil, INSET + lineUp(bw, inner, settings.align), h + PAD, bw, look)
    if blocked then
      return math.max(w, bw + 2 * INSET), h + PAD + ammoelement.BLOCKS_H
    end
    return w, h
  end

  local function room(_, w, h)
    if w == 0 then
      return ROOM_W, ROOM_H
    end
    return w, h
  end

  return ammoelement.create(layer, paint, room)
end

return ammotext

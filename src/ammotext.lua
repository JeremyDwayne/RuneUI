-- The ammo text: the src/ammo model of the ammo or spell in use as one line, its name with its stacks after it as a
-- number or under it as a row of blocks, while its earned buff runs that buff's name and time on a plate in the next
-- hit highlight, and while its cooldown runs the word cooldown and its time in place of the stacks.
local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")

local ammotext = {}

local set = draw.set
local pos = draw.pos
local COLOURS = draw.COLOURS
-- The text's inset from its plate's sides, the gap above the blocks, and a block's height and width.
local INSET = 4
local PAD = 2
local BLOCKS_H = 6
local BLOCK_W = 9
-- The room it keeps before it first shows, so edit mode has something to drag.
local ROOM_W, ROOM_H = 60, 18

-- root: the HUD layer. Returns a src/view element as src/ammoicon's does, with update(model, settings, shows) taking
-- the src/savedammo text's settings. The text draws in its name label's size and colour. Its parts build on the first
-- model, and until then it keeps a small room. Its place is the point its align setting names on its top edge, its
-- origin, so that edge stays still as the text grows, and the text and blocks line up on that side.
function ammotext.create(root)
  local layer = draw.new(ui.Layer, root)
  set(layer, "hidden", true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local origin = { x = 0, y = 0 }
  local element = { layer = layer, bounds = bounds, origin = origin, inUse = false }
  local look = hudparts.DEFAULT_LOOK
  local plate, blocks, label = nil, nil, nil
  local lastModel, lastSettings = nil, nil
  local painted = {}

  -- Sizes the box to w by h with its origin at the align setting's point.
  local function setBounds(w, h, align)
    local x = align == "right" and w or align == "centre" and w // 2 or 0
    local moved = bounds.w ~= w or bounds.h ~= h or origin.x ~= x
    bounds.w, bounds.h, bounds.x, origin.x = w, h, -x, x
    draw.size(layer, w, h)
    return moved
  end

  -- How far in from the box's left to start something wide of the inner width inner, by align.
  local function lineUp(wide, inner, align)
    if align == "right" then
      return inner - wide
    end
    return align == "centre" and (inner - wide) // 2 or 0
  end

  local function paint(model, settings)
    if label == nil then
      plate = draw.rect(layer, COLOURS.highlight, 0, 0, 0, 0)
      blocks = draw.new(ui.Canvas, layer)
      label = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
    end
    local setting = settings.labels.name
    local points = labels.points(setting, look, "body")
    local content = settings.short and model.short or model.name
    local earned = model.earned ~= nil
    if earned then
      content = content .. " " .. model.earned.text
    elseif model.cooldown ~= nil then
      content = content .. " cooldown " .. model.cooldown
    elseif settings.stacks == "number" and model.count ~= nil then
      content = content .. " " .. model.count
    end
    local textW, h = labels.width(content, points), points + 4
    local w = textW + 2 * INSET
    local buffed = look.highlights.next
    set(plate, "hidden", not earned)
    if earned then
      set(plate, "rgb", buffed.rgb)
      draw.size(plate, w, h)
    end
    local bw = settings.stacks == "blocks" and model.max ~= nil and not earned and model.max * BLOCK_W or 0
    local inner = math.max(textW, bw)
    set(label, "content", content)
    pos(label, INSET + lineUp(textW, inner, settings.align), 0)
    draw.size(label, textW, h)
    draw.align(label, draw.COLUMNS[0])
    local rgb = earned and COLOURS.highlight or labels.rgb(setting.colour)
    hudparts.styleFont(label, labels.font(setting, look, "body"), look, earned and style.dark(buffed.rgb), rgb)
    local showBlocks = bw > 0
    set(blocks, "hidden", not showBlocks)
    if showBlocks then
      local blockRgb = look.bars[model.bar].rgb
      pos(blocks, INSET + lineUp(bw, inner, settings.align), h + PAD)
      draw.size(blocks, bw, BLOCKS_H)
      if painted.count ~= model.count or painted.max ~= model.max or painted.rgb ~= blockRgb then
        painted.count, painted.max, painted.rgb = model.count, model.max, blockRgb
        hudparts.blocks(blocks, model.count, model.max, bw, BLOCKS_H, blockRgb)
      end
      w, h = math.max(w, bw + 2 * INSET), h + PAD + BLOCKS_H
    end
    return setBounds(w, h, settings.align)
  end

  local function conceal(room)
    set(layer, "hidden", true)
    lastModel = nil
    if not room then
      return setBounds(0, 0, lastSettings.align)
    end
    local w, h = bounds.w, bounds.h
    if w == 0 then
      w, h = ROOM_W, ROOM_H
    end
    return setBounds(w, h, lastSettings.align)
  end

  function element.update(model, settings, shows)
    element.inUse = settings.on
    lastSettings = settings
    if not settings.on then
      return conceal(false)
    end
    if model == nil or not shows then
      return conceal(true)
    end
    lastModel = model
    set(layer, "hidden", false)
    return paint(model, settings)
  end

  function element.setLook(newLook)
    look = newLook
    return lastModel ~= nil and paint(lastModel, lastSettings) or false
  end

  return element
end

return ammotext

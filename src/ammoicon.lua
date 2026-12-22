-- The ammo icon: the src/ammo model of the ammo or spell in use as an icon, with its name under it, beside it, on it
-- or nowhere, its stacks as a number or a row of blocks, while its earned buff runs that buff's icon in the next hit
-- highlight with the buff's time over it, and while its cooldown runs that time in the same place with no stacks.
local ammoelement = require("src/ammoelement")
local draw = require("src/draw")
local highlight = require("src/highlight")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")
local tileicon = require("src/tileicon")

local ammoicon = {}

-- Each label's text role while it follows the Style page's size, by src/savedammo LABELS id.
ammoicon.ROLES = { name = "small", stacks = "body", earned = "seconds" }
local ROLES = ammoicon.ROLES

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
local LEFT, CENTRE = 0, 1
-- The gap between the icon and a name beside it, and between the icon and a name or blocks under it.
local GAP = 6
local PAD = 2

-- The ammo icon on root, the HUD layer: a src/ammoelement taking the src/savedammo icon's settings. Its name, stacks
-- and plate build on the first model.
function ammoicon.create(root)
  local layer = draw.new(ui.Layer, root)
  local edge = rect(layer, COLOURS.border, 0, 0, 0, 0)
  local background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0)
  local icon = draw.new(ui.Sprite, layer)
  local look = hudparts.DEFAULT_LOOK
  local parts, blocks = nil, nil
  -- The icon size its box was last sized for.
  local boxSize = nil

  local function build()
    parts = { plate = rect(layer, COLOURS.highlight, 0, 0, 0, 0) }
    blocks = ammoelement.blocks(layer)
    parts.name = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    parts.stacks = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
    parts.earned = draw.edgedText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  end

  -- Shows label at x, y, w by h, aligned to column, in font, in rgb, dark text on a light plate.
  local function showText(label, content, x, y, w, h, column, font, rgb, dark)
    set(label, "hidden", false)
    set(label, "content", content)
    pos(label, x, y)
    draw.size(label, w, h)
    draw.align(label, draw.COLUMNS[column])
    hudparts.styleFont(label, font, look, dark, rgb)
  end

  -- Shows a label of setting in role on the icon at iconX, its box spot's, or hides it when shown is false.
  local function onIcon(label, setting, role, shown, content, iconX, size, spotW)
    if not (shown and setting.on) then
      set(label, "hidden", true)
      return
    end
    local points = labels.points(setting, look, role)
    local spot = { w = spotW, h = points + 4, padX = PAD, padY = PAD }
    local x, y, w, h, column = labels.place(setting, spot, iconX, 0, size, size, 0, 0)
    showText(label, content, x, y, w, h, column, labels.font(setting, look, role), labels.rgb(setting.colour))
  end

  local function paint(model, settings, newLook)
    if parts == nil then
      build()
    end
    look = newLook
    local size, own = settings.size, settings.labels
    local earned = model.earned ~= nil
    local buffed = look.highlights.next
    local nameSetting = own.name
    local points = labels.points(nameSetting, look, ROLES.name)
    local name = settings.short and model.short or model.name
    local mode = nameSetting.on and settings.name or "none"
    local nameW, nameH = labels.width(name, points), points + 4
    local blocked = settings.stacks == "blocks" and model.max ~= nil and not earned

    local w, h, iconX = size, size, 0
    local nameX, nameY, nameBoxW, column = 0, 0, 0, CENTRE
    if mode == "under" then
      w = math.max(size, nameW)
      iconX = (w - size) // 2
      nameY, nameBoxW = size + PAD, w
      h = nameY + nameH
    elseif mode == "beside" then
      nameX, nameBoxW, column = size + GAP, nameW, LEFT
      w = nameX + nameW
    end
    if not blocked then
      blocks(nil)
    elseif mode == "beside" then
      local bw = model.max * ammoelement.BLOCK_W
      blocks(model, nameX, nameH + PAD, bw, look)
      w = math.max(w, nameX + bw)
    else
      blocks(model, iconX, h + PAD, size, look)
      h = h + PAD + ammoelement.BLOCKS_H
    end

    pos(edge, iconX, 0)
    draw.size(edge, size, size)
    pos(background, iconX + 1, 1)
    draw.size(background, size - 2, size - 2)
    pos(icon, iconX + 1, 1)
    draw.size(icon, size - 2, size - 2)
    draw.icon(icon, model.icon)
    highlight.show(parts, "next", layer, earned, iconX, 0, size, size, buffed.rgb, buffed.border)

    local plated = earned and (mode == "under" or mode == "beside")
    set(parts.plate, "hidden", not plated)
    if mode == "on" then
      onIcon(parts.name, nameSetting, ROLES.name, true, labels.fit(name, size - 2 * PAD, points), iconX, size, size - 4)
    elseif mode == "none" then
      set(parts.name, "hidden", true)
    else
      local font, rgb = labels.font(nameSetting, look, ROLES.name), labels.rgb(nameSetting.colour)
      local dark = false
      if plated then
        set(parts.plate, "rgb", buffed.rgb)
        pos(parts.plate, nameX, nameY)
        draw.size(parts.plate, nameBoxW, nameH)
        dark = style.dark(buffed.rgb)
        rgb = COLOURS.highlight
      end
      showText(parts.name, name, nameX, nameY, nameBoxW, nameH, column, font, rgb, dark)
    end
    local number = settings.stacks == "number" and model.count ~= nil and not earned and model.cooldown == nil
    onIcon(parts.stacks, own.stacks, ROLES.stacks, number, tostring(model.count), iconX, size, size // 2)
    local time = earned and model.earned.text or model.cooldown
    onIcon(parts.earned, own.earned, ROLES.earned, time ~= nil, time or "", iconX, size, size)
    boxSize = size
    return w, h
  end

  -- Keeps the box it last showed in at this size, or else the size.
  local function room(settings, w, h)
    if w == 0 or boxSize ~= settings.size then
      boxSize = settings.size
      return boxSize, boxSize
    end
    return w, h
  end

  return ammoelement.create(layer, paint, room)
end

return ammoicon

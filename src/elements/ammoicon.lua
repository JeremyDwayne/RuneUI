-- The ammo icon: the src/track/ammo model of the ammo or spell in use as an icon, with its name under it, beside it,
-- on it or nowhere, its stacks as a number or a row of blocks, while its earned buff runs that buff's icon in the
-- next hit highlight with the buff's time over it, and while its cooldown runs a dimmed icon with that time in the same
-- place and no stacks.
local ammoelement = require("src/elements/ammoelement")
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local ammoicon = {}

-- Each label's text role while it follows the Style page's size, by src/settings/savedammo LABELS id.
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
-- How dark the icon is while its cooldown runs, as an icon on a cooldown bar starts.
local DIM_ALPHA = 0.62

-- Builds a label of the icon's on layer, as hudparts.iconLabel asks.
local function buildLabel(_, layer)
  return draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
end

-- The ammo icon on root, the HUD layer: a src/elements/ammoelement taking the src/settings/savedammo icon's settings.
-- Its name, stacks and plate build on the first model.
function ammoicon.create(root)
  local layer = draw.new(ui.Layer, root)
  local parts = icontile.create(layer)
  local blocks = nil
  -- The icon size its box was last sized for.
  local boxSize = nil

  local function build()
    parts.dim = rect(layer, COLOURS.border, 0, 0, 0, 0)
    set(parts.dim, "alpha", DIM_ALPHA)
    parts.plate = rect(layer, COLOURS.highlight, 0, 0, 0, 0)
    blocks = ammoelement.blocks(layer)
    for _, key in ipairs({ "name", "stacks", "earned" }) do
      hudparts.iconLabel(parts, key, false, buildLabel)
    end
  end

  -- Shows label key on the icon, or outside it, in its resolved style r, its box on it w wide, or hides it for no
  -- content or while it is off.
  local function onIcon(key, r, content, w, look)
    local label = hudparts.iconLabel(parts, key, r.outside, buildLabel)
    local shown = content ~= nil and r.on
    set(label, "hidden", not shown)
    if shown then
      local spot = { w = w, h = r.points + 4, padX = PAD, padY = PAD }
      local x, y, boxW, h, column = hudparts.iconBox(r, spot, parts.x, 0, parts.size, 0, 0)
      set(label, "content", content)
      pos(label, x, y)
      draw.size(label, boxW, h)
      draw.align(label, draw.COLUMNS[column])
      hudparts.styleFont(label, r.font, look, false, r.rgb)
    end
  end

  local function paint(model, settings, look)
    if blocks == nil then
      build()
    end
    local size, own = settings.size, settings.labels
    local earned = model.earned ~= nil
    local buffed = look.highlights.next
    local text = hudparts.resolve(own.name, look, ROLES.name)
    local name = settings.short and model.short or model.name
    local mode = text.on and settings.name or "none"
    local nameW, nameH = labels.width(name, text.points), text.points + 4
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

    icontile.place(parts, iconX, 0, size, nil, tileborder.HUD[style.borderOf(settings.border, look.hudBorder)])
    draw.icon(parts.icon, model.icon)
    set(parts.dim, "hidden", model.cooldown == nil)
    pos(parts.dim, iconX + parts.inset, parts.inset)
    draw.size(parts.dim, size - 2 * parts.inset, size - 2 * parts.inset)
    highlight.show(parts, "next", buffed.rgb, earned and buffed.border or "none")

    -- A name under or beside the icon sits on a plate in the highlight's colour while the buff runs.
    local plated = earned and (mode == "under" or mode == "beside")
    set(parts.plate, "hidden", not plated)
    if plated then
      set(parts.plate, "rgb", buffed.rgb)
      pos(parts.plate, nameX, nameY)
      draw.size(parts.plate, nameBoxW, nameH)
    end
    if mode == "on" then
      onIcon("name", text, text.outside and name or labels.fit(name, size - 2 * PAD, text.points), size - 4, look)
    else
      set(hudparts.iconLabel(parts, "name", false, buildLabel), "hidden", mode == "none")
    end
    if mode == "under" or mode == "beside" then
      set(parts.name, "content", name)
      pos(parts.name, nameX, nameY)
      draw.size(parts.name, nameBoxW, nameH)
      draw.align(parts.name, draw.COLUMNS[column])
      local rgb = plated and COLOURS.highlight or text.rgb
      hudparts.styleFont(parts.name, text.font, look, plated and style.dark(buffed.rgb), rgb)
    end
    local number = settings.stacks == "number" and not earned and model.cooldown == nil
    local count = number and model.count and tostring(model.count) or nil
    onIcon("stacks", hudparts.resolve(own.stacks, look, ROLES.stacks), count, size // 2, look)
    local time = earned and model.earned.text or model.cooldown
    onIcon("earned", hudparts.resolve(own.earned, look, ROLES.earned), time, size, look)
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

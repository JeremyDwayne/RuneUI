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
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")
local zoomicon = require("src/elements/zoomicon")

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
local UNTINTED = 0xffffff

-- Builds a label of the icon's on layer, as hudparts.iconLabel asks.
local function buildLabel(_, layer)
  return draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
end

-- The ammo icon on root, the HUD layer: a src/elements/ammoelement taking the src/settings/savedammo icon's settings.
-- Its name, stacks and plate build on the first model.
function ammoicon.create(root)
  local layer = draw.new(ui.Layer, root)
  local parts = icontile.create(layer, false, true)
  local blocks = nil
  -- The icon size its box was last sized for.
  local boxSize = nil

  local function build()
    parts.dim = rect(layer, COLOURS.border, 0, 0, 0, 0)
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
      local left, top, side = icontile.labelBox(parts, r.outside)
      local x, y, boxW, h, column = hudparts.iconBox(r, spot, left, top, side, 0, 0)
      set(label, "content", content)
      pos(label, x, y)
      draw.size(label, boxW, h)
      draw.align(label, draw.COLUMNS[column])
      hudparts.styleFont(label, r.font, look, false, r.rgb)
    end
  end

  -- Shows the model's icon size pixels square with its top left at x, y, in border, zoomed as settings say but for an
  -- earned buff's, and dimmed while its cooldown runs.
  local function showIcon(model, settings, x, y, size, border, look, colours)
    local tint, background, shade = UNTINTED, savedgroups.tile(settings, colours, "background", look.hudBorder), nil
    if model.cooldown ~= nil then
      tint, background, shade = icontile.dimmed(tint, background, 1 - settings.cooling / 100)
    end
    icontile.place(parts, x, y, size, background, border)
    draw.icon(parts.icon, model.icon)
    set(parts.icon, "rgb", tint)
    local side = size - 2 * parts.inset
    zoomicon.place(parts.icon, side, model.earned == nil and settings or nil)
    set(parts.dim, "hidden", shade == nil)
    if shade ~= nil then
      set(parts.dim, "alpha", shade)
      pos(parts.dim, x + parts.inset, y + parts.inset)
      draw.size(parts.dim, side, side)
    end
  end

  local function paint(model, settings, look, colours)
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

    -- Everything sits this far into the layer, which a border outside the icon draws in.
    local border = savedgroups.tile(settings, colours, "border", look.hudBorder)
    local out = icontile.reach(border, size)
    -- The icon's place and the end of what is under it so far, from there.
    local w, h, iconX, foot = size, size, 0, size + out
    local nameX, nameY, nameBoxW, column = 0, 0, 0, CENTRE
    if mode == "under" then
      w = math.max(size, nameW)
      iconX = (w - size) // 2
      nameY, nameBoxW = foot + PAD, w
      foot = nameY + nameH
      h = foot
    elseif mode == "beside" then
      nameX, nameBoxW, column = size + out + GAP, nameW, LEFT
      w = nameX + nameW
    end
    if not blocked then
      blocks(nil)
    elseif mode == "beside" then
      local bw = model.max * ammoelement.BLOCK_W
      blocks(model, out + nameX, out + nameH + PAD, bw, look)
      w = math.max(w, nameX + bw)
    else
      blocks(model, out + iconX, out + foot + PAD, size, look)
      h = foot + PAD + ammoelement.BLOCKS_H
    end

    showIcon(model, settings, out + iconX, out, size, border, look, colours)
    highlight.show(parts, "next", buffed.rgb, earned and buffed.border or "none")

    -- A name under or beside the icon sits on a plate in the highlight's colour while the buff runs.
    local plated = earned and (mode == "under" or mode == "beside")
    set(parts.plate, "hidden", not plated)
    if plated then
      set(parts.plate, "rgb", buffed.rgb)
      pos(parts.plate, out + nameX, out + nameY)
      draw.size(parts.plate, nameBoxW, nameH)
    end
    if mode == "on" then
      local _, _, side = icontile.labelBox(parts, false)
      onIcon("name", text, text.outside and name or labels.fit(name, side - 2 * PAD, text.points), side - 4, look)
    else
      set(hudparts.iconLabel(parts, "name", false, buildLabel), "hidden", mode == "none")
    end
    if mode == "under" or mode == "beside" then
      set(parts.name, "content", name)
      pos(parts.name, out + nameX, out + nameY)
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
    return w, h, out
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

-- The boss frame, which shows all that the game's boss bar does: the boss's health on a src/elements/unitframe bar with
-- phase marks, a second boss's bar and any extra ones under it, then the icons of what the boss is doing at the left
-- and its text, such as the phase and enrage, at the right.
local buffrow = require("src/elements/buffrow")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local style = require("src/settings/style")
local unitframe = require("src/elements/unitframe")

local bossframe = {}

local set = draw.set

-- The space between two bars, and between the last and what is under it.
local GAP = 3
-- How tall a second boss's bar and an extra one are beside the boss's own, and the least they take past their text.
local SECOND, EXTRA = 0.45, 0.35
local TEXT_ROOM = 5
-- How far under the size of the text on the boss's own bar the text of the rest is.
local SMALLER = style.ROLES.body - style.ROLES.small
-- The space between the icons and the text beside them.
local COLUMN_GAP = 6
-- An icon's stacks or time, at its bottom right.
local COUNT = labeldefs.new("count", 9).default
local HIDDEN = { hidden = true, bars = {}, lines = {}, icons = {} }

-- A label at place for a bar smaller than the boss's own: setting's colour, at a size under its.
local function smaller(setting, look, place, on)
  local small = labeldefs.new("small", place, on).default
  small.size, small.colour = labels.points(setting, look, "body") - SMALLER, setting.colour
  return small
end

-- look for a bar share as tall as the boss's own, or as its text needs, with name and value as its labels.
local function barLook(look, share, name, value)
  local own = {}
  for field, held in pairs(look) do
    own[field] = held
  end
  local boss = look.frames.boss
  local height = math.max(name.size + TEXT_ROOM, math.floor(boss.height * share))
  own.frames = { boss = { width = boss.width, height = height, border = boss.border, reversed = boss.reversed } }
  -- The name takes the room of a value that is off.
  own.frames.boss.value = not value.on and 0 or nil
  own.labels = { bossName = name, bossValue = value }
  return own
end

-- The frame on root, showing nothing until its first update. Hovering an icon shows its src/ui/tooltip, with what
-- info(sprite), a src/data/icons index, says of it. The place of the frame is that of the boss's own bar, so what comes
-- and goes under it moves nothing.
function bossframe.create(root, tooltip, info)
  local layer = draw.new(ui.Layer, root)
  local frame = { layer = layer, bounds = { x = 0, y = 0, w = 0, h = 0 } }
  -- The boss's own bar, then the others by what they show, "second" or an extra one's number, each built as it is first
  -- needed, as the icons and the lines of text are.
  local main = unitframe.boss(layer)
  local bars, tiles, lines = {}, {}, {}
  -- The model shown, the look, and what the other bars, the text and the icons draw by.
  local model = HIDDEN
  local shown = nil
  local looks = {}
  local text, count, border = nil, nil, nil

  local function showTooltip(i)
    local icon, tile = model.icons[i], tiles[i]
    if icon == nil or layer.hidden then
      tooltip.hide()
      return
    end
    local found = info(icon.sprite)
    tooltip.show({
      icon = icon.sprite,
      title = icon.name or found.name or "Boss status",
      left = "Boss",
      right = icon.label or icon.order and "Order: " .. icon.order,
      info = icon.info or found.info,
    }, layer, tile.x, tile.y, tile.size)
  end
  local hover = tooltip.hover(tiles, showTooltip)

  -- Shows barModel, nil for none, as the bar called key in look at y. Returns where the next goes.
  local function showBar(key, look, barModel, y)
    local bar = bars[key]
    if bar == nil then
      if barModel == nil then
        return y
      end
      bar = unitframe.boss(layer)
      bars[key] = bar
    end
    bar.setLook(look)
    bar.update(barModel or HIDDEN)
    if barModel == nil then
      return y
    end
    draw.pos(bar.layer, 0, y)
    return y + bar.bounds.h + GAP
  end

  -- Shows the lines of text down from y at the right. Returns how wide and how tall they are.
  local function showLines(y)
    local across, tall = 0, text.points + 3
    for i = 1, math.max(#model.lines, #lines) do
      local line, content = lines[i], model.lines[i]
      if line == nil then
        line = draw.edgedText(layer, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
        lines[i] = line
      end
      set(line, "hidden", content == nil)
      if content ~= nil then
        hudparts.styleFont(line, text.font, shown, false, text.rgb)
        set(line, "content", content)
        draw.pos(line, 0, y + (i - 1) * tall)
        draw.size(line, frame.bounds.w, tall)
        across = math.max(across, labels.width(content, text.points))
      end
    end
    return across, #model.lines * tall
  end

  local function newTile()
    local tile = icontile.create(layer)
    tiles[#tiles + 1] = tile
    hover.add(tile)
    -- What the order number stands on, so it reads over any icon: a light edge, and a dark face inside it.
    tile.plate = icontile.add(tile, draw.rect(layer, draw.COLOURS.highlight, 0, 0, 0, 0))
    tile.face = icontile.add(tile, draw.rect(layer, draw.COLOURS.border, 0, 0, 0, 0))
    return tile
  end

  -- Shows icon's order number at the top left of its placed tile, and its stacks or time at the bottom right.
  local function labelIcon(tile, icon)
    local order, label = icontile.label(tile, "order"), icontile.placeLabel(tile, "count", count)
    local x, y = icontile.labelBox(tile)
    local pixel, side = draw.px(layer, 1), count.points + 3
    for part, inset in pairs({ [tile.plate] = 0, [tile.face] = pixel, [order] = 0 }) do
      draw.pos(part, x + inset, y + inset)
      draw.size(part, side - 2 * inset, side - 2 * inset)
      set(part, "hidden", icon.order == nil)
    end
    set(order, "content", icon.order and tostring(icon.order) or "")
    set(label, "content", icon.label or "")
    set(label, "hidden", icon.label == nil)
    for _, part in ipairs({ order, label }) do
      hudparts.styleFont(part, count.font, shown, false, count.rgb)
    end
  end

  -- Shows the icons down from y at the left in lines no wider than room. Returns how tall they are.
  local function showIcons(y, room)
    local size = shown.frames.boss.icon
    local out = icontile.reach(layer, border, size)
    local step = size + buffrow.gaps(out)
    local per = math.max(1, (room - 2 * out - size) // step + 1)
    for i, icon in ipairs(model.icons) do
      local tile = tiles[i] or newTile()
      icontile.place(tile, out + (i - 1) % per * step, y + out + (i - 1) // per * step, size, nil, border)
      draw.icon(tile.icon, icon.sprite)
      set(tile.icon, "hidden", false)
      labelIcon(tile, icon)
    end
    for i = #model.icons + 1, #tiles do
      icontile.hide(tiles[i])
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    return #model.icons > 0 and (#model.icons - 1) // per * step + size + 2 * out or 0
  end

  -- Draws the model in the look. Returns whether the bounds changed.
  local function show()
    local boss = shown.frames.boss
    main.setLook(shown)
    main.update(model.main or HIDDEN)
    local y = showBar("second", looks.second, model.second, boss.height + GAP)
    for i = 1, math.max(#model.bars, #bars) do
      y = showBar(i, looks.extra, model.bars[i], y)
    end
    local across, tall = showLines(y)
    tall = math.max(tall, showIcons(y, boss.width - (across > 0 and across + COLUMN_GAP or 0)))
    local height = tall > 0 and y + tall or y - GAP
    draw.size(layer, boss.width, height)
    return hudparts.setBounds(frame, 0, 0, boss.width, height, main.bounds)
  end

  -- Shows a src/track/bossmodel, or hides the frame for a hidden one. Returns whether its bounds changed.
  function frame.update(newModel)
    set(layer, "hidden", newModel.hidden)
    if newModel.hidden and model == HIDDEN then
      return false
    end
    model = newModel.hidden and HIDDEN or newModel
    return show()
  end

  -- Moves the bars on by seconds, doing nothing while they are still.
  function frame.ease(seconds)
    main.ease(seconds)
    for _, bar in pairs(bars) do
      bar.ease(seconds)
    end
  end

  -- Restyles the frame for a src/settings/style look. Returns whether its bounds changed.
  function frame.setLook(look)
    if look == shown then
      return false
    end
    shown = look
    local name, value = look.labels.bossName, look.labels.bossValue
    looks.second = barLook(look, SECOND, smaller(name, look, 4, name.on), smaller(value, look, 6, value.on))
    looks.extra = barLook(look, EXTRA, smaller(value, look, 5, true), smaller(value, look, 6, false))
    text = hudparts.resolve(smaller(value, look, 6, true), look, "small")
    count = hudparts.resolve(COUNT, look, "small")
    local size = look.frames.boss.icon
    count.spot = { w = size - 3, h = math.max(12, count.points + 2), padX = 2, padY = 1 }
    -- The game's window border is for bars alone.
    border = look.frames.boss.border == "game" and look.hudBorder or look.frames.boss.border
    return show()
  end

  frame.setLook(hudparts.DEFAULT_LOOK)
  return frame
end

return bossframe

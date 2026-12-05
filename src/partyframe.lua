-- The party grid: one cell per group member from a src/party model, each a lifepoints fill in the game's red,
-- whatever colour the player frame takes, with the member's name, their lifepoints as a number and the leader's
-- icon. Raid cells are one line of name and icon. Cells take no clicks, and hovering one shows the member's name
-- and lifepoints.
local partyframe = {}

local draw = require("src/draw")
local hudparts = require("src/hudparts")
local party = require("src/party")
local style = require("src/style")

local set = draw.set
local pos = draw.pos
local size = draw.size
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

-- The track of a cell whose lifepoints are unknown, and a dead cell's dashes.
local IDLE = 0x2c3138
local DEAD_EDGE = draw.opaque(COLOURS.dimText)
-- The leader icon's size.
local LEADER = 12
-- The opacity of a cell whose member is out of view.
local FAR_ALPHA = 0.45
-- The "Group window closed" line under the grid.
local NOTE_W = 160
local NOTE_H = 14
local NO_CELLS = {}

-- Gives a label look's font for role, text colour and shadow, with the font's own outline when the look wants
-- one and the font has it.
local function styleLabel(label, role, look)
  local font = look.fonts[role]
  set(label, "font", id.Font[look.outline and style.outlineFont(font) or font])
  set(label, "rgb", look.text)
  set(label, "isShadowed", look.shadow)
end

-- One cell's components on layer, hidden, in stacking order. edge is a transparent cover that takes the hover.
local function buildCell(layer)
  local p = {}
  p.border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  p.track = rect(layer, COLOURS.healthTrack, 0, 0, 0, 0)
  p.fill = rect(layer, style.FRAME_COLOURS.player, 0, 0, 0, 0)
  p.dashes = draw.new(ui.Canvas, layer)
  p.name = draw.text(layer, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.number = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.leader = draw.new(ui.Sprite, layer)
  size(p.leader, LEADER, LEADER)
  p.edge = rect(layer, COLOURS.border, 0, 0, 0, 0)
  set(p.edge, "alpha", 0)
  -- Every part a far cell dims, and every part.
  p.dimmed = { p.border, p.track, p.fill, p.dashes, p.name, p.number, p.leader }
  p.all = { p.edge, table.unpack(p.dimmed) }
  draw.hideAll(p.all, true)
  return p
end

-- Fits a cell's parts to a w by h box at x, y. A cell puts the name over the number and the leader icon bottom
-- right; a Raid cell puts name and icon on one line.
local function fit(p, x, y, w, h, raid, leader)
  pos(p.border, x, y)
  size(p.border, w, h)
  pos(p.track, x + 1, y + 1)
  size(p.track, w - 2, h - 2)
  pos(p.fill, x + 1, y + 1)
  pos(p.dashes, x, y)
  size(p.dashes, w, h)
  pos(p.edge, x, y)
  size(p.edge, w, h)
  if raid then
    pos(p.name, x + 3, y + 1)
    size(p.name, w - 3 - (leader and LEADER + 5 or 3), h - 2)
    pos(p.leader, x + w - 3 - LEADER, y + (h - LEADER) // 2)
    return
  end
  local half = (h - 2) // 2
  pos(p.name, x + 2, y + 2)
  size(p.name, w - 4, half)
  -- The number sits centred, clear of the icon's slot on both sides.
  local side = LEADER + 6
  pos(p.number, x + side, y + 1 + half)
  size(p.number, w - 2 * side, h - 3 - half)
  pos(p.leader, x + w - 3 - LEADER, y + h - 3 - LEADER)
end

-- The grid on root, hidden until a model shows it. tooltip is a src/tooltip. Returns { layer, bounds,
-- update(model), rowBoxes(), setLook(look) }: update draws a src/party model, building each cell the first time
-- the group reaches it and hiding the cells past the group's size, and returns whether the bounds changed. bounds
-- is the
-- shown grid's box inside the layer, which is sized to the largest grid so the corner the grid grows from stays
-- put. It is kept from the last group shown so edit mode can place the grid with no group, and is a Party row
-- of five until there is one.
function partyframe.create(root, tooltip)
  local layer = draw.new(ui.Layer, root)
  local note = draw.text(layer, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, NOTE_W, NOTE_H)
  set(note, "content", "Group window closed")
  set(note, "hidden", true)
  set(layer, "hidden", true)
  local tier = party.TIER_DEFAULTS.party
  local bounds = { x = 0, y = 0, w = 5 * (tier.w + party.GAP) - party.GAP, h = tier.h }
  local grid = { layer = layer, bounds = bounds }
  local cells = {}
  local current = NO_CELLS
  local look = DEFAULT_LOOK
  -- Counts looks, so a cell refits and restyles on its next draw after one.
  local lookVersion = 0

  local function showTooltip(i)
    local c = current[i]
    if c == nil then
      tooltip.hide()
      return
    end
    local p = cells[i]
    local x, y = hudparts.screenPos(layer, p.x, p.y)
    tooltip.show({ title = c.name, right = c.lifepoints }, x, y, p.h, p.w)
  end

  local hover = tooltip.hover({}, showTooltip)

  -- Draws cell model c of model on parts p. Every write skips an unchanged value.
  local function show(p, c, model)
    local w, h, raid = model.w, model.h, model.raid
    local leader = c.leader ~= nil
    if
      p.x ~= c.x
      or p.y ~= c.y
      or p.w ~= w
      or p.h ~= h
      or p.raid ~= raid
      or p.hasLeader ~= leader
      or p.tier ~= model.tier
      or p.look ~= lookVersion
    then
      p.x, p.y, p.w, p.h, p.raid, p.hasLeader, p.tier, p.look = c.x, c.y, w, h, raid, leader, model.tier, lookVersion
      fit(p, c.x, c.y, w, h, raid, leader)
      styleLabel(p.name, model.tier == "duo" and "body" or "small", look)
      styleLabel(p.number, "small", look)
    end
    local alpha = c.far and FAR_ALPHA or 1
    for _, part in ipairs(p.dimmed) do
      set(part, "alpha", alpha)
    end
    local dead = c.state == "dead"
    set(p.border, "hidden", false)
    set(p.border, "rgb", dead and COLOURS.healthTrack or c.state == "low" and COLOURS.highlight or COLOURS.border)
    set(p.track, "hidden", false)
    set(p.track, "rgb", c.fill == nil and IDLE or COLOURS.healthTrack)
    local filled = c.fill and math.floor((w - 2) * c.fill + 0.5) or 0
    set(p.fill, "hidden", filled == 0)
    if filled > 0 then
      size(p.fill, filled, h - 2)
    end
    set(p.dashes, "hidden", not dead)
    if dead and (p.dashW ~= w or p.dashH ~= h) then
      p.dashW, p.dashH = w, h
      draw.dashedBox(p.dashes, w, h, 1, DEAD_EDGE)
    end
    set(p.name, "hidden", false)
    set(p.name, "content", c.name)
    set(p.number, "hidden", c.text == nil)
    if c.text ~= nil then
      set(p.number, "content", c.text)
    end
    set(p.leader, "hidden", not leader)
    if leader then
      draw.icon(p.leader, c.leader)
    end
    set(p.edge, "hidden", false)
  end

  function grid.update(model)
    set(layer, "hidden", model.hidden)
    if model.hidden then
      current = NO_CELLS
      if hover.index ~= nil then
        tooltip.hide()
      end
      return false
    end
    current = model.cells
    for i, c in ipairs(current) do
      if cells[i] == nil then
        cells[i] = buildCell(layer)
        hover.add(cells[i])
      end
      show(cells[i], c, model)
    end
    for i = #current + 1, #cells do
      draw.hideAll(cells[i].all, true)
    end
    set(note, "hidden", not model.closed)
    pos(note, model.x, model.y + model.height + 2)
    size(layer, math.max(model.boxW, model.x + NOTE_W), model.boxH + 2 + NOTE_H)
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    local moved = bounds.x ~= model.x or bounds.y ~= model.y or bounds.w ~= model.width or bounds.h ~= model.height
    bounds.x, bounds.y, bounds.w, bounds.h = model.x, model.y, model.width, model.height
    return moved
  end

  -- Each shown cell's screen box as { x, y, w, h } by its member's row in the group window, false for a row
  -- with no cell, or nil while the grid shows none. The list and its boxes are reused between calls.
  local rowBoxes, boxPool = {}, {}
  function grid.rowBoxes()
    if current == NO_CELLS then
      return nil
    end
    local left, top = hudparts.screenPos(layer, 0, 0)
    for row = 1, #rowBoxes do
      rowBoxes[row] = false
    end
    for i, c in ipairs(current) do
      local box = boxPool[i] or {}
      boxPool[i] = box
      box.x, box.y, box.w, box.h = left + c.x, top + c.y, cells[i].w, cells[i].h
      for row = #rowBoxes + 1, c.row - 1 do
        rowBoxes[row] = false
      end
      rowBoxes[c.row] = box
    end
    return rowBoxes
  end

  -- Takes a src/style look for the cells' fonts, text and fill colour. The bounds never change with it.
  function grid.setLook(newLook)
    if newLook ~= look then
      look = newLook
      lookVersion = lookVersion + 1
    end
    return false
  end

  return grid
end

return partyframe

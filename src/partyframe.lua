-- The party grid: one cell per group member from a src/party model, each a lifepoints fill in its group size's colour
-- and the HUD's bar texture, with the member's name and their lifepoints as a number where its group size's labels put
-- them, their tag and the leader's icon. Raid cells are one line of tag, name and icon. Cells take no clicks, and
-- hovering one shows the member's name, lifepoints and role.
local partyframe = {}

local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local party = require("src/party")
local style = require("src/style")

local set = draw.set
local pos = draw.pos
local size = draw.size
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

-- The track of a cell whose lifepoints are unknown, the base tank tag's gold, and a dead cell's dashes.
local IDLE = 0x2c3138
local GOLD = COLOURS.adrenaline
local DEAD_EDGE = draw.opaque(COLOURS.dimText)
-- A tag's height, its width at up to two characters in a cell and in a Raid cell, the width of one of its
-- characters and of the padding round them in a cell and in a Raid cell, and the leader icon's size.
local TAG_H = 13
local TAG_W = 20
local RAID_TAG_W = 16
local TAG_CHAR_W = 7
local TAG_PAD = 6
-- A character's width in a name or number, as a share of its text size.
local CHAR_W = 0.7
local RAID_TAG_PAD = 2
local LEADER = 12
-- The opacity of a cell whose member is out of view.
local FAR_ALPHA = 0.45
-- The "Group window closed" line under the grid.
local NOTE_W = 160
local NOTE_H = 14
local NO_CELLS = {}

-- The part of a tag a w wide cell shows: as many characters as fit in half its width, and never fewer than two.
-- The hover gives the whole tag.
local function shownTag(tag, w, raid)
  return tag:sub(1, math.max(2, (w // 2 - (raid and RAID_TAG_PAD or TAG_PAD)) // TAG_CHAR_W))
end

-- The width of a tag's box: TAG_W, or RAID_TAG_W in a Raid cell, at up to two characters, and wider for more.
local function tagWidth(tag, raid)
  if raid then
    return math.max(RAID_TAG_W, TAG_CHAR_W * #tag + RAID_TAG_PAD)
  end
  return math.max(TAG_W, TAG_CHAR_W * #tag + TAG_PAD)
end

-- Gives a label font and the text colour and shadow of look, a tier's in a src/style look, or rgb in place of its
-- colour, with the font's own outline when that wants one and the font has it. dark draws Auto's dark text, plain.
local function styleLabel(label, font, look, dark, rgb)
  set(label, "font", id.Font[look.outline and not dark and style.outlineFont(font) or font])
  set(label, "rgb", dark and style.DARK_TEXT or rgb or look.text)
  set(label, "isShadowed", look.shadow and not dark)
end

-- Whether a fill of a w wide cell reaches past content in text of points size in a label's box, { x, w, column }
-- from the cell's left edge, aligned to its column.
local function covers(fill, w, box, content, points)
  local textW = #content * points * CHAR_W
  local right = box.x + box.w
  if box.column == 0 then
    right = box.x + textW
  elseif box.column == 1 then
    right = box.x + (box.w + textW) / 2
  end
  return fill ~= nil and fill >= math.min(1, right / w)
end

-- Each of tier id's labels' resolved style by id in look, a src/style look, as cells over the rows of the game's group
-- window when overRows, or in the grid: { setting, font, points, rgb }.
local function resolve(look, tier, overRows)
  local own = look.party[tier]
  local out = {}
  for labelID, setting in pairs(own.labels) do
    local role = overRows and "small" or style.partyRole(tier, labelID)
    out[labelID] = {
      setting = setting,
      font = labels.font(setting, look, role, own.family),
      points = labels.points(setting, look, role),
      rgb = labels.rgb(setting.colour),
    }
  end
  return out
end

-- One cell's components on layer, hidden, in stacking order. edge is a transparent cover that takes the hover.
local function buildCell(layer)
  local p = {}
  p.border = rect(layer, COLOURS.border, 0, 0, 0, 0)
  p.track = rect(layer, COLOURS.healthTrack, 0, 0, 0, 0)
  p.fill = draw.bar(layer, style.FRAME_COLOURS.party, COLOURS.healthTrack, 0, 0, 0, 0)
  p.dashes = draw.new(ui.Canvas, layer)
  p.name = draw.text(layer, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.number = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.tagEdge = rect(layer, COLOURS.text, 0, 0, 0, 0)
  p.tagFace = rect(layer, COLOURS.border, 0, 0, 0, 0)
  p.tagText = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  set(p.tagText, "isShadowed", false)
  p.leader = draw.new(ui.Sprite, layer)
  size(p.leader, LEADER, LEADER)
  p.edge = rect(layer, COLOURS.border, 0, 0, 0, 0)
  set(p.edge, "alpha", 0)
  p.tagParts = { p.tagEdge, p.tagFace, p.tagText }
  -- Every part a far cell dims, and every part.
  p.dimmed = { p.border, p.track, p.dashes, p.name, p.number, p.leader, table.unpack(p.tagParts) }
  for _, part in ipairs(p.fill.parts) do
    p.dimmed[#p.dimmed + 1] = part
  end
  p.all = { p.edge, table.unpack(p.dimmed) }
  draw.hideAll(p.all, true)
  return p
end

-- Places a label as its resolved style r says in the box bx, by, bw, bh, a cell's at x, its spot as tall as spotH and
-- padY in from the box's top and bottom, and returns its box from the cell's left edge, { x, w, column }.
local function placeLabel(label, r, x, bx, by, bw, bh, spotH, padY)
  local lx, _, lw, _, column =
    hudparts.placeLabel(label, r.setting, { w = bw, h = spotH, padX = 0, padY = padY }, bx, by, bw, bh)
  return { x = lx - x, w = lw, column = column }
end

-- Fits a cell's parts to a w by h box at x, y with its labels' resolved styles name and number, noting where its name
-- and number sit. A cell's name has the top half and its number the bottom half, between the tag bottom left and the
-- leader icon bottom right, by default the name over the number; a Raid cell puts tag, name and icon on one line.
local function fit(p, x, y, w, h, raid, tagW, leader, name, number)
  pos(p.border, x, y)
  size(p.border, w, h)
  pos(p.track, x + 1, y + 1)
  size(p.track, w - 2, h - 2)
  p.fill.setBox(x + 1, y + 1, w - 2, h - 2)
  pos(p.dashes, x, y)
  size(p.dashes, w, h)
  pos(p.edge, x, y)
  size(p.edge, w, h)
  local tagY = raid and y + (h - TAG_H) // 2 or y + h - 1 - TAG_H
  pos(p.tagEdge, x + 1, tagY)
  size(p.tagEdge, tagW, TAG_H)
  pos(p.tagFace, x + 2, tagY + 1)
  size(p.tagFace, tagW - 2, TAG_H - 2)
  pos(p.tagText, x + 1, tagY)
  size(p.tagText, tagW, TAG_H)
  if raid then
    local left = tagW > 0 and tagW + 3 or 3
    local nameW = w - left - (leader and LEADER + 5 or 3)
    p.nameBox = placeLabel(p.name, name, x, x + left, y + 1, nameW, h - 2, h - 2, 0)
    pos(p.leader, x + w - 3 - LEADER, y + (h - LEADER) // 2)
    return
  end
  local half = (h - 2) // 2
  p.nameBox = placeLabel(p.name, name, x, x + 2, y + 1, w - 4, h - 2, half, 1)
  -- The number sits between the tag's slot and the icon's, which match unless the tag is a wide one.
  local left = math.max(TAG_W + 2, tagW + 2)
  local right = tagW > TAG_W and LEADER + 6 or TAG_W + 2
  p.numberBox = placeLabel(p.number, number, x, x + left, y + 1, w - left - right, h - 2, h - 3 - half, 1)
  pos(p.leader, x + w - 3 - LEADER, y + h - 3 - LEADER)
end

-- The grid on root, hidden until a model shows it. tooltip is a src/tooltip. Returns { layer, bounds, update(model),
-- hovered(), cornerOf(name), rowBoxes(), setLook(look) }: update draws a src/party model, building each cell the first
-- time the group reaches it and hiding the cells past the group's size, and returns whether the bounds changed. bounds
-- is the shown grid's box inside the layer, which is sized to the largest grid so the corner the grid grows from stays
-- put. It is kept from the last group shown so edit mode can place the grid with no group, and is a Party row of five
-- until there is one.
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
  -- Counts looks, so a cell refits and restyles on its next draw after one, and each tier's resolved labels in the
  -- look, by tier id with "Rows" after it over the game's group window, as first drawn.
  local lookVersion = 0
  local resolved = {}

  local function showTooltip(i)
    local c = current[i]
    if c == nil then
      tooltip.hide()
      return
    end
    local p = cells[i]
    local x, y = hudparts.screenPos(layer, p.x, p.y)
    tooltip.show({ title = c.name, left = c.role, right = c.lifepoints }, x, y, p.h, p.w)
  end

  local hover = tooltip.hover({}, showTooltip)

  -- Draws cell model c of model on parts p. Every write skips an unchanged value.
  local function show(p, c, model)
    local w, h, raid = model.w, model.h, model.raid
    local tag = c.tag and shownTag(c.tag, w, raid)
    local tagW = tag and tagWidth(tag, raid) or 0
    local leader = c.leader ~= nil
    local own = look.party[model.tier]
    local key = model.overRows and model.tier .. "Rows" or model.tier
    resolved[key] = resolved[key] or resolve(look, model.tier, model.overRows)
    local name, number = resolved[key].name, resolved[key].number
    local refit = p.x ~= c.x
      or p.y ~= c.y
      or p.w ~= w
      or p.h ~= h
      or p.raid ~= raid
      or p.tagW ~= tagW
      or p.hasLeader ~= leader
      or p.tier ~= model.tier
      or p.overRows ~= model.overRows
      or p.look ~= lookVersion
    if refit then
      p.x, p.y, p.w, p.h, p.raid, p.tagW, p.hasLeader, p.tier, p.overRows, p.look =
        c.x, c.y, w, h, raid, tagW, leader, model.tier, model.overRows, lookVersion
      fit(p, c.x, c.y, w, h, raid, tagW, leader, name, number)
      p.fill.setColour(own.rgb)
      p.fill.setTexture(look.texture)
    end
    local nameDark = own.bright and name.rgb == nil and covers(c.fill, w, p.nameBox, c.name, name.points)
    local numberDark = own.bright
      and number.rgb == nil
      and c.text ~= nil
      and p.numberBox ~= nil
      and covers(c.fill, w, p.numberBox, c.text, number.points)
    if refit or p.nameDark ~= nameDark or p.numberDark ~= numberDark then
      p.nameDark, p.numberDark = nameDark, numberDark
      styleLabel(p.name, name.font, own, nameDark, name.rgb)
      styleLabel(p.number, number.font, own, numberDark, number.rgb)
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
    p.fill.setFill(c.fill)
    set(p.dashes, "hidden", not dead)
    if dead and (p.dashW ~= w or p.dashH ~= h) then
      p.dashW, p.dashH = w, h
      draw.dashedBox(p.dashes, w, h, 1, DEAD_EDGE)
    end
    set(p.name, "hidden", not name.setting.on)
    set(p.name, "content", c.name)
    set(p.number, "hidden", c.text == nil or not number.setting.on)
    if c.text ~= nil then
      set(p.number, "content", c.text)
    end
    draw.hideAll(p.tagParts, tag == nil)
    if tag ~= nil then
      local gold = c.tag == party.BASE_TANK
      set(p.tagEdge, "rgb", gold and GOLD or COLOURS.text)
      set(p.tagFace, "rgb", gold and GOLD or COLOURS.border)
      set(p.tagText, "rgb", gold and style.DARK_TEXT or COLOURS.text)
      set(p.tagText, "content", tag)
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

  -- The name of the member whose cell the mouse is over, or nil.
  function grid.hovered()
    local c = hover.over and current[hover.over]
    return c and c.name
  end

  -- The screen place of the top right corner of the cell of the member called name, or nil with no such cell.
  function grid.cornerOf(name)
    for i, c in ipairs(current) do
      if c.name == name then
        local left, top = hudparts.screenPos(layer, 0, 0)
        return left + c.x + cells[i].w, top + c.y
      end
    end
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

  -- Takes a src/style look for each group size's colours and text, and the fill texture. The bounds never change
  -- with it.
  function grid.setLook(newLook)
    if newLook ~= look then
      look = newLook
      lookVersion = lookVersion + 1
      resolved = {}
    end
    return false
  end

  return grid
end

return partyframe

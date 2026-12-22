-- The party grid: one cell per group member from a src/party model, each a lifepoints fill in its group size's colour
-- and the HUD's bar texture, with the member's name and their lifepoints as a number where its group size's labels put
-- them, their tags in or round it and the leader's icon. A low Raid cell is one line of tags, name and icon. Cells take
-- no clicks, and hovering one shows the member's name, lifepoints and every tag. Tags draw over every cell, as those
-- outside their own can reach the next.
local partyframe = {}

local draw = require("src/draw")
local highlight = require("src/highlight")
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

-- The track of a cell whose lifepoints are unknown, the base tank tag's gold, a dead cell's dashes and a low cell's
-- border.
local IDLE = 0x2c3138
local GOLD = COLOURS.adrenaline
local DEAD_EDGE = draw.opaque(COLOURS.dimText)
local LOW_EDGE = draw.opaque(COLOURS.highlight)
-- The width kept each side of a number for a tag and the leader's icon, so it sits in the middle beside a narrow tag,
-- the space between a cell's tags and its labels, and the leader icon's size.
local SLOT_W = 20
local BESIDE = 2
local LEADER = 12
-- A character's width in a name or number, as a share of its text size.
local CHAR_W = 0.7
-- The opacity of a cell whose member is out of view.
local FAR_ALPHA = 0.45
-- The "Group window closed" line under the grid.
local NOTE_W = 160
local NOTE_H = 14
local NO_CELLS = {}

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
  p.mark = draw.new(ui.Canvas, layer)
  p.name = draw.text(layer, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.number = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.leader = draw.new(ui.Sprite, layer)
  size(p.leader, LEADER, LEADER)
  p.edge = rect(layer, COLOURS.border, 0, 0, 0, 0)
  set(p.edge, "alpha", 0)
  -- Each tag's parts, built the first time the cell has that many.
  p.tags = {}
  -- Every part a far cell dims, and every part.
  p.dimmed = { p.border, p.track, p.mark, p.name, p.number, p.leader }
  for _, part in ipairs(p.fill.parts) do
    p.dimmed[#p.dimmed + 1] = part
  end
  p.all = { p.edge, table.unpack(p.dimmed) }
  draw.hideAll(p.all, true)
  return p
end

-- Draws state's mark just inside the black edge of the cell at p, w by h within it: dashes for "dead", a border for
-- "low", or none for nil. Painted only for another state or size.
local function showMark(p, state, w, h)
  set(p.mark, "hidden", state == nil)
  if state == nil or p.marked == state and p.markW == w and p.markH == h then
    return
  end
  p.marked, p.markW, p.markH = state, w, h
  if state == "dead" then
    draw.dashedBox(p.mark, w, h, 1, DEAD_EDGE)
  else
    p.mark:Clear()
    highlight.frame(p.mark, 0, 0, w, h, 1, LOW_EDGE)
  end
end

-- Places a label as its resolved style r says in the box bx, by, bw, bh, a cell's at x, its spot as tall as spotH and
-- padY in from the box's top and bottom, and returns its box from the cell's left edge, { x, w, column }.
local function placeLabel(label, r, x, bx, by, bw, bh, spotH, padY)
  -- The smallest cell with the largest tags leaves its labels no room.
  bw, bh, spotH = math.max(0, bw), math.max(0, bh), math.max(0, spotH)
  local lx, _, lw, _, column =
    hudparts.placeLabel(label, r.setting, { w = bw, h = spotH, padX = 0, padY = padY }, bx, by, bw, bh)
  return { x = lx - x, w = lw, column = column }
end

-- The parts of a cell's i-th tag, a face inside an edge with its text, built on layer the first time it is needed.
local function tagParts(p, layer, i)
  local tag = p.tags[i]
  if tag == nil then
    tag = {
      edge = rect(layer, COLOURS.text, 0, 0, 0, 0),
      face = rect(layer, COLOURS.border, 0, 0, 0, 0),
      text = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0),
    }
    set(tag.text, "isShadowed", false)
    tag.parts = { tag.edge, tag.face, tag.text }
    p.tags[i] = tag
    for _, part in ipairs(tag.parts) do
      p.dimmed[#p.dimmed + 1] = part
      p.all[#p.all + 1] = part
    end
  end
  return tag
end

-- Draws tags, a src/tagplaces set, round the cell at p, its text in font, and hides the cell's other tags. The base
-- tank's is gold with dark text.
local function fitTags(p, layer, tags, font)
  for i, model in ipairs(tags or NO_CELLS) do
    local tag = tagParts(p, layer, i)
    local x, y, gold = p.x + model.x, p.y + model.y, model.tag == party.BASE_TANK
    pos(tag.edge, x, y)
    size(tag.edge, model.w, model.h)
    pos(tag.face, x + 1, y + 1)
    size(tag.face, model.w - 2, model.h - 2)
    pos(tag.text, x, y)
    size(tag.text, model.w, model.h)
    set(tag.edge, "rgb", gold and GOLD or COLOURS.text)
    set(tag.face, "rgb", gold and GOLD or COLOURS.border)
    set(tag.text, "rgb", gold and style.DARK_TEXT or COLOURS.text)
    set(tag.text, "font", font)
    set(tag.text, "content", model.text)
  end
  for i = tags and #tags + 1 or 1, #p.tags do
    draw.hideAll(p.tags[i].parts, true)
  end
end

-- Whether tags, a set or nil, sits in the middle column inside its cell.
local function inMiddle(tags)
  return tags ~= nil and tags.place.side == nil and tags.place.col == 1
end

-- How far tags, a set inside a w wide cell or nil, reaches in from the cell's left and right edges beside a label in
-- row, 0 to 2, of the cell, or nil for a cell of one line. A single line of tags at the top or bottom clears the labels
-- in the other rows, and tags in the middle column reach in from neither edge.
local function reach(tags, w, row)
  local place = tags and tags.place
  if place == nil or place.side ~= nil or place.col == 1 then
    return 0, 0
  end
  if row ~= nil and tags.tall == 1 and place.row ~= 1 and place.row ~= row then
    return 0, 0
  end
  return place.col == 0 and tags.x + tags.w or 0, place.col == 2 and w - tags.x or 0
end

-- The row, 0 to 2, a label's setting places it in.
local function rowOf(r)
  return (r.setting.place - 1) // 3
end

-- The top and bottom of the part of an h tall cell that tags in its middle column leave a label in row, the cell's
-- whole height with none there.
local function clearOf(tags, h, row)
  if not inMiddle(tags) then
    return 1, h - 1
  end
  if tags.place.row == 0 or tags.place.row == 1 and row == 2 then
    return tags.y + tags.h, h - 1
  end
  return 1, tags.y
end

-- Fits a cell's parts to a w by h box at x, y with its tags, nil for none, and its labels' resolved styles name and
-- number, noting where its name and number sit. A cell's name has the top half and its number the bottom half, beside
-- the tags inside it and the leader icon bottom right, by default the name over the number, and both move clear of tags
-- in the middle column. With oneLine the tags, name and icon share one line. The icon moves to the left
-- when the tags have its corner.
local function fit(p, x, y, w, h, oneLine, tags, leader, name, number)
  pos(p.border, x, y)
  size(p.border, w, h)
  pos(p.track, x + 1, y + 1)
  size(p.track, w - 2, h - 2)
  p.fill.setBox(x + 1, y + 1, w - 2, h - 2)
  pos(p.mark, x + 1, y + 1)
  size(p.mark, w - 2, h - 2)
  pos(p.edge, x, y)
  size(p.edge, w, h)
  local _, cornerR = reach(tags, w, not oneLine and 2 or nil)
  local leaderX = cornerR > 0 and x + 3 or x + w - 3 - LEADER
  if oneLine then
    local left, right = reach(tags, w)
    left, right = left > 0 and left + BESIDE or 3, right > 0 and right + BESIDE or 3
    if inMiddle(tags) then
      right = w - tags.x + BESIDE
    elseif leader then
      left, right = cornerR > 0 and left + LEADER + 2 or left, cornerR > 0 and right or right + LEADER + 2
    end
    p.nameBox = placeLabel(p.name, name, x, x + left, y + 1, w - left - right, h - 2, h - 2, 0)
    pos(p.leader, leaderX, y + (h - LEADER) // 2)
    return
  end
  -- The labels share the height clear of the tags, or have one each with the tags between them.
  local apart = inMiddle(tags) and tags.place.row == 1
  local top, bottom = clearOf(tags, h, rowOf(name))
  local tall = bottom - top
  local nameL, nameR = reach(tags, w, rowOf(name))
  nameL, nameR = nameL > 0 and nameL + BESIDE or 2, nameR > 0 and nameR + BESIDE or 2
  p.nameBox =
    placeLabel(p.name, name, x, x + nameL, y + top, w - nameL - nameR, tall, apart and tall - 1 or tall // 2, 1)
  top, bottom = clearOf(tags, h, rowOf(number))
  tall = bottom - top
  -- The number sits between the tags and the icon, whose sides match unless the tags are wide.
  local left, right = reach(tags, w, rowOf(number))
  local wide = math.max(left, right) > SLOT_W + 1
  left = (left > SLOT_W + 1 and left - 1 or wide and LEADER + 4 or SLOT_W) + BESIDE
  right = (right > SLOT_W + 1 and right - 1 or wide and LEADER + 4 or SLOT_W) + BESIDE
  p.numberBox =
    placeLabel(p.number, number, x, x + left, y + top, w - left - right, tall, apart and tall - 1 or (tall - 1) // 2, 1)
  pos(p.leader, leaderX, y + h - 3 - LEADER)
end

-- The grid on root, hidden until a model shows it. tooltip is a src/tooltip. Returns { layer, bounds, update(model),
-- hovered(), cornerOf(name), rowBoxes(), setLook(look) }: update draws a src/party model, building each cell the first
-- time the group reaches it and hiding the cells past the group's size, and returns whether the bounds or origin
-- changed. bounds is the shown cells' box from where the grid is placed, which stays put as the group grows and takes
-- tags. It is kept from the last group shown so edit mode can place the grid with no group, and is a Party column of
-- five until there is one.
function partyframe.create(root, tooltip)
  local layer = draw.new(ui.Layer, root)
  local under, over = draw.new(ui.Layer, layer), draw.new(ui.Layer, layer)
  local note = draw.text(under, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, NOTE_W, NOTE_H)
  set(note, "content", "Group window closed")
  set(note, "hidden", true)
  set(layer, "hidden", true)
  local tier = party.TIER_DEFAULTS.party
  local bounds = { x = 0, y = 0, w = tier.w, h = 5 * (tier.h + party.GAP) - party.GAP }
  -- origin is the point of the layer its place is, which moves in as the layer makes room for tags outside the cells.
  local origin = { x = 0, y = 0 }
  local grid = { layer = layer, bounds = bounds, origin = origin }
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
    local w, h, oneLine = model.w, model.h, model.oneLine
    local leader = c.leader ~= nil
    local own = look.party[model.tier]
    local key = model.overRows and model.tier .. "Rows" or model.tier
    resolved[key] = resolved[key] or resolve(look, model.tier, model.overRows)
    local name, number = resolved[key].name, resolved[key].number
    local refit = p.x ~= c.x
      or p.y ~= c.y
      or p.w ~= w
      or p.h ~= h
      or p.oneLine ~= oneLine
      or p.tagSet ~= c.tags
      or p.hasLeader ~= leader
      or p.tier ~= model.tier
      or p.overRows ~= model.overRows
      or p.look ~= lookVersion
    if refit then
      p.x, p.y, p.w, p.h, p.oneLine, p.tagSet, p.hasLeader, p.tier, p.overRows, p.look =
        c.x, c.y, w, h, oneLine, c.tags, leader, model.tier, model.overRows, lookVersion
      fit(p, c.x, c.y, w, h, oneLine, c.tags, leader, name, number)
      fitTags(p, over, c.tags, id.Font[own.tagFont])
      p.fill.setColour(own.rgb)
      p.fill.setTexture(look.texture)
    end
    if refit or p.named ~= c.name then
      p.named, p.shownName = c.name, labels.cut(c.name, p.nameBox.w, name.points)
    end
    local nameDark = own.bright and name.rgb == nil and covers(c.fill, w, p.nameBox, p.shownName, name.points)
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
    set(p.border, "hidden", false)
    set(p.track, "hidden", false)
    set(p.track, "rgb", c.fill == nil and IDLE or COLOURS.healthTrack)
    p.fill.setFill(c.fill)
    showMark(p, c.state, w - 2, h - 2)
    set(p.name, "hidden", not name.setting.on)
    set(p.name, "content", p.shownName)
    set(p.number, "hidden", c.text == nil or not number.setting.on)
    if c.text ~= nil then
      set(p.number, "content", c.text)
    end
    for i = 1, c.tags and #c.tags or 0 do
      draw.hideAll(p.tags[i].parts, false)
    end
    set(p.leader, "hidden", not leader)
    if leader then
      draw.icon(p.leader, c.leader)
    end
    set(p.edge, "hidden", false)
  end

  function grid.update(model)
    set(layer, "hidden", model.hidden)
    current = model.cells or NO_CELLS
    -- The client sends no leave for a cell that hides under the mouse, as when a member leaves or the world map opens.
    if hover.over ~= nil and (current[hover.over] == nil or layer.hidden) then
      hover.over = nil
    end
    if model.hidden then
      if hover.index ~= nil then
        tooltip.hide()
      end
      return false
    end
    for i, c in ipairs(current) do
      if cells[i] == nil then
        cells[i] = buildCell(under)
        hover.add(cells[i])
      end
      show(cells[i], c, model)
    end
    for i = #current + 1, #cells do
      draw.hideAll(cells[i].all, true)
    end
    set(note, "hidden", not model.closed)
    pos(note, model.x, model.y + model.height + 2)
    for _, each in ipairs({ layer, under, over }) do
      size(each, math.max(model.boxW, model.x + NOTE_W), model.boxH + 2 + NOTE_H)
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    local x, y = model.x - model.originX, model.y - model.originY
    local moved = bounds.x ~= x or bounds.y ~= y or bounds.w ~= model.width or bounds.h ~= model.height
    moved = moved or origin.x ~= model.originX or origin.y ~= model.originY
    bounds.x, bounds.y, bounds.w, bounds.h = x, y, model.width, model.height
    origin.x, origin.y = model.originX, model.originY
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

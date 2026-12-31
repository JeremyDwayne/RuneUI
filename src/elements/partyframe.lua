-- The party grid: one cell per group member from a src/track/party model, each a lifepoints fill in its group size's
-- colour and texture, with the leader's icon, and the member's name and their lifepoints as a number where its group
-- size's labels put them. A low Raid cell is one line. Tags draw over every cell, as those outside their own can reach
-- the next, and cover what is under them, which never moves for them. Cells take no clicks, and hovering one shows the
-- member's name, every tag and their lifepoints, or what the game's group window says of one who is offline or on
-- another world.
local partyframe = {}

local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local fillbar = require("src/ui/fillbar")
local hudparts = require("src/elements/hudparts")
local id = require("src/data/gameids")
local outerborder = require("src/settings/outerborder")
local paint = require("src/ui/paint")
local party = require("src/track/party")
local style = require("src/settings/style")
local textfit = require("src/lib/textfit")

local set = draw.set
local pos = draw.pos
local size = draw.size
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK

-- The track of a cell whose lifepoints are unknown, the base tank tag's gold, a dead cell's dashes and a low cell's
-- border, and either over bright missing health.
local IDLE = 0x2c3138
local GOLD = COLOURS.adrenaline
local DEAD_EDGE = draw.opaque(COLOURS.dimText)
local LOW_EDGE = draw.opaque(COLOURS.highlight)
local DARK_EDGE = draw.opaque(colour.DARK_TEXT)
-- The space at the sides of a cell's labels, and the leader icon's size.
local PAD = 2
local LEADER = 12
-- The opacity of a cell whose member is out of view.
local FAR_ALPHA = 0.45
-- The "Group window closed" line under the grid.
local NOTE_W = 160
local NOTE_H = 14
local NO_CELLS = {}

-- Gives a label font and the text colour and shadow of look, a tier's in a src/settings/style look, or rgb in place
-- of its colour, with the font's own outline when that wants one and the font has it. dark draws Auto's dark text,
-- plain.
local function styleLabel(label, font, look, dark, rgb)
  set(label, "font", id.Font[look.outline and not dark and draw.outlineFont(label, font) or font])
  set(label, "rgb", dark and colour.DARK_TEXT or rgb or look.text)
  set(label, "isShadowed", look.shadow and not dark)
end

-- Whether Auto draws content dark over the cell at p, w wide and filled to fill, in text of points size in a label's
-- box, { x, w, column } from the cell's left edge, aligned to its column.
local function darkOver(p, fill, w, box, content, points)
  local textW = textfit.width(content, points)
  local left = box.x + (box.w - textW) * box.column / 2
  return hudparts.darkText(p, fill, math.max(0, left / w), math.min(1, (left + textW) / w))
end

-- Each of tier id's labels' hudparts.resolve style by id in look, a src/settings/style look, as cells over the rows
-- of the game's group window when overRows, or in the grid.
local function resolve(look, tier, overRows)
  local own = look.party[tier]
  local out = {}
  for labelID, setting in pairs(own.labels) do
    local role = overRows and "small" or style.partyRole(tier, labelID)
    out[labelID] = hudparts.resolve(setting, look, role, own.family)
  end
  return out
end

-- One cell's components on layer, hidden, in stacking order, the leader's icon under the labels, which stay readable
-- over it. edge is a transparent cover that takes the hover.
local function buildCell(layer)
  local p = {}
  p.border = boxborder.create(layer)
  p.track = rect(layer, COLOURS.healthTrack, 0, 0, 0, 0)
  p.fill = fillbar.create(layer, style.FRAME_COLOURS.party, COLOURS.healthTrack, 0, 0, 0, 0)
  p.border.cover()
  p.mark = draw.new(ui.Canvas, layer)
  p.leader = draw.new(ui.Sprite, layer)
  size(p.leader, LEADER, LEADER)
  p.name = draw.text(layer, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.number = draw.text(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  p.edge = rect(layer, COLOURS.border, 0, 0, 0, 0)
  set(p.edge, "alpha", 0)
  -- Each tag's parts, built the first time the cell has that many.
  p.tags = {}
  -- Every part a far cell dims, and every part.
  p.dimmed = { p.track, p.mark, p.name, p.number, p.leader }
  for _, parts in ipairs({ p.border.parts, p.fill.parts }) do
    table.move(parts, 1, #parts, #p.dimmed + 1, p.dimmed)
  end
  p.all = { p.edge, table.unpack(p.dimmed) }
  draw.hideAll(p.all, true)
  return p
end

-- Draws state's mark just inside the border of the cell at p, w by h within it: dashes for "dead", a border for
-- "low", or none for nil, dark over missing health too bright for a light one. Painted only for another state, size or
-- edge.
local function showMark(p, state, w, h)
  set(p.mark, "hidden", state == nil)
  if state == nil then
    return
  end
  local edge = colour.dark(p.missingRgb) and DARK_EDGE or state == "dead" and DEAD_EDGE or LOW_EDGE
  if not draw.stale(p.mark, state, w, h, edge) then
    return
  end
  if state == "dead" then
    p.mark:Clear()
    paint.dashedBox(p.mark, 0, 0, w, h, 1, edge)
  else
    p.mark:Clear()
    paint.frame(p.mark, 0, 0, w, h, 1, edge)
  end
end

-- Places a label of the cell at p as its resolved style r says inside the cell's border, its spot as tall as spotH and
-- padY in from the top and bottom. Returns { x, w, column } from the cell's left edge.
local function placeLabel(p, label, r, spotH, padY)
  local w = p.w - 2 * PAD
  local spot = { w = w, h = spotH, padX = 0, padY = padY }
  local x, labelW, column = hudparts.placeLabel(label, r.setting, spot, p.x + PAD, p.y + 1, w, p.h - 2)
  return { x = x - p.x, w = labelW, column = column }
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

-- Draws tags, a src/lib/tagplaces set, round the cell at p, its text in font, and hides the cell's other tags. The
-- base tank's is gold with dark text.
local function fitTags(p, layer, tags, font)
  local edge = draw.px(layer, 1)
  for i, model in ipairs(tags or NO_CELLS) do
    local tag = tagParts(p, layer, i)
    local x, y, gold = p.x + model.x, p.y + model.y, model.tag == party.BASE_TANK
    pos(tag.edge, x, y)
    size(tag.edge, model.w, model.h)
    pos(tag.face, x + edge, y + edge)
    size(tag.face, model.w - 2 * edge, model.h - 2 * edge)
    pos(tag.text, x, y)
    size(tag.text, model.w, model.h)
    set(tag.edge, "rgb", gold and GOLD or COLOURS.text)
    set(tag.face, "rgb", gold and GOLD or COLOURS.border)
    set(tag.text, "rgb", gold and colour.DARK_TEXT or COLOURS.text)
    set(tag.text, "font", font)
    set(tag.text, "content", model.text)
  end
  for i = tags and #tags + 1 or 1, #p.tags do
    draw.hideAll(p.tags[i].parts, true)
  end
end

-- Fits the parts of the cell at p to its box, in border, with its labels' resolved styles name and number, and notes
-- where they sit: the name in the top half and the number in the bottom half, or in a cell of one line the name alone,
-- and the leader's icon at the right of the last line.
local function fit(p, name, number, border)
  local x, y, w, h = p.x, p.y, p.w, p.h
  local inset = p.border.place(x, y, w, h, border)
  p.innerW, p.innerH = w - 2 * inset, h - 2 * inset
  for _, part in ipairs({ p.track, p.mark }) do
    pos(part, x + inset, y + inset)
    size(part, p.innerW, p.innerH)
  end
  p.fill.setBox(x + inset, y + inset, p.innerW, p.innerH)
  pos(p.edge, x, y)
  size(p.edge, w, h)
  local leaderX, tall = x + w - 3 - LEADER, h - 2
  if p.oneLine then
    p.nameBox = placeLabel(p, p.name, name, tall, 0)
    pos(p.leader, leaderX, y + (h - LEADER) // 2)
    return
  end
  p.nameBox = placeLabel(p, p.name, name, tall // 2, 1)
  p.numberBox = placeLabel(p, p.number, number, (tall - 1) // 2, 1)
  pos(p.leader, leaderX, y + h - 3 - LEADER)
end

-- The grid on root, hidden until a model shows it, with tooltip, a src/ui/tooltip, for its cells. bounds is the shown
-- cells' box from where the grid is placed, which stays put as the group grows and takes tags. It is kept from the
-- last group shown, or is a Party column of five, so edit mode can place the grid with no group.
function partyframe.create(root, tooltip)
  local layer = draw.new(ui.Layer, root)
  local under, over = draw.new(ui.Layer, layer), draw.new(ui.Layer, layer)
  local note = draw.text(under, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, NOTE_W, NOTE_H)
  set(note, "content", "Group window closed")
  set(note, "hidden", true)
  set(layer, "hidden", true)
  local tier = party.TIER_DEFAULTS.party
  local bounds = { x = 0, y = 0, w = tier.w, h = 5 * (tier.h + party.GAP) - party.GAP }
  -- The origin moves in as the layer makes room for tags outside the cells.
  -- tier is the id of the size shown or last shown, whose border the grid has. Over the game's own window, which has a
  -- border, that is nil.
  local grid = { layer = layer, bounds = bounds, origin = { x = 0, y = 0 }, tier = "party" }
  local cells = {}
  local current, cellW = NO_CELLS, nil
  local look = DEFAULT_LOOK
  -- Each tier's resolved labels in the look, by tier id with "Rows" after it over the game's group window, as first
  -- drawn.
  local resolved = {}

  local function showTooltip(i)
    local c = current[i]
    if c == nil then
      tooltip.hide()
      return
    end
    local p = cells[i]
    tooltip.show({ title = c.name, left = c.role, right = c.away or c.lifepoints }, layer, p.x, p.y, p.h, p.w)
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
    local refit = draw.stale(p.track, c.x, c.y, w, h, oneLine, c.tags, model.tier, model.overRows, look)
    if refit then
      p.x, p.y, p.w, p.h = draw.snap(under, c.x, c.y, w, h)
      p.oneLine = oneLine
      fit(p, name, number, own.border)
      fitTags(p, over, c.tags, id.Font[own.tagFont])
      p.fill.setShading(look.shading)
      p.fill.setTexture(own.texture, own.textureStrength)
    end
    if refit or p.named ~= c.name then
      p.named, p.shownName = c.name, textfit.cut(c.name, p.nameBox.w, name.points)
    end
    if refit or p.text ~= c.text then
      -- The words of a member who is away may be too wide for the cell, where a number never is.
      local wide = c.away and p.numberBox and c.text and textfit.cut(c.text, p.numberBox.w, number.points) ~= c.text
      p.text, p.shownText = c.text, wide and "Far" or c.text
    end
    local left, missing = style.healthRgb(own.rgb, own.health, c.fill)
    hudparts.colourHealth(p, p.fill, p.track, left, missing, own.auto)
    local nameDark = name.rgb == nil and darkOver(p, c.fill, w, p.nameBox, p.shownName, name.points)
    local numberDark = number.rgb == nil
      and c.text ~= nil
      and p.numberBox ~= nil
      and darkOver(p, c.fill, w, p.numberBox, p.shownText, number.points)
    if refit or p.nameDark ~= nameDark or p.numberDark ~= numberDark then
      p.nameDark, p.numberDark = nameDark, numberDark
      styleLabel(p.name, name.font, own, nameDark, name.rgb)
      styleLabel(p.number, number.font, own, numberDark, number.rgb)
    end
    local alpha = c.far and FAR_ALPHA or 1
    for _, part in ipairs(p.dimmed) do
      set(part, "alpha", alpha)
    end
    p.border.show(true)
    set(p.track, "hidden", false)
    set(p.track, "rgb", c.fill == nil and IDLE or p.missingRgb)
    p.fill.setFill(c.fill)
    showMark(p, c.state, p.innerW, p.innerH)
    set(p.name, "hidden", not name.setting.on)
    set(p.name, "content", p.shownName)
    set(p.number, "hidden", c.text == nil or not number.setting.on)
    if c.text ~= nil then
      set(p.number, "content", p.shownText)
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

  -- Draws a src/track/party model, building each cell the first time the group reaches it. Returns whether the bounds
  -- or origin changed.
  function grid.update(model)
    set(layer, "hidden", model.hidden)
    current = model.cells or NO_CELLS
    -- The client sends no leave for a cell that hides under the mouse, as when a member leaves or the world map
    -- opens.
    if hover.over ~= nil and (current[hover.over] == nil or layer.hidden) then
      hover.over = nil
    end
    if model.hidden then
      hover.clear()
      return false
    end
    cellW = model.w
    grid.tier = not model.overRows and model.tier or nil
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
    local outer = grid.tier and look.party[grid.tier].outer
    local clear = 2 + (outer and outerborder.reach(outer).foot or 0)
    pos(note, model.x, model.y + model.height + clear)
    for _, each in ipairs({ layer, under, over }) do
      size(each, math.max(model.boxW, model.x + NOTE_W), model.boxH + clear + NOTE_H)
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    local x, y = model.x - model.originX, model.y - model.originY
    local moved = hudparts.setBounds(grid, x, y, model.width, model.height)
    return hudparts.setOrigin(grid, model.originX, model.originY) or moved
  end

  -- Has the cells of the next model, a src/track/party one given grid.fitted, fill w, or for nil take their own width.
  function grid.fit(w)
    if w ~= grid.fitted then
      grid.fitted = w
      bounds.w = current == NO_CELLS and (w or tier.w) or bounds.w
    end
  end

  -- How wide each cell last shown is, or nil before one is.
  function grid.width()
    return cellW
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
        return hudparts.screenPos(layer, cells[i].x + cells[i].w, cells[i].y)
      end
    end
  end

  -- Each shown cell's hudparts.screenBox by its member's row in the group window, false for a row
  -- with no cell, or nil while the grid shows none. The list and its boxes are reused between calls.
  local rowBoxes, boxPool = {}, {}
  function grid.rowBoxes()
    if current == NO_CELLS then
      return nil
    end
    for row = 1, #rowBoxes do
      rowBoxes[row] = false
    end
    for i, c in ipairs(current) do
      local p = cells[i]
      boxPool[i] = hudparts.screenBox(layer, p.x, p.y, p.w, p.h, boxPool[i])
      for row = #rowBoxes + 1, c.row - 1 do
        rowBoxes[row] = false
      end
      rowBoxes[c.row] = boxPool[i]
    end
    return rowBoxes
  end

  -- Takes a src/settings/style look for each group size's colours, texture and text, and the shading. The bounds never
  -- change with it.
  function grid.setLook(newLook)
    if newLook ~= look then
      look = newLook
      resolved = {}
    end
    return false
  end

  return grid
end

return partyframe

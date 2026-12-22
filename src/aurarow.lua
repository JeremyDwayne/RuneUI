-- An aura row: up to ten buff or debuff icons gathered at one end, each with its time left and stacks, and a
-- highlight in its refresh window, or shown as a src/timerlist of bars sorted by time left.
local aurarow = {}

local draw = require("src/draw")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local style = require("src/style")
local timerbars = require("src/timerbars")
local timerlist = require("src/timerlist")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont
local screenPos = hudparts.screenPos
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- Aura rows by HUD element: which end the icons gather at, and whether they are debuffs, edged in the look's
-- debuffEdge colour. name keys the row's icon size in a src/style look's auras, and its labels' settings.
aurarow.STYLES = {
  targetDebuffs = { name = "targetDebuffs", align = "right", debuff = true, kind = "Debuff on target" },
  playerDebuffs = { name = "playerDebuffs", align = "left", debuff = true, kind = "Debuff on you" },
  upkeepBuffs = { name = "upkeepBuffs", align = "left", kind = "Buff" },
  combatBuffs = { name = "combatBuffs", align = "centre", kind = "Buff" },
}
-- What a tooltip calls a model that says its kind, as a debuff in a custom buff group does.
local KINDS = { player = aurarow.STYLES.playerDebuffs.kind, target = aurarow.STYLES.targetDebuffs.kind }
local MAX_TILES = 10
local AURA_GAP = 2
-- Room around the tiles for the highlight, which draws up to 3px outside a tile.
local AURA_MARGIN = 3
-- With bars on, each tile has a 4px bar 1px below it.
local AURA_BAR = 4
local AURA_BAR_SPACE = 5
-- Bar stripes in the refresh window: white and black runs across the bar.
local STRIPE = 3
local STRIPE_GAP = 2
-- A missing Keep up buff's icon alpha.
local MISSING_ALPHA = 0.35

-- Each label's box at points on a size pixel tile, and how far in it sits; see labels.place. The time sits along the
-- bottom and the stacks at the top right by default, each at least as tall as the text needs.
local SPOTS = {
  time = function(size, points)
    return { w = size, h = math.max(11, points) + 2, padX = 0, padY = 1 }
  end,
  stacks = function(size, points)
    return { w = size - 3, h = math.max(12, points + 2), padX = 2, padY = 1 }
  end,
}

-- Whether two rows of label boxes, as setLook builds them, place every label alike.
local function sameBoxes(a, b)
  if b == nil then
    return false
  end
  for name, box in pairs(a) do
    local other = b[name]
    if box.x ~= other.x or box.y ~= other.y or box.w ~= other.w or box.h ~= other.h or box.column ~= other.column then
      return false
    end
  end
  return true
end

-- Builds one aura tile's components, sized by fitTile: an edge, black or a debuff's look colour, round the
-- game's dark slot, with the icon over it.
local function auraTile(layer)
  local white = COLOURS.highlight
  return {
    ring = {
      rect(layer, white, 0, 0, 0, 0),
      rect(layer, white, 0, 0, 0, 0),
      rect(layer, white, 0, 0, 0, 0),
      rect(layer, white, 0, 0, 0, 0),
    },
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    slot = rect(layer, COLOURS.slot, 0, 0, 0, 0),
    icon = draw.new(ui.Sprite, layer),
    time = draw.edgedText(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0),
    stacks = draw.edgedText(layer, FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0),
    track = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR),
    fill = rect(layer, COLOURS.dimText, 0, 0, 0, AURA_BAR - 2),
    stripes = draw.new(ui.Canvas, layer),
    cover = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR - 2),
    dashed = draw.new(ui.Canvas, layer),
  }
end

-- Sizes an aura tile's parts for a size pixel tile, with its time and stacks in the boxes text gives, each { x, y, w,
-- h, column } from the tile's top left, and gathers them into parts.group, which moves them together. The bar's cover
-- moves on its own, so it sits outside the group.
local function fitTile(parts, size, text)
  local inner = size - 2
  local white = draw.opaque(COLOURS.highlight)
  local group = draw.group()
  local ring = parts.ring
  draw.size(group.add(ring[1], -2, -2), size + 4, 2)
  draw.size(group.add(ring[2], -2, size), size + 4, 2)
  draw.size(group.add(ring[3], -2, 0), 2, size)
  draw.size(group.add(ring[4], size, 0), 2, size)
  draw.size(group.add(parts.edge, 0, 0), size, size)
  draw.size(group.add(parts.slot, 1, 1), inner, inner)
  draw.size(group.add(parts.icon, 1, 1), inner, inner)
  for _, name in ipairs({ "time", "stacks" }) do
    local box = text[name]
    draw.size(group.add(parts[name], box.x, box.y), box.w, box.h)
    draw.align(parts[name], draw.COLUMNS[box.column])
  end
  draw.size(group.add(parts.track, 0, size + 1), size, AURA_BAR)
  group.add(parts.fill, 1, size + 2)
  draw.size(group.add(parts.stripes, 1, size + 2), inner, AURA_BAR - 2)
  parts.stripes:Clear()
  for x = 0, inner - 1, STRIPE + STRIPE_GAP do
    parts.stripes:AddRectangle(x, 0, math.min(STRIPE, inner - x), AURA_BAR - 2, white)
  end
  draw.size(group.add(parts.dashed, -3, -3), size + 6, size + 6)
  draw.dashedBox(parts.dashed, size + 6, size + 6, 2, white)
  parts.group = group
end

-- Shows a src/auras model on parts at x, y. bars draws the bar and the bars-mode highlight, and text holds whether
-- each label is on. A missing Keep up buff draws dim inside the dashed outline, with no time.
local function showAura(parts, model, x, y, size, bars, text)
  parts.group.place(x, y)
  local timed = model.left ~= nil
  local ring = model.highlight and not bars
  local dashed = model.highlight and bars or model.missing == true
  draw.hideAll(parts.ring, not ring)
  set(parts.dashed, "hidden", not dashed)
  set(parts.edge, "hidden", false)
  set(parts.slot, "hidden", false)
  set(parts.icon, "hidden", false)
  draw.icon(parts.icon, model.icon or model.sprite)
  set(parts.icon, "alpha", model.missing and MISSING_ALPHA or 1)
  set(parts.time, "hidden", model.text == nil or not text.time.on)
  set(parts.time, "content", model.text or "")
  set(parts.stacks, "hidden", model.stacks == nil or not text.stacks.on)
  set(parts.stacks, "content", model.stacks or "")

  local barShown = bars and timed
  local inner = size - 2
  local filled = barShown and math.floor(inner * model.fill) or 0
  set(parts.track, "hidden", not barShown)
  set(parts.fill, "hidden", not barShown or dashed or filled == 0)
  set(parts.stripes, "hidden", not barShown or not dashed)
  set(parts.cover, "hidden", not barShown or not dashed or filled == inner)
  if barShown then
    draw.width(parts.fill, math.max(filled, 1))
    pos(parts.cover, x + 1 + filled, y + size + 2)
    draw.width(parts.cover, inner - filled)
  end
end

-- An aura model's time left, such as "20s" or "6m", with its stacks, or its count as stacks, or nil.
local function auraStatus(model)
  local stacks = model.stacks and (model.stacks .. " stacks")
  if model.text == nil or model.text == "" then
    return stacks
  end
  if model.left == nil then
    return model.text .. " stacks"
  end
  local time = model.text:match("%d$") and (model.text .. "s") or model.text
  return stacks and (time .. ", " .. stacks) or time
end

-- A row of up to 10 aura icons gathered at aura.align's end, sized by its look's auras entry. Each icon shows
-- its time left and stacks, and in its refresh window a highlight: a white ring, or with bars on a dashed
-- outline and a striped bar. update takes src/auras models, whether bars are on, the row's src/timerbars record and,
-- for a custom buff group, the entries it holds them by, a sprite or an ability key each, and returns whether bounds
-- changed. bounds spans the shown tiles, at least one, so an empty row can still be dragged
-- in edit mode. With the record showing bars, the row is a src/timerlist of the models' bars, its first at the place
-- the icons gather from, and origin is where that place sits in the layer; step(since) drains them on the Logic tick.
-- setLook refits the tiles when the icon size or a text height changes, and returns whether bounds changed.
-- Hovering an icon shows the name and info from info(sprite), a src/icons index, over whether it is a buff or
-- whose debuff, and its time left or stacks. A custom buff group's row, whose aura.name is no row of the look's, takes
-- its src/savedauras record's icon size and labels from aura.own, and from configure(record) after a change. While
-- the record colours bars per buff or by style, colour(sprite, colourBy, entry) gives each bar's rgb, or nil for the
-- row's, entry being what a custom buff group holds the buff by.
function aurarow.create(root, aura, tooltip, info, colour)
  local size, step
  -- Each label's box from a tile's top left, its font and its colour, or nil for the look's: { time, stacks }.
  local text = nil
  local layer = draw.new(ui.Layer, root)
  local row = { layer = layer }
  -- The tiles built so far, as auras appear, up to MAX_TILES. Building every spare tile at load cost seconds.
  local tiles = {}

  -- x of the first of count tiles.
  local function left(count)
    local spare = (MAX_TILES - count) * step
    if aura.align == "right" then
      return AURA_MARGIN + spare
    end
    if aura.align == "centre" then
      return AURA_MARGIN + spare // 2
    end
    return AURA_MARGIN
  end

  local current = {}
  local shownBars = false
  local shownTimers = nil
  local shownHeld = nil
  local bounds = { x = 0, y = AURA_MARGIN, w = 0, h = 0 }
  local origin = { x = 0, y = 0 }
  row.bounds = bounds
  row.origin = origin
  -- The timer bars, built on the first update that shows them, the entries they show and their sorted order, each
  -- reused, and the settings they draw with.
  local list = nil
  local entries = {}
  local sorted = {}
  local barText = {}
  local barSettings = { text = barText }
  -- The look shown.
  local shown = nil

  -- Whether model is a debuff, edged in the look's debuffEdge colour: every one in a debuff row, and in a custom buff
  -- group each that says its kind.
  local function isDebuff(model)
    return aura.debuff or model.kind ~= nil
  end

  -- Shows model's tooltip over its icon, at x, y in the layer and h tall, or hides it for no model.
  local function showModel(model, x, y, h)
    if model == nil then
      tooltip.hide()
      return
    end
    local found = info(model.sprite)
    local sx, sy = screenPos(layer, x, y)
    local title = found.name or (isDebuff(model) and "Unknown debuff" or "Unknown buff")
    local kind = KINDS[model.kind] or aura.kind
    tooltip.show({ title = title, left = kind, right = auraStatus(model), info = found.info }, sx, sy, h)
  end

  local function showTooltip(i)
    showModel(current[i], tiles[i].group.x, AURA_MARGIN, size)
  end

  local hover = tooltip.hover(tiles, showTooltip)
  -- The bars' hover, whose index is a bar's place in sorted.
  local barHover = nil
  local function showBarTooltip(i)
    local e = sorted[i]
    local x, y, h = list.place(i)
    showModel(e and current[e.rank], x, y, h)
  end

  -- Gives parts the labels' fonts and colours.
  local function styleTile(parts)
    for _, name in ipairs({ "time", "stacks" }) do
      styleFont(parts[name], text[name].font, shown, false, text[name].rgb)
    end
  end

  -- Tile i, built, fitted and styled on its first use.
  local function tile(i)
    local parts = tiles[i]
    if parts == nil then
      parts = auraTile(layer)
      tiles[i] = parts
      fitTile(parts, size, text)
      styleTile(parts)
      hover.add(parts)
    end
    return parts
  end

  -- Takes the timer list's origin and bounds as the row's. Returns whether they changed.
  local function takeList()
    local o, b = list.origin, list.bounds
    local moved = origin.x ~= o.x or origin.y ~= o.y or bounds.x ~= b.x or bounds.y ~= b.y
    moved = moved or bounds.w ~= b.w or bounds.h ~= b.h
    origin.x, origin.y = o.x, o.y
    bounds.x, bounds.y, bounds.w, bounds.h = b.x, b.y, b.w, b.h
    return moved
  end

  -- Shows models as timer bars by t, a src/timerbars record, lined up with where the icons gather.
  local function updateList(models, t, held)
    for _, parts in ipairs(tiles) do
      parts.group.set("hidden", true)
      set(parts.cover, "hidden", true)
    end
    if hover.index ~= nil then
      hover.index = nil
      tooltip.hide()
    end
    if list == nil then
      barHover = tooltip.hover({}, showBarTooltip)
      list = timerlist.create(layer, barHover)
    end
    local n = math.min(#models, MAX_TILES)
    for i = 1, n do
      local m = models[i]
      local e = entries[i] or {}
      entries[i] = e
      e.icon, e.name, e.text, e.stacks = m.icon or m.sprite, info(m.sprite).name, m.text, m.stacks
      e.rgb = t.colourBy ~= "row" and colour ~= nil and colour(m.sprite, t.colourBy, held and held[i]) or nil
      e.left, e.full, e.floor, e.missing, e.rank = m.left, m.full, m.floor, m.missing, i
      e.edge = isDebuff(m) and shown.debuffEdge or COLOURS.border
    end
    timerlist.order(entries, n, t.longest, t.grow, sorted)
    barText.name, barText.time, barText.stacks = text.time, text.time, text.stacks
    barSettings.t, barSettings.look = t, shown
    barSettings.rgb = timerbars.rgb(t.colour, "aura")
    local rowW = 2 * AURA_MARGIN + MAX_TILES * step - AURA_GAP
    local x = (rowW - t.width) // 2
    if aura.align == "left" then
      x = AURA_MARGIN
    elseif aura.align == "right" then
      x = rowW - AURA_MARGIN - t.width
    end
    local _, w, h = list.update(sorted, n, barSettings, x, AURA_MARGIN, MAX_TILES)
    draw.size(layer, w, h)
    if barHover.index ~= nil then
      showBarTooltip(barHover.index)
    end
    return takeList()
  end

  local function update(models, bars, timers, held)
    current = models
    shownBars = bars
    shownTimers = timers
    shownHeld = held
    if timers ~= nil and timers.show == "bars" then
      return updateList(models, timers, held)
    end
    if list ~= nil then
      list.hide()
      draw.size(layer, row.width, row.height)
      if barHover.index ~= nil then
        barHover.index = nil
        tooltip.hide()
      end
    end
    local count = math.min(#models, MAX_TILES)
    local shownCount = math.max(count, 1)
    local x = left(shownCount)
    local w = shownCount * step - AURA_GAP
    local h = size + (bars and AURA_BAR_SPACE or 0)
    local moved = bounds.x ~= x or bounds.y ~= AURA_MARGIN or bounds.w ~= w or bounds.h ~= h
    moved = moved or origin.x ~= 0 or origin.y ~= 0
    origin.x, origin.y = 0, 0
    bounds.x = x
    bounds.y = AURA_MARGIN
    bounds.w = w
    bounds.h = h
    local first = left(count)
    for i = 1, count do
      local parts, debuff = tile(i), isDebuff(models[i])
      showAura(parts, models[i], first + (i - 1) * step, AURA_MARGIN, size, bars, text)
      set(parts.edge, "rgb", debuff and shown.debuffEdge or COLOURS.border)
      set(parts.fill, "rgb", debuff and shown.debuffEdge or COLOURS.dimText)
    end
    for i = count + 1, #tiles do
      tiles[i].group.set("hidden", true)
      set(tiles[i].cover, "hidden", true)
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    return moved
  end

  -- A custom buff group's src/savedauras record, whose size and labels the row takes in place of its look's.
  local own = aura.own

  -- Sizes and styles the tiles for look and the row's own settings. Returns whether bounds changed.
  local function apply(look)
    shown = look
    local newSize = own and own.size or look.auras[aura.name].size
    local newText = {}
    for name, role in pairs({ time = style.AURA_TEXT[aura.name] or "small", stacks = "small" }) do
      local id = name == "time" and "Time" or "Stacks"
      local setting = own and own.labels[id] or look.labels[aura.name .. id]
      local points = labels.points(setting, look, role)
      local spot = SPOTS[name](newSize, points)
      local x, y, w, h, column = labels.place(setting, spot, 0, 0, newSize, newSize, 0, 0)
      newText[name] = {
        x = x,
        y = y,
        w = w,
        h = h,
        column = column,
        on = setting.on,
        points = points,
        font = labels.font(setting, look, role),
        rgb = labels.rgb(setting.colour),
      }
    end
    local refit = newSize ~= size or not sameBoxes(newText, text)
    size, text = newSize, newText
    step = size + AURA_GAP
    for _, parts in ipairs(tiles) do
      if refit then
        fitTile(parts, size, text)
      end
      styleTile(parts)
    end
    if not refit and list == nil then
      return false
    end
    row.width = 2 * AURA_MARGIN + MAX_TILES * step - AURA_GAP
    row.height = 2 * AURA_MARGIN + size + AURA_BAR_SPACE
    if shownTimers == nil or shownTimers.show ~= "bars" then
      draw.size(layer, row.width, row.height)
    end
    return update(current, shownBars, shownTimers, shownHeld)
  end

  local function setLook(look)
    if look == shown then
      return false
    end
    return apply(look)
  end

  setLook(DEFAULT_LOOK)
  row.update = update
  row.setLook = setLook
  -- Gives a custom buff group's row its record's icon size and labels. Returns whether bounds changed.
  function row.configure(record)
    own = record
    return apply(shown)
  end
  -- The model under the mouse while its tooltip shows, as icons or bars, and its index in the models last shown, or
  -- nil. A HUD tooltip shows only while Shift is held.
  function row.hovered()
    local i = hover.index
    if barHover ~= nil and barHover.index ~= nil then
      i = sorted[barHover.index] and sorted[barHover.index].rank
    end
    if i ~= nil and current[i] ~= nil then
      return current[i], i
    end
  end
  -- Frees the row's components, as a custom buff group's goes.
  function row.destroy()
    if hover.index ~= nil or barHover ~= nil and barHover.index ~= nil then
      hover.index = nil
      if barHover ~= nil then
        barHover.index = nil
      end
      tooltip.hide()
    end
    draw.destroy(layer)
  end
  function row.step(since)
    if list ~= nil then
      list.step(since)
    end
  end
  return row
end

return aurarow

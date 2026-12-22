-- An aura row: up to ten buff or debuff icons gathered at one end, each with its time left and stacks, and a
-- highlight near its end, or shown as a src/elements/timerlist of bars sorted by time left.
local aurarow = {}

local aurarows = require("src/data/aurarows")
local auras = require("src/track/auras")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local timerbars = require("src/settings/timerbars")
local timerlist = require("src/elements/timerlist")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont
local screenPos = hudparts.screenPos
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- The src/data/aurarows entries by name.
aurarow.STYLES = {}
for _, row in ipairs(aurarows) do
  aurarow.STYLES[row.name] = row
end
-- What a tooltip calls a model that says its kind, as a debuff in a custom buff group does.
local KINDS = { player = aurarow.STYLES.playerDebuffs.kind, target = aurarow.STYLES.targetDebuffs.kind }
local MAX_TILES = 10
local AURA_GAP = 2
-- Room around the tiles in the row's layer. Saved positions are the layer's, so another margin moves every placed
-- row.
local AURA_MARGIN = 3
-- With bars on, each tile has a 4px bar 1px below it.
local AURA_BAR = 4
local AURA_BAR_SPACE = 5
-- Bar stripes near a buff's end: white and black runs across the bar.
local STRIPE = 3
local STRIPE_GAP = 2
-- An icon's alpha under its time, so the time reads.
local TIMED_ALPHA = 0.65

-- Each label's box at points on a size pixel tile, and how far in it sits; see labels.place. The time sits in the
-- middle and the stacks at the top right by default, each at least as tall as the text needs.
local SPOTS = {
  time = function(size, points)
    return { w = size, h = math.max(11, points) + 2, padX = 0, padY = 1 }
  end,
  stacks = function(size, points)
    return { w = size - 3, h = math.max(12, points + 2), padX = 2, padY = 1 }
  end,
}

-- The labels in the order they draw, the stacks over the time.
local LABELS = { "time", "stacks" }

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

-- Builds a label of an aura tile's on layer, as hudparts.iconLabel asks.
local function buildLabel(parts, layer)
  local label = draw.edgedText(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  parts.all[#parts.all + 1] = label
  return label
end

-- Builds one aura tile, a src/elements/icontile with the bar under it, its time and stacks built and sized by fitTile.
local function auraTile(layer, ringed)
  local parts = icontile.create(layer, ringed)
  parts.track = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR)
  parts.fill = rect(layer, COLOURS.dimText, 0, 0, 0, AURA_BAR - 2)
  parts.stripes = draw.new(ui.Canvas, layer)
  parts.cover = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR - 2)
  parts.bar = { parts.track, parts.fill, parts.stripes, parts.cover }
  parts.all = { parts.edge, parts.background, parts.icon, parts.ring }
  return parts
end

-- Sizes an aura tile's bar for a size pixel tile, and its time and stacks for the boxes text gives.
local function fitTile(parts, size, text)
  local inner = size - 2
  local white = draw.opaque(COLOURS.highlight)
  for _, name in ipairs(LABELS) do
    local box = text[name]
    local label = hudparts.iconLabel(parts, name, box.outside, buildLabel)
    draw.size(label, box.w, box.h)
    draw.align(label, draw.COLUMNS[box.column])
  end
  draw.width(parts.track, size)
  draw.size(parts.stripes, inner, AURA_BAR - 2)
  parts.stripes:Clear()
  for x = 0, inner - 1, STRIPE + STRIPE_GAP do
    parts.stripes:AddRectangle(x, 0, math.min(STRIPE, inner - x), AURA_BAR - 2, white)
  end
end

local function hideAura(parts)
  draw.hideAll(parts.all, true)
  draw.hideAll(parts.bar, true)
  highlight.hide(parts, "outline")
  flash.stop(parts)
end

-- The colour and border that mark a src/track/auras model's icon in look, as highlight.upkeep, none with look's
-- upkeepBorder off.
local function markOf(model, look)
  return highlight.upkeep(look.upkeepBorder and auras.upkeep(model) or "on", look.highlights.run.rgb)
end

-- Shows a src/track/auras model on parts with its left side at x, inside a ring of the colour ring for a debuff, in
-- shown, { look, size, text, bars }: text holds each label's style, and bars draws a bar under the icon, striped near
-- a buff's end. The icon dims under its time, which always has an outline. A missing Keep up buff draws inside a
-- dashed border, with no time, and one near its end inside a solid one, in the running buff highlight's colour, as is
-- its time.
local function showAura(parts, model, x, ring, shown)
  local look, size, text, bars = shown.look, shown.size, shown.text, shown.bars
  local y = AURA_MARGIN
  icontile.place(parts, x, y, size, ring)
  local mark, border = markOf(model, look)
  local ending = border == "solid" and mark or nil
  local time = model.text ~= nil and text.time.on
  local timed = model.left ~= nil
  local striped = ending and bars
  highlight.show(parts, "outline", mark, border)
  set(parts.edge, "hidden", false)
  set(parts.background, "hidden", false)
  set(parts.icon, "hidden", false)
  draw.icon(parts.icon, model.icon or model.sprite)
  set(parts.icon, "alpha", time and TIMED_ALPHA or 1)
  local counted = model.stacks ~= nil and text.stacks.on
  local share = labels.timeShare(model.text or "", false)
  styleFont(parts.time, text.time.fonts[share], look, false, ending or text.time.rgb, true)
  styleFont(parts.stacks, text.stacks.font, look, false, text.stacks.rgb)
  -- The time keeps clear of stacks shown with it, and a label under the icon of the bar there.
  local at = { place = text.time.place, outside = text.time.outside, points = text.time.shares[share] }
  local timeY, stacksY = y + text.time.y, y + text.stacks.y
  if bars then
    timeY, stacksY = timeY + text.time.barred, stacksY + text.stacks.barred
  end
  pos(parts.time, x + text.time.x, timeY + (counted and labels.clearance(at, text.stacks, size, 0) or 0))
  set(parts.time, "hidden", not time)
  set(parts.time, "content", model.text or "")
  set(parts.stacks, "hidden", not counted)
  set(parts.stacks, "content", model.stacks or "")
  pos(parts.stacks, x + text.stacks.x, stacksY)

  local barShown = bars and timed
  local inner = size - 2
  local filled = barShown and math.floor(inner * model.fill) or 0
  set(parts.track, "hidden", not barShown)
  set(parts.fill, "hidden", not barShown or striped or filled == 0)
  set(parts.stripes, "hidden", not barShown or not striped)
  set(parts.cover, "hidden", not barShown or not striped or filled == inner)
  if barShown then
    pos(parts.track, x, y + size + 1)
    pos(parts.fill, x + 1, y + size + 2)
    pos(parts.stripes, x + 1, y + size + 2)
    pos(parts.cover, x + 1 + filled, y + size + 2)
    draw.width(parts.fill, math.max(filled, 1))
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

-- A row of up to 10 icons on root for aura, an aurarow.STYLES entry, or for a custom buff group one whose own is its
-- src/settings/savedauras record. info(sprite) is a src/data/icons index for the tooltips. While the row's timer
-- record colours bars per buff or by style, colour(sprite, colourBy, entry) gives a bar's rgb, or nil for the row's,
-- entry being what the group holds the buff by. bounds spans the shown icons, at least one, so edit mode can drag an
-- empty row.
function aurarow.create(root, aura, tooltip, info, colour)
  -- What the row draws by, from the last update and look: { look, size, text, bars, timers, held }, text holding each
  -- label's resolved style, { time, stacks }, with its box from a tile's top left and how far down barred, a bar under
  -- the icon, moves it.
  local shown = { bars = false }
  -- From one tile's left side to the next one's.
  local step
  -- The time's style on the timer bars, which keeps the HUD's text size.
  local barTime = nil
  local layer = draw.new(ui.Layer, root)
  local row = { layer = layer, bounds = { x = 0, y = AURA_MARGIN, w = 0, h = 0 }, origin = { x = 0, y = 0 } }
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

  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = { text = {} }

  -- Whether model is one to keep up: every one in the upkeep row, and in a custom buff group each that says so.
  local function isKept(model)
    return aura.kept or model.kept
  end

  -- The src/track/auras upkeep state each buff of a row kept up last had, by sprite, for flash.due, and whether a
  -- tile flashes.
  local upkeeps = {}
  local flashing = false

  -- Whether the row can hold debuffs, so its icons need a ring.
  local ringed = aura.debuff or aura.own ~= nil

  -- Whether model is a debuff, ringed in the look's debuffEdge colour: every one in a debuff row, and in a custom
  -- buff group each that says its kind.
  local function isDebuff(model)
    return aura.debuff or model.kind ~= nil
  end

  -- Shows model's tooltip over its icon, at x, y in the layer and h tall, or hides it for no model or a hidden row.
  local function showModel(model, x, y, h)
    if model == nil or layer.hidden then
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
    showModel(current[i], tiles[i].x, AURA_MARGIN, shown.size)
  end

  local hover = tooltip.hover(tiles, showTooltip)
  -- The bars' hover, whose index is a bar's place in the list.
  local barHover = nil
  local function showBarTooltip(i)
    local x, y, h = list.place(i)
    showModel(current[list.rank(i)], x, y, h)
  end

  -- Tile i, built, fitted and styled on its first use.
  local function tile(i)
    local parts = tiles[i]
    if parts == nil then
      parts = auraTile(layer, ringed)
      tiles[i] = parts
      fitTile(parts, shown.size, shown.text)
      hover.add(parts)
    end
    return parts
  end

  -- Shows the current models as timer bars, lined up with where the icons gather.
  local function updateList()
    local models, t, held, look = current, shown.timers, shown.held, shown.look
    for _, parts in ipairs(tiles) do
      hideAura(parts)
    end
    hover.clear()
    if list == nil then
      barHover = tooltip.hover({}, showBarTooltip)
      list = timerlist.create(row, barHover, ringed)
    end
    local n = math.min(#models, MAX_TILES)
    for i = 1, n do
      local m = models[i]
      local e = list.entry(i)
      e.icon, e.name, e.text, e.stacks = m.icon or m.sprite, info(m.sprite).name, m.text, m.stacks
      e.rgb = t.colourBy ~= "row" and colour ~= nil and colour(m.sprite, t.colourBy, held and held[i]) or nil
      e.left, e.full, e.floor, e.missing, e.rank = m.left, m.full, m.floor, m.missing, i
      e.ring = isDebuff(m) and look.debuffEdge or nil
      e.mark, e.border = nil, nil
      if isKept(m) then
        e.mark, e.border = markOf(m, look)
      end
    end
    local s = barSettings
    s.t, s.look, s.rgb = t, look, timerbars.rgb(t.colour, "aura")
    s.text.name, s.text.time, s.text.stacks = barTime, barTime, shown.text.stacks
    local rowW = 2 * AURA_MARGIN + MAX_TILES * step - AURA_GAP
    local x = (rowW - t.width) // 2
    if aura.align == "left" then
      x = AURA_MARGIN
    elseif aura.align == "right" then
      x = rowW - AURA_MARGIN - t.width
    end
    s.x, s.y, s.capacity, s.since = x, AURA_MARGIN, MAX_TILES, 0
    local moved = list.show(n, s)
    if barHover.index ~= nil then
      showBarTooltip(barHover.index)
    end
    return moved
  end

  -- Shows src/track/auras models, with a bar under each icon while bars is true, or as a src/elements/timerlist while
  -- timers, the row's src/settings/timerbars record, shows bars. held lists the entries a custom buff group holds
  -- them by, a sprite or an ability key each. Returns whether bounds changed.
  local function update(models, bars, timers, held)
    current = models
    shown.bars, shown.timers, shown.held = bars, timers, held
    if timers ~= nil and timers.show == "bars" then
      return updateList()
    end
    if list ~= nil then
      list.hide()
      draw.size(layer, row.width, row.height)
      barHover.clear()
    end
    local count = math.min(#models, MAX_TILES)
    local shownCount = math.max(count, 1)
    local x = left(shownCount)
    local w = shownCount * step - AURA_GAP
    local h = shown.size + (bars and AURA_BAR_SPACE or 0)
    local moved = hudparts.setBounds(row, x, AURA_MARGIN, w, h)
    moved = hudparts.setOrigin(row, 0, 0) or moved
    local first = left(count)
    for i = 1, count do
      local parts = tile(i)
      local ring = isDebuff(models[i]) and shown.look.debuffEdge or nil
      showAura(parts, models[i], first + (i - 1) * step, ring, shown)
      set(parts.fill, "rgb", ring or COLOURS.dimText)
      local due = isKept(models[i]) and flash.due(upkeeps, models[i].sprite, auras.upkeep(models[i]))
      if due and shown.look.endFlash then
        flash.start(parts)
        flashing = true
      end
    end
    flash.forget(upkeeps, models, count, "sprite")
    for i = count + 1, #tiles do
      hideAura(tiles[i])
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    return moved
  end

  -- A custom buff group's src/settings/savedauras record, whose size and labels the row takes in place of its look's.
  local own = aura.own

  -- Sizes and styles the tiles for look and the row's own settings. Returns whether bounds changed.
  local function apply(look)
    shown.look = look
    local newSize = own and own.size or look.auras[aura.name].size
    local time = own and own.labels.Time or look.labels[aura.name .. "Time"]
    local stacks = own and own.labels.Stacks or look.labels[aura.name .. "Stacks"]
    barTime = hudparts.resolve(time, look, aura.timeRole or "small")
    local text = { time = hudparts.resolveTime(time, look, newSize), stacks = hudparts.resolve(stacks, look, "small") }
    for name, r in pairs(text) do
      local spot = SPOTS[name](newSize, r.points)
      r.x, r.y, r.w, r.h, r.column = hudparts.iconBox(r, spot, 0, 0, newSize, 0, 0)
      r.barred = r.outside and labels.shownPlace(r.setting) == 8 and AURA_BAR_SPACE or 0
    end
    local refit = newSize ~= shown.size or not sameBoxes(text, shown.text)
    shown.size, shown.text = newSize, text
    step = newSize + AURA_GAP
    if refit then
      for _, parts in ipairs(tiles) do
        fitTile(parts, newSize, text)
      end
    end
    if not refit and list == nil then
      return false
    end
    row.width = 2 * AURA_MARGIN + MAX_TILES * step - AURA_GAP
    row.height = 2 * AURA_MARGIN + newSize + AURA_BAR_SPACE
    if shown.timers == nil or shown.timers.show ~= "bars" then
      draw.size(layer, row.width, row.height)
    end
    return update(current, shown.bars, shown.timers, shown.held)
  end

  -- Refits the icons when a src/settings/style look changes their size or a text height. Returns whether bounds
  -- changed.
  local function setLook(look)
    if look == shown.look then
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
    return apply(shown.look)
  end
  -- The model under the mouse while its tooltip shows, as icons or bars, and its index in the models last shown, or
  -- nil. A HUD tooltip shows only while Shift is held.
  function row.hovered()
    local i = hover.index
    if barHover ~= nil and barHover.index ~= nil then
      i = list.rank(barHover.index)
    end
    if i ~= nil and current[i] ~= nil then
      return current[i], i
    end
  end
  -- Frees the row's components, as a custom buff group's goes.
  function row.destroy()
    hover.clear()
    if barHover ~= nil then
      barHover.clear()
    end
    draw.destroy(layer)
  end
  -- Drains the timer bars to since seconds after the server tick, and plays flashes on by seconds.
  function row.step(since, seconds)
    if list ~= nil then
      list.step(since)
    end
    if not flashing then
      return
    end
    flashing = false
    for _, parts in ipairs(tiles) do
      if parts.flashLeft ~= nil then
        flash.step(parts, seconds)
        flashing = flashing or parts.flashLeft ~= nil
      end
    end
  end
  return row
end

return aurarow

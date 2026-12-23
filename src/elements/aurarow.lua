-- An aura row: up to ten buff or debuff icons gathered at one end or growing the way the player picks, each with its
-- time left and stacks, and a highlight near its end, or shown as a src/elements/timerlist of bars sorted by time left.
local aurarow = {}

local alerts = require("src/settings/alerts")
local aurarows = require("src/data/aurarows")
local auras = require("src/track/auras")
local colours = require("src/lib/colour")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local tileicon = require("src/settings/tileicon")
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
-- How bright the brightest part of a colour is that shows on the bar's black.
local DARKEST = 0x50

-- Each label's box at points on a size pixel tile, and how far in it sits; see labels.place. The time sits in the
-- middle, the stacks at the top right and the name along the bottom by default, each as tall as the text needs.
local SPOTS = {
  time = function(size, points)
    return { w = size, h = math.max(11, points) + 2, padX = 0, padY = 1 }
  end,
  stacks = function(size, points)
    return { w = size - 3, h = math.max(12, points + 2), padX = 2, padY = 1 }
  end,
  name = function(size, points)
    return { w = size - 2, h = points + 2, padX = 1, padY = 1 }
  end,
}

-- Builds a label of an aura tile's on layer, as hudparts.iconLabel asks.
local function buildLabel(parts, layer)
  local label = draw.edgedText(layer, FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  parts.all[#parts.all + 1] = label
  return label
end

-- Builds one aura tile, a src/elements/icontile with the bar under it, its labels built by placeLabel.
local function auraTile(layer, debuffs)
  local parts = icontile.create(layer, debuffs)
  parts.track = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR)
  parts.fill = rect(layer, COLOURS.dimText, 0, 0, 0, AURA_BAR - 2)
  parts.stripes = draw.new(ui.Canvas, layer)
  parts.cover = rect(layer, COLOURS.border, 0, 0, 0, AURA_BAR - 2)
  parts.bar = { parts.track, parts.fill, parts.stripes, parts.cover }
  return parts
end

-- Places an aura tile's label key by its resolved style r, moved down by down and clear of a bar under the icon.
local function placeLabel(parts, key, r, down, barred)
  local label = hudparts.iconLabel(parts, key, r.outside, buildLabel)
  local left, top, side = icontile.labelBox(parts, r.outside)
  local x, y, w, h, column = hudparts.iconBox(r, r.spot, left, top, side, 0, 0)
  pos(label, x, y + down + (barred and r.barred or 0))
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
end

-- Sizes an aura tile's bar for a size pixel tile.
local function fitTile(parts, size)
  local inner = size - 2
  local white = draw.opaque(COLOURS.highlight)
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

-- The colour of the bar under a debuff's icon: its border's, or grey for one too dark to show there.
local function drainOf(border)
  local rgb = colours.plain(border.colour)
  local brightest = math.max(rgb >> 16, rgb >> 8 & 0xff, rgb & 0xff)
  return brightest >= DARKEST and rgb or COLOURS.dimText
end

-- Shows name on parts in its label's resolved style r, or hides it for nil. On the icon one the player typed is cut to
-- fit and the game's own shortens, worked out again only as one of them changes.
local function showName(parts, name, typed, r, look, barred)
  if name == nil then
    if parts.name ~= nil then
      set(parts.name, "hidden", true)
    end
    return
  end
  placeLabel(parts, "name", r, 0, barred)
  local _, _, side = icontile.labelBox(parts, false)
  if parts.named ~= name or parts.namedIn ~= side or parts.namedAt ~= r.points then
    parts.named, parts.namedIn, parts.namedAt = name, side, r.points
    parts.fitted = (typed and labels.cut or labels.fit)(name, side, r.points)
  end
  styleFont(parts.name, r.font, look, false, r.rgb)
  set(parts.name, "hidden", false)
  set(parts.name, "content", r.outside and name or parts.fitted)
end

-- Shows a src/track/auras model on parts, already placed, in shown, { look, size, bars }, bars drawing a bar under the
-- icon, striped near a buff's end. text holds each label's style, and name is what its name label reads, nil for none,
-- typed when the player gave it. The icon dims under its time, which always has an outline. edge is the border that
-- marks it missing, with no time then, or near its end, in the colour its time takes too, or nil.
local function showAura(parts, model, shown, text, name, typed, edge)
  local look, size, bars, x, y = shown.look, shown.size, shown.bars, parts.x, parts.y
  local mark, marked, width = highlight.alert(auras.upkeep(model), edge)
  local ending = marked == "solid" and colours.plain(mark) or nil
  local time = model.text ~= nil and text.time.on
  local timed = model.left ~= nil
  local striped = ending and bars
  -- Built with the first of the labels, which draw over it.
  highlight.canvas(parts, "outline")
  highlight.show(parts, "outline", mark, marked, width)
  set(parts.icon, "hidden", false)
  draw.icon(parts.icon, model.icon or model.sprite)
  set(parts.icon, "alpha", time and TIMED_ALPHA or 1)
  local counted = model.stacks ~= nil and text.stacks.on
  local share = labels.timeShare(model.text or "", false)
  -- The time keeps clear of stacks and a name shown with it, and a label under the icon of the bar there.
  local at = { place = text.time.place, outside = text.time.outside, points = text.time.shares[share] }
  local down = counted and labels.clearance(at, text.stacks, size, 0, 0) or 0
  down = down + (name ~= nil and labels.clearance(at, text.name, size, 0, 0) or 0)
  placeLabel(parts, "time", text.time, down, bars)
  placeLabel(parts, "stacks", text.stacks, 0, bars)
  showName(parts, name, typed, text.name, look, bars)
  styleFont(parts.time, text.time.fonts[share], look, false, ending or text.time.rgb, true)
  styleFont(parts.stacks, text.stacks.font, look, false, text.stacks.rgb)
  set(parts.time, "hidden", not time)
  set(parts.time, "content", model.text or "")
  set(parts.stacks, "hidden", not counted)
  set(parts.stacks, "content", model.stacks or "")

  local barShown = bars and timed
  local inner = size - 2
  local filled = barShown and math.floor(inner * model.fill) or 0
  set(parts.track, "hidden", not barShown)
  set(parts.fill, "hidden", not barShown or striped or filled == 0)
  set(parts.stripes, "hidden", not barShown or not striped)
  set(parts.cover, "hidden", not barShown or not striped or filled == inner)
  if barShown then
    local top = y + size + parts.out + 1
    pos(parts.track, x, top)
    pos(parts.fill, x + 1, top + 1)
    pos(parts.stripes, x + 1, top + 1)
    pos(parts.cover, x + 1 + filled, top + 1)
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
-- entry being what the group holds the buff by, and art(sprite, entry) the src/settings/tileicon record of how the
-- player changed its icon, or nil. bounds spans the shown icons, at least one, so edit mode can drag an empty row, and
-- lineH is how tall one line of them is.
function aurarow.create(root, aura, tooltip, info, colour, art)
  -- What the row draws by, from the last update and look: { look, size, settings, text, bars, timers, held, edges,
  -- background, border }, settings holding its labels' settings by src/settings/tileicon AURA_LABELS id and text what
  -- resolveText makes of them.
  local shown = { bars = false }
  -- resolveText of each icon with labels of its own, by its record, which a change to it replaces.
  local ownText = nil
  -- From one tile's left side to the next one's.
  local step
  local layer = draw.new(ui.Layer, root)
  local row = { layer = layer, bounds = { x = 0, y = AURA_MARGIN, w = 0, h = 0 }, origin = { x = 0, y = 0 } }
  -- The tiles built so far, as auras appear, up to MAX_TILES. Building every spare tile at load cost seconds.
  local tiles = {}

  local current = {}

  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = {}
  -- How wide row.fit made each bar, and whether the bars last shown matched what the row is anchored to, nil for icons.
  local fitted, matched = nil, nil

  -- Whether model is one to keep up: every one in the upkeep row, and in a custom buff group each that says so.
  local function isKept(model)
    return aura.kept or model.kept
  end

  -- The src/track/auras upkeep state each icon last had, by sprite, for flash.due, and whether a tile flashes.
  local upkeeps = {}
  local flashing = false

  -- Whether the row can hold debuffs, whose borders have a part more.
  local debuffs = aura.debuff or aura.own ~= nil

  -- Whether model is a debuff: every one in a debuff row, and in a custom buff group each that says its kind.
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
    showModel(current[i], tiles[i].x, tiles[i].y, shown.size)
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
      parts = auraTile(layer, debuffs)
      tiles[i] = parts
      fitTile(parts, shown.size)
      hover.add(parts)
    end
    return parts
  end

  -- How the player changed the icon of the current model i, or nil.
  local function artOf(i)
    return art and art(current[i].sprite, shown.held and shown.held[i]) or nil
  end

  -- What the current model i's icon draws for field, as alerts.of, own its record or nil.
  local function alertOf(field, i, own)
    return alerts.of(field, isKept(current[i]), own, shown.timers, shown.look.alerts)
  end

  -- The colour the current model i's icon flashes in now, or nil for no flash.
  local function flashOf(i, own)
    local due = flash.due(upkeeps, current[i].sprite, auras.upkeep(current[i]))
    return due and alertOf("alertFlash", i, own) or nil
  end

  -- The border of the current model i's icon: its own, or for a debuff in a custom group its kind's, or the row's.
  local function borderOf(i, own)
    return own and own.border or shown.edges and shown.edges[current[i].kind] or shown.border
  end

  -- The resolved style of each label by settings, one by AURA_LABELS id: { time, stacks, name, bars }, each of the
  -- first three with its spot as labels.place takes it and how far down barred, a bar under the icon, moves it. bars
  -- holds the styles on a timer bar, whose name and time keep the HUD's text size.
  local function resolveText(settings)
    local look, size = shown.look, shown.size
    local text = {
      time = hudparts.resolveTime(settings.Time, look, size),
      stacks = hudparts.resolve(settings.Stacks, look, "small"),
      name = hudparts.resolve(settings.Name, look, "small"),
    }
    for name, r in pairs(text) do
      r.spot = SPOTS[name](size, r.points)
      r.barred = r.outside and labels.shownPlace(r.setting) == 8 and AURA_BAR_SPACE or 0
    end
    local time = hudparts.resolve(settings.Time, look, aura.timeRole or "small")
    text.bars = { name = time, time = time, stacks = text.stacks }
    return text
  end

  -- What the labels of an icon draw by, own its record or nil: its own settings, the row's for the rest.
  local function textOf(own)
    if own == nil or own.labels == nil then
      return shown.text
    end
    if ownText[own] == nil then
      ownText[own] = resolveText(setmetatable({}, {
        __index = function(_, id)
          return own.labels[id] or shown.settings[id]
        end,
      }))
    end
    return ownText[own]
  end

  -- How wide each of the row's bars is: as fit made it while they match what the row is anchored to, else their own.
  local function barWidth()
    local t = shown.timers
    return t.match and fitted or t.width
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
      list = timerlist.create(row, barHover, debuffs)
    end
    local n = math.min(#models, MAX_TILES)
    for i = 1, n do
      local m = models[i]
      local e = list.entry(i)
      e.icon, e.text, e.stacks = m.icon or m.sprite, m.text, m.stacks
      e.rgb = t.colourBy ~= "row" and colour ~= nil and colour(m.sprite, t.colourBy, held and held[i]) or nil
      e.left, e.full, e.floor, e.missing, e.rank = m.left, m.full, m.floor, m.missing, i
      e.art = artOf(i)
      e.name, e.labels = e.art and e.art.text or info(m.sprite).name, textOf(e.art).bars
      e.edge, e.debuff = borderOf(i, e.art), isDebuff(m)
      e.mark, e.border, e.width = highlight.alert(auras.upkeep(m), alertOf("alertBorder", i, e.art))
      e.flash = flashOf(i, e.art)
    end
    flash.forget(upkeeps, models, n, "sprite")
    local s = barSettings
    s.t, s.look, s.rgb = t, look, timerbars.rgb(t.colour, "aura")
    s.background, s.border, s.text = shown.background, shown.border, shown.text.bars
    local rowW, w = 2 * AURA_MARGIN + MAX_TILES * step - AURA_GAP, barWidth()
    local x = (rowW - w) // 2
    if aura.align == "left" then
      x = AURA_MARGIN
    elseif aura.align == "right" then
      x = rowW - AURA_MARGIN - w
    end
    s.x, s.y, s.width, s.capacity, s.since = x, AURA_MARGIN, w, MAX_TILES, 0
    -- What matches is fitted as the HUD is placed again, so starting or stopping counts as a move.
    local moved = list.show(n, s) or matched ~= t.match
    matched = t.match
    if barHover.index ~= nil then
      showBarTooltip(barHover.index)
    end
    return moved
  end

  -- Shows src/track/auras models, with a bar under each icon while bars is true, or as a src/elements/timerlist while
  -- timers, the row's src/settings/timerbars record, shows bars. timers also says which way the icons grow, and their
  -- background and border. held lists the entries a custom buff group holds them by, a sprite or an ability key each,
  -- and edges the borders of its debuffs by kind. Returns whether bounds changed.
  local function update(models, bars, timers, held, edges)
    current = models
    shown.bars, shown.timers, shown.held, shown.edges = bars, timers, held, edges
    shown.background = timerbars.tile(timers, "background")
    shown.border = timerbars.tile(timers, "border", aura.debuff)
    if timers ~= nil and timers.show == "bars" then
      return updateList()
    end
    matched = nil
    if list ~= nil then
      list.hide()
      barHover.clear()
    end
    local count = math.min(#models, MAX_TILES)
    -- Borders outside the icons move those apart, and the bars under them down.
    local out = icontile.reach(shown.border, shown.size, aura.debuff)
    local reach = out
    for i = 1, count do
      reach = math.max(reach, icontile.reach(borderOf(i, artOf(i)), shown.size, isDebuff(models[i])))
    end
    local foot, grow = bars and AURA_BAR_SPACE + out or 0, timers ~= nil and timers.iconGrow or "default"
    local spread = math.max(0, 2 * out - AURA_GAP)
    local per = timers ~= nil and timers.iconsPer or MAX_TILES
    local line = layout.line(count, MAX_TILES, shown.size, foot, AURA_GAP, AURA_MARGIN, aura.align, grow, spread, per)
    layout.widen(line, math.max(0, reach - AURA_MARGIN))
    row.lineH = shown.size + foot
    local b = line.bounds
    local moved = hudparts.setBounds(row, b.x, b.y, b.w, b.h, line.hold)
    moved = hudparts.setOrigin(row, line.originX, line.originY) or moved
    -- A label moved under its icon has the bar's room whether or not the bar shows.
    draw.size(layer, line.layerW, line.layerH + math.max(0, AURA_BAR_SPACE - foot))
    for i = 1, count do
      local parts, own, debuff = tile(i), artOf(i), isDebuff(models[i])
      local border = borderOf(i, own)
      local x, y = layout.at(line, i)
      icontile.place(parts, x, y, shown.size, own and own.background or shown.background, border, debuff)
      local text, typed = textOf(own), own ~= nil and own.text or nil
      local name = text.name.on and (typed or info(models[i].sprite).name) or nil
      showAura(parts, models[i], shown, text, name, typed ~= nil, alertOf("alertBorder", i, own))
      set(parts.fill, "rgb", debuff and drainOf(border) or COLOURS.dimText)
      local rgb = flashOf(i, own)
      if rgb ~= nil then
        flash.start(parts, rgb)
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
    local settings = {}
    for _, def in ipairs(tileicon.AURA_LABELS) do
      settings[def.id] = own and own.labels[def.id] or look.labels[aura.name .. def.id]
    end
    if newSize ~= shown.size then
      for _, parts in ipairs(tiles) do
        fitTile(parts, newSize)
      end
    end
    shown.size, shown.settings = newSize, settings
    shown.text, ownText = resolveText(settings), setmetatable({}, { __mode = "k" })
    step = newSize + AURA_GAP
    return update(current, shown.bars, shown.timers, shown.held, shown.edges)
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
  row.width = barWidth
  -- How wide a line of the row's bars is at their own width while they match what the row is anchored to, else nil.
  function row.matching()
    return matched and timerlist.across(shown.timers, shown.timers.width) or nil
  end
  -- Makes a line of matching bars w wide.
  function row.fit(w)
    local each = timerlist.each(shown.timers, w)
    if each ~= fitted then
      fitted = each
      updateList()
    end
  end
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
      list.step(since, seconds)
    end
    flashing = flashing and flash.play(tiles, seconds)
  end
  return row
end

return aurarow

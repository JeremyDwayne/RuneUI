-- A buff row: buff or debuff icons gathered at one end in lines of up to ten or growing the way the player picks, each
-- with its time left and stacks, and a highlight near its end, or shown as a src/elements/timerlist of bars sorted by
-- time left.
local buffrow = {}

local alerts = require("src/settings/alerts")
local buffrows = require("src/data/buffrows")
local bufftimes = require("src/track/bufftimes")
local colours = require("src/lib/colour")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local paint = require("src/ui/paint")
local textfit = require("src/lib/textfit")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local timerlist = require("src/elements/timerlist")
local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont
local DEFAULT_LOOK = hudparts.DEFAULT_LOOK
-- The src/data/buffrows entries by name.
buffrow.ROWS = {}
for _, row in ipairs(buffrows) do
  buffrow.ROWS[row.name] = row
end
-- What a tooltip calls a model that says its kind, as a debuff in an added row does.
local KINDS = { player = buffrow.ROWS.playerDebuffs.kind, target = buffrow.ROWS.targetDebuffs.kind }
-- The icons a row has room for in a line. A saved position leaves this much, so another number moves every placed row.
local LINE = 10
local GAP = 2
-- Room around the tiles in the row's layer. Saved positions are the layer's, so another margin moves every placed
-- row.
local MARGIN = 3
-- With bars on, each tile has a bar this tall a pixel below it, and the room both take.
local BAR_H = 4
local BAR_SPACE = 5
-- Bar stripes near a buff's end: white and black runs across the bar.
local STRIPE = 3
local STRIPE_GAP = 2
-- An icon's alpha under its time, so the time reads.
local TIMED_ALPHA = 0.65
-- How bright the brightest part of a colour is that shows on the bar's black.
local DARKEST = 0x50

-- The space between two icons beside each other, and between one and the one under it, which has the first's bar in it
-- when hasBars is true. Borders that reach out outside the icons move them apart.
function buffrow.gaps(out, hasBars)
  local beside = math.max(GAP, 2 * out)
  return beside, beside + (hasBars and BAR_SPACE + out or 0)
end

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

-- The resolved style of each label by settings, one by BUFF_LABELS id, in look on icons size pixels square: { time,
-- stacks, name, reach, bars }, each of the first three with its spot as labels.place takes it and how far down barred,
-- a bar under the icon, moves it. reach is their labels.reach, and bars holds the styles on a timer bar, whose name
-- and time keep the HUD's text size, by their role in the row's timeRole.
local function resolveText(settings, look, size, timeRole)
  local text = {
    time = hudparts.resolveTime(settings.Time, look, size),
    stacks = hudparts.resolve(settings.Stacks, look, "small"),
    name = hudparts.resolve(settings.Name, look, "small"),
  }
  for name, r in pairs(text) do
    r.spot = SPOTS[name](size, r.points)
    r.barred = r.outside and labels.shownPlace(r.setting) == 8 and BAR_SPACE or 0
  end
  local time = hudparts.resolve(settings.Time, look, timeRole or "small")
  text.reach = labels.reach(settings)
  text.bars = { name = time, time = time, stacks = text.stacks }
  return text
end

-- The icon size of the row def and its labels' settings by BUFF_LABELS id: look's, or those of added, the record of an
-- added row, nil for a built-in one.
local function rowStyle(def, added, look)
  local settings = {}
  for _, label in ipairs(tileicon.BUFF_LABELS) do
    settings[label.id] = added and added.labels[label.id] or look.labels[def.name .. label.id]
  end
  return added and added.size or look.buffRows[def.name].size, settings
end

-- settings, a row's label settings by BUFF_LABELS id, with what own, an icon's src/settings/tileicon record, changes.
local function iconStyle(own, settings)
  local out = {}
  for id, setting in pairs(settings) do
    out[id] = tileicon.label(own, id, setting)
  end
  return out
end

-- The parts of the bar under an icon, a src/elements/icontile.
local BAR_PARTS = { "track", "fill", "stripes", "cover" }

-- Builds the bar under an icon, on the first use of it.
local function addBar(parts)
  local layer = parts.layer
  parts.track = icontile.add(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
  parts.fill = icontile.add(parts, rect(layer, COLOURS.dimText, 0, 0, 0, 0))
  parts.stripes = icontile.add(parts, draw.new(ui.Canvas, layer))
  parts.cover = icontile.add(parts, rect(layer, COLOURS.border, 0, 0, 0, 0))
end

-- Places an icon's label key by its resolved style r, barred while its row has a bar under each icon.
local function placeLabel(parts, key, r, barred)
  icontile.placeLabel(parts, key, r, barred and r.barred or 0)
end

-- Draws the bar under a placed icon, share of it full, in rgb or striped.
local function showBar(parts, share, rgb, striped)
  if parts.track == nil then
    addBar(parts)
  end
  set(parts.track, "hidden", false)
  set(parts.fill, "hidden", striped)
  set(parts.fill, "rgb", rgb)
  set(parts.stripes, "hidden", not striped)
  set(parts.cover, "hidden", not striped)
  local pixel, size = draw.px(parts.layer, 1), parts.size
  local tall, inner = draw.trim(parts.layer, BAR_H), size - 2 * pixel
  local deep = math.max(pixel, tall - 2 * pixel)
  local filled = share >= 1 and inner or draw.trim(parts.layer, inner * share)
  local x, top = parts.x, parts.y + size + parts.out + pixel
  pos(parts.track, x, top)
  draw.size(parts.track, size, tall)
  for _, part in ipairs({ parts.fill, parts.stripes }) do
    pos(part, x + pixel, top + pixel)
  end
  pos(parts.cover, x + pixel + filled, top + pixel)
  draw.size(parts.fill, filled, deep)
  draw.size(parts.cover, inner - filled, deep)
  if draw.stale(parts.stripes, inner, deep) then
    draw.size(parts.stripes, inner, deep)
    parts.stripes:Clear()
    for at = 0, inner - pixel, STRIPE + STRIPE_GAP do
      paint.rect(parts.stripes, at, 0, math.min(STRIPE, inner - at), deep, draw.opaque(COLOURS.highlight))
    end
  end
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
  placeLabel(parts, "name", r, barred)
  local _, _, side = icontile.labelBox(parts, false)
  if draw.stale(parts, name, side, r.points) then
    parts.fitted = (typed and textfit.cut or textfit.fit)(name, side, r.points)
  end
  styleFont(parts.name, r.font, look, false, r.rgb)
  set(parts.name, "hidden", false)
  set(parts.name, "content", r.outside and name or parts.fitted)
end

-- Shows a src/track/bufftimes model on parts, already placed, in shown, { look, size, bars }, bars drawing a bar under
-- the icon in drain, striped near a buff's end. text holds each label's style, and name is what its name label reads,
-- nil for none, typed when the player gave it. The icon dims under its time, which always has an outline. edge is the
-- border that marks it missing, with no time then, or near its end, in the colour its time takes too, or nil. Each
-- label stays where its setting puts it, over whatever else shows there.
local function showBuff(parts, model, shown, text, name, typed, edge, drain)
  local look, bars = shown.look, shown.bars
  local mark, marked, width = highlight.alert(bufftimes.upkeep(model), edge)
  local ending = marked == "solid" and colours.plain(mark) or nil
  local time = model.text ~= nil and text.time.on
  if parts.outline == nil then
    -- From the lowest up, as each draws over those built before it.
    highlight.canvas(parts, "outline")
    icontile.label(parts, "time", false)
    icontile.label(parts, "stacks", false)
  end
  highlight.show(parts, "outline", mark, marked, width)
  set(parts.icon, "hidden", false)
  draw.icon(parts.icon, model.icon or model.sprite)
  set(parts.icon, "alpha", time and TIMED_ALPHA or 1)
  placeLabel(parts, "time", text.time, bars)
  placeLabel(parts, "stacks", text.stacks, bars)
  showName(parts, name, typed, text.name, look, bars)
  styleFont(parts.time, text.time.fonts[labels.timeShare(model.text or "")], look, false, ending or text.time.rgb, true)
  styleFont(parts.stacks, text.stacks.font, look, false, text.stacks.rgb)
  set(parts.time, "hidden", not time)
  set(parts.time, "content", model.text or "")
  set(parts.stacks, "hidden", model.stacks == nil or not text.stacks.on)
  set(parts.stacks, "content", model.stacks or "")

  if bars and model.left ~= nil then
    showBar(parts, model.fill, drain, ending ~= nil)
  elseif parts.track ~= nil then
    for _, part in ipairs(BAR_PARTS) do
      set(parts[part], "hidden", true)
    end
  end
end

-- value with its unit, a plural, such as "1.2K charges", or where that is nil a count as "5 stacks" and any other
-- value, such as "47%", as it is.
local function countOf(value, unit)
  if value == nil or unit == nil and not value:find("%d$") then
    return value
  end
  unit = unit or "stacks"
  return value .. " " .. (value == "1" and unit:sub(1, -2) or unit)
end

-- A model's time left, such as "20s" or "6m", with its stacks, or its count in unit or other value, or nil, and whether
-- that holds a time.
local function statusOf(model, unit)
  local stacks = countOf(model.stacks, unit)
  if model.text == nil or model.text == "" then
    return stacks
  end
  if model.left == nil then
    return countOf(model.text, unit)
  end
  local time = model.text:match("%d$") and (model.text .. "s") or model.text
  return stacks and (time .. ", " .. stacks) or time, true
end

-- What the tooltip of model reads. found is its src/data/icons entry, kind what its row calls what it holds, and debuff
-- whether it is one.
local function tooltipOf(model, found, kind, debuff)
  local title = found.name or (debuff and "Unknown debuff" or "Unknown buff")
  local right, timed = statusOf(model, found.unit)
  return {
    icon = model.icon or model.sprite,
    title = title,
    left = KINDS[model.kind] or kind,
    right = right,
    timed = timed,
    info = found.info,
  }
end

-- Where timer bars w wide start, to line up with where the icons gather, size pixels square at align.
local function barsAt(align, size, w)
  local rowW = 2 * MARGIN + LINE * (size + GAP) - GAP
  if align == "left" then
    return MARGIN
  elseif align == "right" then
    return rowW - MARGIN - w
  end
  return (rowW - w) // 2
end

-- The size of a row's icons and the space between them, { size, gap }, for a full line of them about gap apart to be w
-- wide, which holds as buffs come and go, or nil for no w.
local function fitLine(w, grow, per, gap)
  if w == nil then
    return nil
  end
  local fit = {}
  fit.size, fit.gap = layout.fill(w, grow == "default" and LINE or layout.across(LINE, per, grow), gap)
  return fit
end

-- A row of icons on root for def, a buffrow.ROWS entry, or for an added row one whose added is its
-- src/settings/savedbuffrows record. It shows every buff it is given, or the first def.most. Its bounds span the shown
-- icons, at least one, so edit mode can drag an empty row, and lineH is how tall one line of them is.
--
-- - info(sprite, kind) is a src/data/icons index for the names and tooltips.
-- - colour(sprite, colourBy, entry) gives the rgb of a buff's timer bar, or nil for the row's, asked while the row's
--   record colours them per buff or by style. entry is what an added row holds the buff by.
-- - art(sprite, entry) gives the src/settings/tileicon record of how the player changed an icon, or nil.
function buffrow.create(root, def, tooltip, info, colour, art)
  -- What the row draws by, from the last update and look: { count, over, look, own, size, settings, text, bars, timers,
  -- entries, edges, background, border }, count being how many buffs it shows, over the way row.stack has lines go, own
  -- the icon size picked for it and size that drawn, settings its labels' settings by src/settings/tileicon BUFF_LABELS
  -- id and text what resolveText makes of them.
  local shown = { bars = false, over = "up" }
  -- resolveText of each icon with labels of its own, by its record, which a change to it replaces.
  local ownText = nil
  local layer = draw.new(ui.Layer, root)
  local row = { layer = layer, bounds = { x = 0, y = MARGIN, w = 0, h = 0 }, origin = { x = 0, y = 0 } }
  -- The tiles built so far, each as a buff first needs it, since building spare ones at load takes seconds.
  local tiles = {}

  local current = {}

  -- The timer bars, built on the first update that shows them, and the settings they draw with.
  local list = nil
  local barSettings = {}
  -- The width row.fit gave a full line, or nil.
  local fitted = nil

  -- Whether model is one to keep up: every one in the upkeep row, and in an added row each that says so.
  local function isKept(model)
    return def.kept or model.kept
  end

  -- The src/track/bufftimes upkeep state each icon last had, by sprite, for flash.due, and whether a tile flashes.
  local upkeeps = {}
  local flashing = false

  -- Whether the row can hold debuffs, whose borders have a part more.
  local debuffs = def.debuff or def.added ~= nil

  -- Whether model is a debuff: every one in a debuff row, and in an added row each that says its kind.
  local function isDebuff(model)
    return def.debuff or model.kind ~= nil
  end

  -- What model is called and does, as what it is: a buff, or a debuff on the player or the target.
  local function infoOf(model)
    return info(model.sprite, model.kind or def.tracks or "buffs")
  end

  -- Shows model's tooltip over its icon, at x, y in the layer and h tall, or hides it for no model or a hidden row.
  local function showModel(model, x, y, h)
    if model == nil or layer.hidden then
      tooltip.hide()
      return
    end
    tooltip.show(tooltipOf(model, infoOf(model), def.kind, isDebuff(model)), layer, x, y, h)
  end

  local function showTooltip(i)
    showModel(current[i], tiles[i].x, tiles[i].y, shown.size)
  end

  local hover = tooltip.hover(tiles, showTooltip)
  -- The bars' hover, whose index is a bar's place in the list.
  local barHover = nil
  local function showBarTooltip(i)
    local box = list.box(i)
    showModel(current[list.rank(i)], box.x, box.y, box.h)
  end

  -- Tile i, built, fitted and styled on its first use.
  local function tile(i)
    local parts = tiles[i]
    if parts == nil then
      parts = icontile.create(layer, debuffs)
      tiles[i] = parts
      hover.add(parts)
    end
    return parts
  end

  -- How the player changed the icon of the current model i, or nil.
  local function artOf(i)
    return art and art(current[i].sprite, shown.entries and shown.entries[i]) or nil
  end

  -- What the current model i's icon draws for field, as alerts.of, own its record or nil.
  local function alertOf(field, i, own)
    return alerts.of(field, isKept(current[i]), own, shown.timers, shown.look.alerts)
  end

  -- The colour the current model i's icon flashes in now, or nil for no flash.
  local function flashOf(i, own)
    local due = flash.due(upkeeps, current[i].sprite, bufftimes.upkeep(current[i]))
    return due and alertOf("alertFlash", i, own) or nil
  end

  -- The border of the current model i's icon: its own, or for a debuff in an added row its kind's, or the row's.
  local function borderOf(i, own)
    return own and own.border or shown.edges and shown.edges[current[i].kind] or shown.border
  end

  -- What the labels of an icon draw by, own its record or nil: its own settings, the row's for the rest.
  local function textOf(own)
    if own == nil or own.labels == nil then
      return shown.text
    end
    if ownText[own] == nil then
      ownText[own] = resolveText(iconStyle(own, shown.settings), shown.look, shown.size, def.timeRole)
    end
    return ownText[own]
  end

  -- How wide each of the row's timer bars is, or while it shows icons each of those.
  function row.width()
    local t = shown.timers
    if t == nil or t.show ~= "bars" then
      return shown.size
    end
    return fitted and timerlist.each(t, fitted) or t.width
  end

  -- Shows the current models as timer bars, lined up with where the icons gather.
  local function updateList()
    local models, t, entries, look = current, shown.timers, shown.entries, shown.look
    for _, parts in ipairs(tiles) do
      icontile.hide(parts)
    end
    hover.clear()
    if list == nil then
      barHover = tooltip.hover({}, showBarTooltip)
      list = timerlist.create(row, barHover, debuffs)
    end
    local n = shown.count
    for i = 1, n do
      local m = models[i]
      local e = list.entry(i)
      e.icon, e.text, e.stacks = m.icon or m.sprite, m.text, m.stacks
      e.rgb = t.colourBy ~= "row" and colour ~= nil and colour(m.sprite, t.colourBy, entries and entries[i]) or nil
      e.left, e.full, e.floor, e.missing, e.rank = m.left, m.full, m.floor, m.missing, i
      e.art = artOf(i)
      e.name, e.labels = t.name and (e.art and e.art.text or infoOf(m).name) or nil, textOf(e.art).bars
      e.edge, e.debuff = borderOf(i, e.art), isDebuff(m)
      e.mark, e.border, e.width = highlight.alert(bufftimes.upkeep(m), alertOf("alertBorder", i, e.art))
      e.flash = flashOf(i, e.art)
    end
    flash.forget(upkeeps, models, n, "sprite")
    local s = barSettings
    s.t, s.look, s.rgb = t, look, timerbars.rgb(t.colour, "buff")
    s.background, s.border, s.text = shown.background, shown.border, shown.text.bars
    local w = row.width()
    s.x, s.y, s.width, s.capacity, s.since = barsAt(def.align, shown.own, w), MARGIN, w, LINE, 0
    local moved = list.show(n, s)
    if barHover.index ~= nil then
      showBarTooltip(barHover.index)
    end
    return moved
  end

  -- Has the icons draw size pixels square, with their labels to match.
  local function sizeTo(size)
    if size ~= shown.size then
      shown.size, shown.text = size, resolveText(shown.settings, shown.look, size, def.timeRole)
      ownText = setmetatable({}, { __mode = "k" })
    end
  end

  -- Shows src/track/bufftimes models by timers, the row's src/settings/timerbars record: as icons, with a bar under
  -- each while it says so, or as a src/elements/timerlist. timers also says which way the icons grow, and their
  -- background and border. entries lists what an added row holds each by, a sprite or an ability key, and edges the
  -- borders of its debuffs by kind. Hides the row with none to show. Returns whether bounds changed.
  function row.update(models, timers, entries, edges)
    current, shown.count = models, math.min(#models, def.most or #models)
    set(layer, "hidden", shown.count == 0)
    local bars = timers ~= nil and timers.iconBar
    shown.bars, shown.timers, shown.entries, shown.edges = bars, timers, entries, edges
    shown.background = timerbars.tile(timers, "background")
    shown.border = timerbars.tile(timers, "border", def.debuff)
    if timers ~= nil and timers.show == "bars" then
      return updateList()
    end
    if list ~= nil then
      list.hide()
      barHover.clear()
    end
    local count = shown.count
    local out = icontile.reach(layer, shown.border, shown.own, def.debuff)
    local beside, under = buffrow.gaps(out, bars)
    local foot, grow = under - beside, timers ~= nil and timers.iconGrow or "default"
    local per, spread = timers ~= nil and timers.iconsPer or LINE, beside - GAP
    local fit = fitLine(fitted, grow, per, beside)
    sizeTo(fit and fit.size or shown.own)
    local reach = out
    for i = 1, count do
      local own = artOf(i)
      local border = icontile.reach(layer, borderOf(i, own), shown.size, isDebuff(models[i]))
      reach = math.max(reach, border, textOf(own).reach)
    end
    local line = layout.line(count, LINE, shown.own, foot, GAP, MARGIN, def.align, grow, spread, per, shown.over, fit)
    layout.widen(line, hudparts.whole(layer, math.max(0, reach - MARGIN)))
    row.lineH = shown.size + foot
    local b = line.bounds
    local moved = hudparts.setBounds(row, b.x, b.y, b.w, b.h, line.first)
    moved = hudparts.setOrigin(row, line.originX, line.originY) or moved
    -- A label moved under its icon has the bar's room whether or not the bar shows.
    draw.size(layer, line.layerW, line.layerH + math.max(0, BAR_SPACE - foot))
    for i = 1, count do
      local parts, own, debuff = tile(i), artOf(i), isDebuff(models[i])
      local border = borderOf(i, own)
      local x, y = layout.at(line, i)
      icontile.place(parts, x, y, shown.size, own and own.background or shown.background, border, debuff)
      local text, typed = textOf(own), own ~= nil and own.text or nil
      local name = text.name.on and (typed or infoOf(models[i]).name) or nil
      local edge, drain = alertOf("alertBorder", i, own), debuff and drainOf(border) or COLOURS.dimText
      showBuff(parts, models[i], shown, text, name, typed ~= nil, edge, drain)
      local rgb = flashOf(i, own)
      if rgb ~= nil then
        flash.start(parts, rgb)
        flashing = true
      end
    end
    flash.forget(upkeeps, models, count, "sprite")
    for i = count + 1, #tiles do
      icontile.hide(tiles[i])
    end
    if hover.index ~= nil then
      showTooltip(hover.index)
    end
    return moved
  end

  -- An added row's src/settings/savedbuffrows record, whose size and labels it takes in place of its look's.
  local added = def.added

  -- Sizes and styles the tiles for look and the row's own settings. Returns whether bounds changed.
  local function apply(look)
    shown.look = look
    shown.own, shown.settings = rowStyle(def, added, look)
    shown.size = nil
    sizeTo(shown.own)
    return row.update(current, shown.timers, shown.entries, shown.edges)
  end

  -- Refits the icons when a src/settings/style look changes their size or a text height. Returns whether bounds
  -- changed.
  function row.setLook(look)
    return look ~= shown.look and apply(look)
  end

  row.setLook(DEFAULT_LOOK)
  -- Makes a full line of the row's icons or bars w wide, or for nil each its own size.
  function row.fit(w)
    if w ~= fitted then
      fitted = w
      row.update(current, shown.timers, shown.entries, shown.edges)
    end
  end
  -- Has lines past the first go way, "up" or "down", while Grow direction is Default. Returns whether bounds changed.
  function row.stack(way)
    local turned = way ~= shown.over
    shown.over = way
    return turned and shown.count > LINE and apply(shown.look)
  end
  -- Gives an added row its record's icon size and labels. Returns whether bounds changed.
  function row.configure(record)
    added = record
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
  -- The box in the layer of the icon or timer bar of model i, { x, y, w, h }, or nil past those the row shows.
  -- Timer bars take the models' order only while each has as long left.
  function row.box(i)
    if i > shown.count then
      return nil
    elseif shown.timers.show == "bars" then
      return list.box(i)
    end
    return { x = tiles[i].x, y = tiles[i].y, w = shown.size, h = shown.size }
  end
  -- Frees the row's components, as an added row is deleted.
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

return buffrow

-- A list of timer bars on an element's layer, as src/aurarow and src/cooldowngroup draw when a src/timerbars record
-- shows them as bars: one bar per buff, debuff or cooling ability, each with its icon, name, stacks and time, and a
-- fill that drains as a buff runs out or fills as an ability comes back. The list grows down or up from its place,
-- keeping that edge still. Each bar is built on its first use and reused: an edge round the icon, the icon, the bar's
-- track and fill, and labels for the name and time, with one for stacks built when a bar first shows some. A debuff's
-- icon has a coloured ring just inside its edge, so the edge and the track outline the whole bar alike.
local draw = require("src/draw")
local highlight = require("src/highlight")
local hudparts = require("src/hudparts")
local labels = require("src/labels")
local tileicon = require("src/tileicon")
local zoomicon = require("src/zoomicon")

local timerlist = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont

timerlist.GAP = 2
-- The room a bar's time takes at its right end, and the gap between a thin bar's icon and its text.
local TIME_W = 34
local PAD = 4
-- A server tick, past which a draining bar waits for the next tick's time.
local TICK = 0.6

-- Sorts by time left, untimed last, keeping the given order among equals.
local function sooner(a, b)
  if a.value ~= b.value then
    return a.value < b.value
  end
  return a.rank < b.rank
end
local function later(a, b)
  if a.value ~= b.value then
    return a.value > b.value
  end
  return a.rank < b.rank
end

-- Sorts the first n of entries, each { left, rank }, into sorted, a list reused between calls, by time left: the
-- longest at the bottom when longest is true, else at the top, for a list growing grow, "down" or "up", from its first
-- bar. An entry with no time sorts as the longest. Returns sorted.
function timerlist.order(entries, n, longest, grow, sorted)
  for i = 1, n do
    local e = entries[i]
    e.value = e.left or math.huge
    sorted[i] = e
  end
  for i = #sorted, n + 1, -1 do
    sorted[i] = nil
  end
  table.sort(sorted, (longest == (grow == "down")) and sooner or later)
  return sorted
end

-- The geometry of a list of count of at most capacity bars, h tall, w wide, growing grow from its first bar's top left
-- at x, y from its place: the origin, the point in the layer the place is, the layer's w and h, the y in the layer of
-- the first bar and the step to each next one, and bounds, the shown bars from the place, at least one.
function timerlist.layout(count, capacity, w, h, grow, x, y)
  local step = h + timerlist.GAP
  local up = grow == "up"
  local originX = math.max(0, -x)
  local originY = up and math.max(0, (capacity - 1) * step - y) or math.max(0, -y)
  local firstY = y + originY
  local shown = math.max(1, count)
  return {
    originX = originX,
    originY = originY,
    w = originX + x + w,
    h = up and firstY + h or firstY + capacity * step - timerlist.GAP,
    firstX = originX + x,
    firstY = firstY,
    step = up and -step or step,
    bounds = { x = x, y = up and y - (shown - 1) * step or y, w = w, h = shown * step - timerlist.GAP },
  }
end

-- A bar's parts, with the list of all but its stacks, which hide together.
local function slot(layer, ringed)
  local s = {
    layer = layer,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    ring = ringed and rect(layer, COLOURS.border, 0, 0, 0, 0) or nil,
    background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0),
    icon = draw.new(ui.Sprite, layer),
    track = rect(layer, COLOURS.border, 0, 0, 0, 0),
    fill = rect(layer, COLOURS.highlight, 0, 0, 0, 0),
    name = draw.text(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 0, 0),
    time = draw.text(layer, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0),
  }
  s.parts = { s.edge, s.background, s.icon, s.track, s.fill, s.name, s.time }
  if ringed then
    s.parts[#s.parts + 1] = s.ring
  end
  return s
end

local function hideSlot(s)
  draw.hideAll(s.parts, true)
  if s.stacks ~= nil then
    set(s.stacks, "hidden", true)
  end
  highlight.hide(s, "outline")
  s.left = nil
end

-- Shows entry e's icon zoomed on slot s in place of its own, inset from the tile's sides, or hides it. Built when first
-- needed, and the stacks, which draw over it, are built again after it.
local function showZoom(s, zoomed, e, inset)
  if not zoomed then
    if s.clip ~= nil then
      set(s.clip, "hidden", true)
    end
    return
  end
  if s.clip == nil then
    s.clip, s.zoom = zoomicon.create(s.layer)
    s.parts[#s.parts + 1] = s.clip
    if s.stacks ~= nil then
      draw.drop(s.stacks)
      s.stacks = nil
    end
  end
  set(s.clip, "hidden", false)
  local side = s.size - 2 * inset
  pos(s.clip, s.x + inset, s.y + inset)
  draw.size(s.clip, side, side)
  draw.icon(s.zoom, e.icon)
  zoomicon.place(s.zoom, side, e.art)
end

-- The fill width of slot s, since seconds after the server tick its entry was read at.
local function fillWidth(s, since)
  if s.left == nil then
    return s.missing and 0 or s.inner
  end
  if s.full == nil or s.full <= 0 then
    return 0
  end
  local share
  if s.count then
    share = 1 - math.max(0, s.left - since) / s.full
  else
    share = math.max(s.left - math.min(since, TICK), s.floor) / s.full
  end
  return math.floor(s.inner * math.max(0, math.min(1, share)))
end

local function showFill(s, since)
  local w = fillWidth(s, since)
  set(s.fill, "hidden", w <= 0)
  if w > 0 then
    draw.size(s.fill, w, s.fillH)
  end
end

-- Shows a cooling ability's whole seconds left, since seconds after the server tick, rounded up so it reads 1 until
-- the tick that readies it.
local function showSeconds(s, since)
  local second = math.max(1, math.ceil(s.left - since - 1e-6))
  if second ~= s.second then
    s.second = second
    set(s.time, "content", tostring(second))
  end
end

-- name with stacks after it, as a bar with no icon shows them, cut to w pixels at points; kept until one changes.
local function nameText(s, name, stacks, w, points)
  if s.rawName ~= name or s.rawStacks ~= stacks or s.nameW ~= w or s.namePoints ~= points then
    s.rawName, s.rawStacks, s.nameW, s.namePoints = name, stacks, w, points
    local line = name ~= nil and labels.fit(name, w, points) or ""
    if stacks ~= nil then
      line = line == "" and ("(" .. stacks .. ")") or (line .. " (" .. stacks .. ")")
    end
    s.nameText = line
  end
  return s.nameText
end

-- A list drawn on the layer of element, a src/view element with an origin, whose layer it sizes and whose bounds and
-- origin it sets. show(n, settings) shows the first n of the entries entry(i) returns, reused between calls, sorted by
-- time left, and update(entries, n, settings) the first n of entries in the order given. Both return whether the bounds
-- or origin changed.
-- An entry is { icon, art, name, text, stacks, left, full, floor, count, missing, rgb, ring, mark, border, rank }: art
-- is the src/tileicon record icon zooms by, or nil, left and full are seconds at the server tick, floor the least left
-- can be before the next one, count marks a cooling ability whose bar fills and whose seconds count down, missing a
-- Keep up buff that is not running, rgb a fill colour of its own, ring the colour of a debuff's ring, or nil, drawn
-- only on a list created ringed, and mark the colour of a src/highlight border round the icon, or nil, which a solid
-- one gives the time too. settings is { t, look, text, rgb, background, x, y, capacity, since }: t a src/timerbars
-- record, text the { name, time, stacks } labels' { font, rgb, on, points }, rgb the fill colour of a bar with none of
-- its own, x and y the first bar's place, capacity the most bars, and since the seconds after the server tick the
-- entries were read at.
-- step(since) moves the fills, and the seconds of cooling abilities, since seconds after the server tick. hide() hides
-- every bar. With hover, a src/tooltip hover, each bar's icon edge is added to it as the bar is built, so its index is
-- the bar's place in the list, place(i) gives bar i's icon x, y and size in the layer, and rank(i) its entry's rank.
function timerlist.create(element, hover, ringed)
  local layer = element.layer
  local slots = {}
  local count = 0
  local moving = 0
  local held, sorted = {}, {}
  local list = {}

  function list.entry(i)
    held[i] = held[i] or {}
    return held[i]
  end

  function list.show(n, settings)
    timerlist.order(held, n, settings.t.longest, settings.t.grow, sorted)
    return list.update(sorted, n, settings)
  end

  function list.update(entries, n, settings)
    local t, look, text, since = settings.t, settings.look, settings.text, settings.since
    n = math.min(n, settings.capacity)
    local w, h = t.width, t.height
    local g = timerlist.layout(n, settings.capacity, w, h, t.grow, settings.x, settings.y)
    local b = g.bounds
    local moved = hudparts.setBounds(element, b.x, b.y, b.w, b.h)
    moved = hudparts.setOrigin(element, g.originX, g.originY) or moved
    draw.size(layer, g.w, g.h)

    local thick = t.style == "thick"
    local iconW = t.icon and h or 0
    local barX = thick and iconW or (t.icon and iconW + PAD or 0)
    local thinH = math.max(4, h // 4)
    local textH = thick and h or h - thinH - 1
    local trackY = thick and 0 or h - thinH
    local trackH = thick and h or thinH
    local inner = w - barX - (t.icon and thick and 1 or 2)
    local textX = thick and barX + PAD or barX
    local timeX = w - (thick and PAD or 0) - TIME_W
    local nameW = timeX - textX
    local stacksOnIcon = t.icon
    moving = 0
    count = n
    for i = 1, n do
      local e = entries[i]
      local s = slots[i]
      if s == nil then
        s = slot(layer, ringed)
        slots[i] = s
        if hover ~= nil then
          hover.add(s)
        end
      end
      local sx, sy = g.firstX, g.firstY + (i - 1) * g.step
      s.x, s.y, s.size = sx, sy, h
      local zoomed = t.icon and e.icon ~= nil and tileicon.clips(e.art)
      set(s.edge, "hidden", not t.icon)
      set(s.background, "hidden", not t.icon)
      set(s.icon, "hidden", not t.icon or zoomed or e.icon == nil)
      local ring = ringed and t.icon and e.ring or nil
      local inset = ring and 2 or 1
      local side = h - 2 * inset
      if s.ring ~= nil then
        set(s.ring, "hidden", ring == nil)
        set(s.ring, "rgb", ring or COLOURS.border)
        pos(s.ring, sx + 1, sy + 1)
        draw.size(s.ring, h - 2, h - 2)
      end
      showZoom(s, zoomed, e, inset)
      if t.icon then
        pos(s.edge, sx, sy)
        draw.size(s.edge, h, h)
        pos(s.background, sx + inset, sy + inset)
        draw.size(s.background, side, side)
        set(s.background, "rgb", e.art and e.art.background or settings.background or tileicon.BACKGROUND)
        pos(s.icon, sx + inset, sy + inset)
        draw.size(s.icon, side, side)
        if e.icon ~= nil then
          draw.icon(s.icon, e.icon)
        end
      end
      highlight.show(s, "outline", e.mark, t.icon and e.mark ~= nil and e.border or "none")
      set(s.track, "hidden", false)
      pos(s.track, sx + barX, sy + trackY)
      draw.size(s.track, w - barX, trackH)
      set(s.fill, "rgb", e.rgb or settings.rgb)
      pos(s.fill, sx + barX + (t.icon and thick and 0 or 1), sy + trackY + 1)
      s.fillH = trackH - 2
      s.inner, s.left, s.full, s.floor, s.count, s.missing = inner, e.left, e.full, e.floor or 0, e.count, e.missing
      if s.left ~= nil and s.full ~= nil then
        moving = moving + 1
      end
      showFill(s, since)

      local stacks = text.stacks.on and e.stacks or nil
      local name = t.name and e.name or nil
      local line = nameText(s, name, not stacksOnIcon and stacks or nil, nameW, text.name.points)
      set(s.name, "hidden", line == "")
      set(s.name, "content", line)
      pos(s.name, sx + textX, sy)
      draw.size(s.name, nameW, textH)
      styleFont(s.name, text.name.font, look, false, text.name.rgb)
      local timeShown = text.time.on and (e.count or e.text ~= nil)
      set(s.time, "hidden", not timeShown)
      if e.count then
        s.second = nil
        showSeconds(s, since)
      elseif timeShown then
        set(s.time, "content", e.text)
      end
      pos(s.time, sx + timeX, sy)
      draw.size(s.time, TIME_W, textH)
      styleFont(s.time, text.time.font, look, false, e.border == "solid" and e.mark or text.time.rgb)

      local onIcon = stacksOnIcon and stacks ~= nil
      if onIcon and s.stacks == nil then
        s.stacks = draw.text(layer, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
      end
      if s.stacks ~= nil then
        set(s.stacks, "hidden", not onIcon)
        if onIcon then
          set(s.stacks, "content", stacks)
          local stacksH = math.min(12, h)
          pos(s.stacks, sx + 1, sy + h - stacksH)
          draw.size(s.stacks, h - 3, stacksH)
          styleFont(s.stacks, text.stacks.font, look, false, text.stacks.rgb)
        end
      end
    end
    for i = n + 1, #slots do
      hideSlot(slots[i])
    end
    return moved
  end

  function list.step(since)
    if moving == 0 then
      return
    end
    for i = 1, count do
      local s = slots[i]
      if s.left ~= nil and s.full ~= nil then
        showFill(s, since)
        if s.count then
          showSeconds(s, since)
        end
      end
    end
  end

  function list.place(i)
    local s = slots[i]
    return s.x, s.y, s.size
  end

  function list.rank(i)
    return sorted[i] and sorted[i].rank
  end

  function list.hide()
    for _, s in ipairs(slots) do
      hideSlot(s)
    end
    count = 0
    moving = 0
  end

  return list
end

return timerlist

-- A list of timer bars, one per buff, debuff or cooling ability, as src/elements/aurarow and
-- src/elements/cooldowngroup draw them when a src/settings/timerbars record shows bars. Each has its icon, name,
-- stacks and time, and a fill that drains as a buff runs out or grows as an ability comes back. The list grows from
-- its place the way its record says, and builds each bar on its first use.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local flash = require("src/elements/flash")
local grows = require("src/lib/grows")
local highlight = require("src/elements/highlight")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")
local zoomicon = require("src/elements/zoomicon")

local timerlist = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS
local styleFont = hudparts.styleFont

timerlist.GAP = 2
-- The space between two bars side by side, which keeps one's time apart from the next one's name.
local BESIDE = 8
-- The room a bar's time takes at its right end, and the gap between a thin bar's icon and its text.
local TIME_W = 34
local PAD = 4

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
-- longest at the bottom when longest is true, else at the top, for a list growing the way of grow, a src/lib/grows id,
-- from its first bar. One line that runs sideways counts its last bar as the bottom. An entry with no time sorts as
-- the longest. Returns sorted.
function timerlist.order(entries, n, longest, grow, sorted)
  for i = 1, n do
    local e = entries[i]
    e.value = e.left or math.huge
    sorted[i] = e
  end
  for i = #sorted, n + 1, -1 do
    sorted[i] = nil
  end
  table.sort(sorted, (longest == (grows.BY_ID[grow].y ~= "up")) and sooner or later)
  return sorted
end

-- The src/lib/layout cells of a list of count of at most capacity bars, h tall and w wide, that grows the way of grow
-- in lines of up to per from its first bar's top left at x, y from its place. hold is the first bar's box, for a list
-- that grows sideways.
function timerlist.layout(count, capacity, w, h, grow, x, y, per)
  local g = { count = count, max = capacity, per = per, grow = grow, room = 1, lines = 1, x = x, y = y, w = w, h = h }
  g.stepX, g.stepY, g.margin = w + BESIDE, h + timerlist.GAP, 0
  layout.cells(g)
  if g.way.x ~= nil then
    g.hold = { x = x, y = y, w = w, h = h }
  end
  return g
end

-- How many of t's bars, a src/settings/timerbars record, stand side by side across what they are anchored to.
local function abreast(t)
  local way = grows.BY_ID[t.grow]
  return way.stacks and not way.column and t.barsPer or 1
end

-- How wide a line of t's bars is with each w wide, and how wide each is for a line across wide.
function timerlist.across(t, w)
  return abreast(t) * (w + BESIDE) - BESIDE
end
function timerlist.each(t, across)
  return math.max(timerbars.WIDTH.min, (across + BESIDE) // abreast(t) - BESIDE)
end

-- A bar's parts, with the list of all but its icon's and its stacks, which hide together.
local function slot(layer, debuffs)
  local s = icontile.create(layer, debuffs)
  -- The bar meets the icon, so a border never goes round it.
  s.snug = true
  s.border = boxborder.create(layer)
  s.fill = rect(layer, COLOURS.highlight, 0, 0, 0, 0)
  s.border.cover()
  s.name = draw.text(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, 0, 0)
  s.time = draw.text(layer, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, 0, 0, 0, 0)
  s.parts = { s.fill, s.name, s.time, table.unpack(s.border.parts) }
  return s
end

local function hideSlot(s)
  draw.hideAll(s.all, true)
  draw.hideAll(s.parts, true)
  if s.stacks ~= nil then
    set(s.stacks, "hidden", true)
  end
  highlight.hide(s, "outline")
  flash.stop(s)
  s.remaining = nil
end

-- Builds what shows slot s's icon zoomed, and again what draws over it: the icon's border and the stacks.
local function buildZoom(s)
  s.clip, s.zoom = zoomicon.create(s.layer)
  s.all[#s.all + 1] = s.clip
  icontile.addFrame(s)
  if s.stacks ~= nil then
    draw.drop(s.stacks)
    s.stacks = nil
  end
end

-- Shows entry e's icon zoomed on slot s in place of its own, or hides it.
local function showZoom(s, zoomed, e)
  if not zoomed then
    if s.clip ~= nil then
      set(s.clip, "hidden", true)
    end
    return
  end
  set(s.clip, "hidden", false)
  local side = s.size - 2 * s.inset
  pos(s.clip, s.x + s.inset, s.y + s.inset)
  draw.size(s.clip, side, side)
  draw.icon(s.zoom, e.icon)
  zoomicon.place(s.zoom, side, e.art)
end

-- The fill width of slot s, since seconds after the server tick its entry was read at.
local function fillWidth(s, since)
  if s.remaining == nil then
    return s.missing and 0 or s.inner
  end
  if s.full == nil or s.full <= 0 then
    return 0
  end
  local share
  if s.count then
    share = 1 - math.max(0, s.remaining - since) / s.full
  else
    share = math.max(s.remaining - math.min(since, util.TICK), s.floor) / s.full
  end
  return math.floor(s.inner * clamp(share, 0, 1))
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
  local second = util.secondsLeft(s.remaining, since)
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

-- A list on the layer of element, a src/elements/view element with an origin, whose layer it sizes and whose bounds
-- and origin it sets. hover, or nil, is a src/ui/tooltip hover that takes each bar's icon, its index the bar's place
-- in the list, and debuffs says entries can be debuffs.
function timerlist.create(element, hover, debuffs)
  local layer = element.layer
  local slots = {}
  local count = 0
  local moving, flashing = 0, false
  local held, sorted = {}, {}
  local list = {}

  -- Entry i to fill in for show, reused between calls: { icon, name, text, stacks, rank }, with art the
  -- src/settings/tileicon record its icon is drawn by, labels its own text as show takes it, rgb its own fill colour,
  -- edge its own icon border, debuff whether that is a debuff's, mark, border and width a src/elements/highlight round
  -- the icon, and flash the colour it flashes in now or nil. left and full are seconds at the server tick, floor the
  -- least left can be before the next. count marks a cooling ability, which fills and counts down, and missing a Keep
  -- up buff that is not running.
  function list.entry(i)
    held[i] = held[i] or {}
    return held[i]
  end

  -- Shows the first n entries, sorted by time left, and returns whether the element's bounds or origin changed.
  -- settings holds t, a src/settings/timerbars record, the look, text, the { name, time, stacks } labels' resolved
  -- styles, rgb, background and border, the fill, icon background and src/settings/tileborder of an entry with none of
  -- its own, x and y, the first bar's place, width, that of a bar in place of t's, capacity, the most bars, and since,
  -- the seconds from the server tick the entries were read at.
  function list.show(n, settings)
    timerlist.order(held, n, settings.t.longest, settings.t.grow, sorted)
    return list.update(sorted, n, settings)
  end

  -- show for the first n of entries in the order given.
  function list.update(entries, n, settings)
    local t, look, since = settings.t, settings.look, settings.since
    n = math.min(n, settings.capacity)
    local w, h = settings.width or t.width, t.height
    local g = timerlist.layout(n, settings.capacity, w, h, t.grow, settings.x, settings.y, t.barsPer)
    local b = g.bounds
    local moved = hudparts.setBounds(element, b.x, b.y, b.w, b.h, g.hold)
    moved = hudparts.setOrigin(element, g.originX, g.originY) or moved
    draw.size(layer, g.layerW, g.layerH)

    local thick = t.style == "thick"
    local iconW = t.icon and h or 0
    local barX = thick and iconW or (t.icon and iconW + PAD or 0)
    local thinH = math.max(4, h // 4)
    local textH = thick and h or h - thinH - 1
    local trackY = thick and 0 or h - thinH
    local trackH = thick and h or thinH
    local textX = thick and barX + PAD or barX
    local timeX = w - (thick and PAD or 0) - TIME_W
    local nameW = timeX - textX
    local stacksOnIcon = t.icon
    -- The bars take the shape of their row's icon borders.
    local shape = settings.border.rounded and "rounded" or "square"
    moving = 0
    count = n
    for i = 1, n do
      local e = entries[i]
      local text = e.labels or settings.text
      local s = slots[i]
      if s == nil then
        s = slot(layer, debuffs)
        slots[i] = s
        if hover ~= nil then
          hover.add(s)
        end
      end
      local sx, sy = layout.at(g, i)
      local zoomed = t.icon and e.icon ~= nil and tileicon.clips(e.art)
      if zoomed and s.clip == nil then
        buildZoom(s)
      end
      if t.icon then
        local art = e.art
        local background = art and art.background or settings.background
        icontile.place(s, sx, sy, h, background, e.edge or art and art.border or settings.border, e.debuff)
        set(s.icon, "hidden", zoomed or e.icon == nil)
        if e.icon ~= nil then
          draw.icon(s.icon, e.icon)
        end
      else
        s.x, s.y, s.size = sx, sy, h
        draw.hideAll(s.all, true)
      end
      showZoom(s, zoomed, e)
      highlight.show(s, "outline", e.mark, t.icon and e.mark ~= nil and e.border or "none", e.width)
      if t.icon and e.flash ~= nil then
        flash.start(s, e.flash)
        flashing = true
      end
      local edge = s.border.place(sx + barX, sy + trackY, w - barX, trackH, shape)
      -- A black line beside an icon is that icon's.
      local lead = edge == 1 and t.icon and thick and 0 or edge
      set(s.fill, "rgb", e.rgb or settings.rgb)
      pos(s.fill, sx + barX + lead, sy + trackY + edge)
      s.fillH = trackH - 2 * edge
      s.inner, s.remaining, s.full, s.floor, s.count, s.missing =
        w - barX - lead - edge, e.left, e.full, e.floor or 0, e.count, e.missing
      if s.remaining ~= nil and s.full ~= nil then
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
      styleFont(s.time, text.time.font, look, false, e.border == "solid" and colour.plain(e.mark) or text.time.rgb)

      local onIcon = stacksOnIcon and stacks ~= nil
      if onIcon and s.stacks == nil then
        -- The border that marks the icon goes under them.
        highlight.canvas(s, "outline")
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

  -- Moves the fills, and the seconds of cooling abilities, to since seconds after the server tick, and plays the icons'
  -- flashes on by seconds.
  function list.step(since, seconds)
    flashing = flashing and flash.play(slots, seconds)
    if moving == 0 then
      return
    end
    for i = 1, count do
      local s = slots[i]
      if s.remaining ~= nil and s.full ~= nil then
        showFill(s, since)
        if s.count then
          showSeconds(s, since)
        end
      end
    end
  end

  -- Bar i's icon's x, y and size in the layer.
  function list.place(i)
    local s = slots[i]
    return s.x, s.y, s.size
  end

  -- The rank of the entry bar i shows, or nil.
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

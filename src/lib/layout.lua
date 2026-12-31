-- Pure geometry for HUD anchors and snapping. Rects are { x, y, w, h } in UI units from the game window's
-- bottom center, the space saved positions use. An anchor is { target, side, align, gap, offset }: the
-- element sits gap pixels outside target's side, with its align edge or center offset from target's.
local grows = require("src/lib/grows")
local util = require("src/lib/util")

local layout = {}

-- The tiles a cooldown bar's box fits before it grows, which fixes where its edges sit.
layout.BASE_TILES = 20

-- Alignments each side offers, in the order edit mode lists them.
layout.ALIGNS = {
  left = { "top", "center", "bottom" },
  right = { "top", "center", "bottom" },
  top = { "left", "center", "right" },
  bottom = { "left", "center", "right" },
}

-- The window rect of an element at pos, a { x, y } layer position, showing bounds inside its layer.
function layout.rect(pos, bounds)
  return { x = pos.x + bounds.x, y = pos.y + bounds.y, w = bounds.w, h = bounds.h }
end

-- The box round two rects.
function layout.round(a, b)
  local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
  return { x = x, y = y, w = math.max(a.x + a.w, b.x + b.w) - x, h = math.max(a.y + a.h, b.y + b.h) - y }
end

-- rects, a list, each scale times as large and as far away.
function layout.scaled(rects, scale)
  local out = {}
  for i, r in ipairs(rects) do
    out[i] = { x = r.x * scale, y = r.y * scale, w = r.w * scale, h = r.h * scale }
  end
  return out
end

-- The part of an element's bounds that its position or anchor places: first, the box of its first icon or line, for one
-- that grows from there, else the whole.
function layout.placedPart(bounds)
  return bounds.first or bounds
end

-- The box an element, one of src/elements/view's, takes up: its bounds, or with a border round those, what that is in.
function layout.boxOf(element)
  return element.outerBox or element.bounds
end

-- Where the point anchorX across and anchorY down a window w by h, each a fraction of it, is from its bottom middle.
local function pointOf(anchorX, anchorY, w, h)
  return math.floor((anchorX - 0.5) * w), math.floor((anchorY - 1) * h)
end

-- at, a place { x, y, anchorX, anchorY } from a point of a window w by h, as one from the window's bottom middle.
function layout.fromMiddle(at, w, h)
  local x, y = pointOf(at.anchorX, at.anchorY, w, h)
  return { x = at.x + x, y = at.y + y, anchorX = 0.5, anchorY = 1 }
end

-- at, such a place, as one from the edges it is near: the window's left or right side and its top, or else the middle
-- and the bottom. Kept from there, an element at an edge stays at it in a window of another size, which the HUD's scale
-- gives it too.
function layout.fromEdge(at, w, h)
  local middle = layout.fromMiddle(at, w, h)
  local anchorX = middle.x < -w / 3 and 0 or middle.x > w / 4 and 1 or 0.5
  local anchorY = middle.y < -h * 2 / 3 and 0 or 1
  local x, y = pointOf(anchorX, anchorY, w, h)
  return { x = middle.x - x, y = middle.y - y, anchorX = anchorX, anchorY = anchorY }
end

-- Start of a span of length size aligned to the span from start to start + length, before the offset.
local function aligned(align, start, length, size)
  if align == "center" then
    return start + (length - size) // 2
  end
  if align == "right" or align == "bottom" then
    return start + length - size
  end
  return start
end

-- x and y of a w by h child placed by anchor against target, a rect.
function layout.place(anchor, target, w, h)
  local side = anchor.side
  local gap = anchor.gap
  local offset = anchor.offset
  if side == "left" or side == "right" then
    local x = side == "left" and target.x - gap - w or target.x + target.w + gap
    return x, aligned(anchor.align, target.y, target.h, h) + offset
  end
  local y = side == "top" and target.y - gap - h or target.y + target.h + gap
  return aligned(anchor.align, target.x, target.w, w) + offset, y
end

-- More lines of an element keep clear of what it is placed against while that is within so many lines of its first.
local CLEAR_LINES = 3

-- The way more lines of an element go, "up" or "down", from line, the rect of its first, in a window h tall: away from
-- target, the rect it is placed against or nil, while that is close over or under it, or else from the nearer of the
-- window's top and bottom. A way with no room for one more line is never taken.
function layout.clearWay(line, target, h)
  local up = line.y + line.h / 2 > -h / 2
  if target ~= nil then
    local under, over = target.y - line.y - line.h, line.y - target.y - target.h
    local least, most = -line.h / 2, CLEAR_LINES * line.h
    up = under > least and under < most or up and not (over > least and over < most)
  end
  if up then
    return line.y - line.h < -h and "down" or "up"
  end
  return line.y + 2 * line.h > 0 and "up" or "down"
end

local NO_BOUNDS = { x = 0, y = 0, w = 0, h = 0 }
-- How far an element with a home sits from it, across or down, before what hangs from it closes up.
local REACH = 24

-- The edge of target, a rect, that anchor's side faces, moved along by its offset, as a rect with no depth.
local function edgeOf(target, anchor)
  local side, offset = anchor.side, anchor.offset
  if side == "left" or side == "right" then
    return { x = side == "left" and target.x or target.x + target.w, y = target.y + offset, w = 0, h = target.h }
  end
  return { x = target.x + offset, y = side == "top" and target.y or target.y + target.h, w = target.w, h = 0 }
end

-- Positions for every element in bounds, each one's shown rect inside its layer by name: anchored ones placed against
-- their targets' resolved rects, the rest at their entry in positions. Also returns the rect each anchored element was
-- placed against, for capturing its gap and offset back, and the name of the element that rect is of.
--
-- homes gives, by name, the anchor an element last had. While the element is away from there or shows nothing, what is
-- anchored to it is placed against the home's own target, which closes the gap it left.
function layout.resolve(positions, anchors, bounds, homes)
  local out = {}
  local rects = {}
  local against, onto = {}, {}
  local visiting = {}

  -- name's bounds, or none for an element placed or anchored but not built, such as an empty buff row.
  local function boundsOf(name)
    return bounds[name] or (positions[name] ~= nil or anchors[name] ~= nil) and NO_BOUNDS or nil
  end

  local resolveOne

  -- The rect of name, resolved to position.
  local function rectOf(name, position)
    return rects[name] or layout.rect(position, boundsOf(name))
  end

  -- What an element anchored by anchor to target, a rect, is placed against: target, or once target has gone more
  -- than REACH from where its home puts it, or has no depth there, its home target's edge. An anchor on another side
  -- of target, or one that says follow, keeps to target. Also returns the name of the one it is.
  local function placedAgainst(anchor, target)
    local home = homes ~= nil and homes[anchor.target] or nil
    if home == nil or anchor.follow or home.side ~= anchor.side or boundsOf(home.target) == nil then
      return target, anchor.target
    end
    if visiting[home.target] and out[home.target] == nil then
      return target, anchor.target
    end
    local base = rectOf(home.target, resolveOne(home.target))
    local first = boundsOf(anchor.target).first
    local at = first and layout.rect(out[anchor.target], first) or target
    local x, y = layout.place(home, base, at.w, at.h)
    local near = math.abs(at.x - x) <= REACH and math.abs(at.y - y) <= REACH
    if near and (target.h > 0 or math.abs(home.gap) > REACH) then
      return target, anchor.target
    end
    return edgeOf(base, home), home.target
  end

  function resolveOne(name)
    if out[name] ~= nil then
      return out[name]
    end
    local anchor = anchors[name]
    if anchor == nil or boundsOf(anchor.target) == nil or visiting[name] then
      out[name] = positions[name]
      return out[name]
    end
    visiting[name] = true
    local position = resolveOne(anchor.target)
    local target, under = placedAgainst(anchor, rectOf(anchor.target, position))
    against[name], onto[name] = target, under
    local b = layout.placedPart(boundsOf(name))
    local x, y
    -- One with no size takes no gap either, so what is anchored to it meets its target's edge.
    if b.w == 0 and b.h == 0 then
      rects[name] = edgeOf(target, anchor)
      x, y = rects[name].x, rects[name].y
    else
      x, y = layout.place(anchor, target, b.w, b.h)
    end
    out[name] = { x = x - b.x, y = y - b.y, anchorX = 0.5, anchorY = 1 }
    return out[name]
  end

  for name in pairs(bounds) do
    resolveOne(name)
  end
  return out, against, onto
end

-- The { side, align, gap, offset } that resolve turns back into child, a rect, against target, a rect.
function layout.capture(child, target, side, align)
  local anchor = { side = side, align = align, gap = 0, offset = 0 }
  local x, y = layout.place(anchor, target, child.w, child.h)
  if side == "left" or side == "right" then
    anchor.gap = side == "left" and x - child.x or child.x - x
    anchor.offset = child.y - y
  else
    anchor.gap = side == "top" and y - child.y or child.y - y
    anchor.offset = child.x - x
  end
  return anchor
end

-- Where cell at of n sits on an axis with room for room cells, step apart, that run toward "right" or "down" from its
-- start, "left" or "up" from its end, or "center" round its middle. With no way to run, it is the first.
local function spot(toward, room, n, at, step)
  if toward == "left" or toward == "up" then
    return (room - 1 - at) * step
  end
  return (toward == "center" and (room - n) * step // 2 or 0) + at * step
end

-- v on whole units where g, a layout.cells, has steps with parts of one.
local function whole(g, v)
  return g.fitted and math.floor(v + 0.5) or v
end

-- The box round the cells of lines lines, the longest of them n long, in layout.cells g, from its place.
local function span(g, n, lines)
  local column = g.way.column
  local across, down = column and lines or n, column and n or lines
  local wide, high = column and g.lines or g.room, column and g.room or g.lines
  local x = math.min(spot(g.way.x, wide, across, 0, g.stepX), spot(g.way.x, wide, across, across - 1, g.stepX))
  local y = math.min(spot(g.way.y, high, down, 0, g.stepY), spot(g.way.y, high, down, down - 1, g.stepY))
  local w, h = (across - 1) * g.stepX + g.w, (down - 1) * g.stepY + g.h
  return { x = whole(g, g.x + x), y = whole(g, g.y + y), w = whole(g, w), h = whole(g, h) }
end

-- Lays out g and returns it. g holds:
--   count, max             the cells to lay out, and those the layer always has room for, more only while there are
--   grow, per              the way they grow, a src/lib/grows id, and the most in a line where that stacks lines
--   w, h, stepX, stepY     a cell's size, and how far the next one is
--   x, y, room, lines      where they start from the element's place, and the cells and lines of room there, which they
--                          fill from the end they grow from
--   margin, least          the space the layer keeps round every cell, and the least cells the bounds of a line span
--   fitted                 whether cells are kept on whole units
--
-- This adds, all but bounds the same at any count up to max:
--   layerW, layerH         the layer's size
--   originX, originY       the point in the layer that the element's place is
--   bounds                 the box round the cells shown, at least one, from the place
function layout.cells(g)
  g.way = grows.BY_ID[g.grow]
  g.max = math.max(g.max, g.count)
  g.per = g.way.stacks and g.per or g.max
  local full = span(g, math.min(g.max, g.per), math.ceil(g.max / g.per))
  g.originX, g.originY = math.max(0, g.margin - full.x), math.max(0, g.margin - full.y)
  g.layerW, g.layerH = g.originX + full.x + full.w + g.margin, g.originY + full.y + full.h + g.margin
  local shown = math.max(1, g.count)
  g.bounds = span(g, math.min(math.max(shown, g.least or 0), g.per), math.ceil(shown / g.per))
  return g
end

-- The top left in its layer of cell i of layout.cells g.
function layout.at(g, i)
  local way, line, at = g.way, (i - 1) // g.per, (i - 1) % g.per
  local n = math.min(g.per, g.count - line * g.per)
  local x, y
  if way.column then
    x, y = spot(way.x, g.lines, 1, line, g.stepX), spot(way.y, g.room, n, at, g.stepY)
  else
    x, y = spot(way.x, g.room, n, at, g.stepX), spot(way.y, g.lines, 1, line, g.stepY)
  end
  return g.originX + whole(g, (g.gather and g.gather(n) or g.x) + x), g.originY + whole(g, g.y + y)
end

-- The least and most a side of an icon can be where its row is as wide as something else.
local ICON = { min = 12, max = 100 }

-- How many of count icons stand side by side, least or more of them along a line, in lines of up to per that grow the
-- way of grow, a src/lib/grows id.
function layout.across(count, per, grow, least)
  local way = grows.BY_ID[grow]
  if way.column then
    return way.stacks and math.max(1, math.ceil(count / per)) or 1
  end
  count = math.max(1, count, least or 0)
  return way.stacks and math.min(count, per) or count
end

-- The size of each of n icons side by side that fill w, about gap apart, and the space between them, which takes what
-- whole sizes leave. Where they would be outside limits, { min, max } or nil for an icon's, they keep to those and gap.
function layout.fill(w, n, gap, limits)
  limits = limits or ICON
  local size = math.floor((w - (n - 1) * gap) / n)
  local within = math.max(limits.min, math.min(limits.max, size))
  if within ~= size or n == 1 then
    return within, gap
  end
  return size, (w - n * size) / (n - 1)
end

-- How much further along n cells that grow toward start, with step between them, for the end they grow from to stay
-- where it is with own between them, each a cell and the space after it, gap and ownGap.
local function shift(toward, n, step, gap, own, ownGap)
  local spare = n * (own - step) - (ownGap - gap)
  return toward == "center" and spare // 2 or (toward == "left" or toward == "up") and math.floor(spare + 0.5) or 0
end

-- The layout.cells of a cooldown bar's count icons, each size wide with gap between, in lines of up to per. The room
-- it starts in, roomW wide, holds a line of per and as many lines as max icons fill, so the edge opposite its second
-- way stays still as lines are added. An empty bar's bounds are one line deep with their ends meeting in its middle.
-- With w, the icons fill that instead, about where they are at size and gap, which is where an empty line keeps its
-- middle.
function layout.grid(count, size, gap, per, grow, max, least, w)
  local lines, own, ownGap = math.ceil(max / per), size + gap, gap
  local way = grows.BY_ID[grow]
  if w ~= nil and (count > 0 or way.column) then
    size, gap = layout.fill(w, layout.across(count, per, grow, least), gap)
  end
  local step = size + gap
  local across, down = way.column and lines or per, way.column and per or lines
  local g = { count = count, max = max, per = per, grow = grow, room = per, lines = lines, least = least }
  g.x, g.y = shift(way.x, across, step, gap, own, ownGap), shift(way.y, down, step, gap, own, ownGap)
  g.w, g.h, g.stepX, g.stepY, g.margin, g.fitted = size, size, step, step, 0, w ~= nil
  layout.cells(g)
  g.roomW = across * step - gap
  if count == 0 then
    local b = span(g, per, 1)
    if g.way.column then
      b.y, b.h = b.y + b.h // 2, 0
    else
      b.x, b.w = b.x + b.w // 2, 0
    end
    g.bounds = b
  end
  return g
end

-- g, a layout.cells, in a layer with reach pixels more on every side for what is drawn past its cells, such as a
-- border outside them. Its place and bounds stay where they are. Changes g and returns it.
function layout.widen(g, reach)
  g.layerW, g.layerH = g.layerW + 2 * reach, g.layerH + 2 * reach
  g.originX, g.originY = g.originX + reach, g.originY + reach
  return g
end

-- The layout.cells of count icons, each size square over foot pixels of its own, gap apart in a layer with a margin and
-- room for max, and spread more, nil for none, about the place a line gap apart has. They grow the way of grow, in
-- lines of up to per, from where one alone sits at align. For "default" each line of up to max gathers at align, and
-- more go over, "up" or "down", from the first. first is the box of the icon they grow from, or for "default" of the
-- first of many lines. fit is the { size, gap } of icons that fill a width, or nil.
function layout.line(count, max, size, foot, gap, margin, align, grow, spread, per, over, fit)
  local room, step, gathers = max * (size + gap) - gap, size + gap + (spread or 0), grow == "default"
  if fit ~= nil then
    size, step = fit.size, fit.size + fit.gap
  end
  local g = { count = math.max(1, count), max = max, per = per, grow = grow, room = 1, lines = 1, fitted = fit ~= nil }
  -- The left side of the first of n icons gathered at align.
  local function first(n)
    local spare = room - (n - 1) * step - size
    return margin + whole(g, align == "right" and spare or align == "centre" and spare // 2 or 0)
  end
  if gathers then
    g.per, g.grow, g.gather = max, "right" .. over, first
  end
  g.x, g.y, g.w, g.h, g.margin = first(gathers and max or 1), margin, size, size + foot, margin
  g.stepX, g.stepY = step, step + foot
  layout.cells(g)
  if gathers then
    local b = g.bounds
    b.x = first(math.min(g.count, max))
    g.first = g.count > max and { x = b.x, y = margin, w = b.w, h = g.h } or nil
  else
    g.first = span(g, 1, 1)
  end
  return g
end

-- How far across and down box, a rect, has to go for all of it to be in a window w by h, in whole units, and 0 with
-- either unknown. One larger than the window goes no further than has it fill that.
function layout.inside(box, w, h)
  if (w or 0) <= 0 or (h or 0) <= 0 then
    return 0, 0
  end
  local function along(start, length, low, high)
    local toLow, toHigh = low - start, high - start - length
    local by = clamp(0, math.min(toLow, toHigh), math.max(toLow, toHigh))
    return by > 0 and math.ceil(by) or math.floor(by)
  end
  return along(box.x, box.w, -w / 2, w / 2), along(box.y, box.h, -h, 0)
end

-- The space layout.beside keeps between a box and the rects it avoids.
local CLEAR = 8
-- What a place worked out from sizes that are no whole units, as at another HUD scale, may be off by.
local SLIP = 1e-6

-- Whether a w by h box at x, y comes within space of r, a rect with a size.
function layout.touches(x, y, w, h, r, space)
  return r.w > 0
    and r.h > 0
    and x < r.x + r.w + space
    and r.x < x + w + space
    and y < r.y + r.h + space
    and r.y < y + h + space
end

-- The top left of a w by h box as near as it goes to at, a point, inside area, a rect, and clear of each rect in
-- avoid, or nil when there is no such place. Of two as near, the one whose middle is nearer.
function layout.beside(at, w, h, avoid, area)
  -- The box sits centred on the point, against a side of area or against one of a rect it avoids.
  local function starts(pos, size, length)
    local low, high = area[pos], area[pos] + area[size] - length
    local out = { low, high, math.floor(at[pos] - length / 2 + 0.5) }
    for _, r in ipairs(avoid) do
      out[#out + 1] = r[pos] - length - CLEAR
      out[#out + 1] = r[pos] + r[size] + CLEAR
    end
    local inside = {}
    for _, start in ipairs(out) do
      if start >= low and start <= high then
        inside[#inside + 1] = start
      end
    end
    return inside
  end
  local function clear(x, y)
    for _, r in ipairs(avoid) do
      if layout.touches(x, y, w, h, r, CLEAR - SLIP) then
        return false
      end
    end
    return true
  end
  local bestX, bestY, best, bestMiddle = nil, nil, math.huge, math.huge
  local downs = starts("y", "h", h)
  for _, x in ipairs(starts("x", "w", w)) do
    for _, y in ipairs(downs) do
      local dx, dy = math.max(x - at.x, at.x - x - w, 0), math.max(y - at.y, at.y - y - h, 0)
      local far, middle = dx * dx + dy * dy, (x + w / 2 - at.x) ^ 2 + (y + h / 2 - at.y) ^ 2
      if (far < best or far == best and middle < bestMiddle) and clear(x, y) then
        bestX, bestY, best, bestMiddle = x, y, far, middle
      end
    end
  end
  return bestX, bestY
end

-- Every element anchored to name, directly or through a chain.
function layout.chain(anchors, name)
  local found = {}
  local seen = { [name] = true }
  local function walk(parent)
    for child, anchor in pairs(anchors) do
      if anchor.target == parent and not seen[child] then
        seen[child] = true
        found[#found + 1] = child
        walk(child)
      end
    end
  end
  walk(name)
  return found
end

-- Whether name may anchor to target: not itself, and not anything anchored to it.
function layout.canAnchor(anchors, name, target)
  return target ~= name and util.indexOf(layout.chain(anchors, name), target) == nil
end

-- The shift along one axis that brings a span's start, center or end onto another rect's, the nearest within
-- range, or else one of its ends onto a line of grid, as layout.snap takes it. Returns the shift and the line it lands
-- on, or 0.
local function snapAxis(start, length, others, pos, size, range, grid)
  local best = nil
  local line = nil
  local function try(from, to)
    local d = to - from
    if math.abs(d) <= range and (best == nil or math.abs(d) < math.abs(best)) then
      best = d
      line = to
    end
  end
  for _, o in ipairs(others) do
    local oStart = o[pos]
    local oLength = o[size]
    for _, to in ipairs({ oStart, oStart + oLength // 2, oStart + oLength }) do
      try(start, to)
      try(start + length // 2, to)
      try(start + length, to)
    end
  end
  if best == nil and grid ~= nil then
    for _, from in ipairs({ start, start + length }) do
      try(from, grid[pos] + math.floor((from - grid[pos]) / grid.step + 0.5) * grid.step)
    end
  end
  return best or 0, line
end

-- Snaps a dragged rect onto the lines of others, a list of rects, or when none is within range onto those of grid, step
-- apart from its middle, x and y. Returns { x, y, guideX, guideY }, each guide being the line an axis snapped to, or
-- nil.
function layout.snap(rect, others, range, grid)
  local dx, guideX = snapAxis(rect.x, rect.w, others, "x", "w", range, grid)
  local dy, guideY = snapAxis(rect.y, rect.h, others, "y", "h", range, grid)
  return { x = rect.x + dx, y = rect.y + dy, guideX = guideX, guideY = guideY }
end

-- The rects in rects, by name, that a drag of name can snap to, as a list: all but name and its chain.
function layout.snapTargets(rects, anchors, name)
  local skip = { [name] = true }
  for _, child in ipairs(layout.chain(anchors, name)) do
    skip[child] = true
  end
  local targets = {}
  for other, r in pairs(rects) do
    if not skip[other] then
      targets[#targets + 1] = r
    end
  end
  return targets
end

return layout

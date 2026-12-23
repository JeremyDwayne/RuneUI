-- Pure geometry for HUD anchors and snapping. Rects are { x, y, w, h } in UI units from the game window's
-- bottom center, the space saved positions use. An anchor is { target, side, align, gap, offset }: the
-- element sits gap pixels outside target's side, with its align edge or center offset from target's.
local util = require("src/lib/util")

local layout = {}

-- The tiles a cooldown group's box fits before it grows, which fixes where its edges sit.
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

-- The part of an element's bounds that its position or anchor places: hold, for a line of icons that grows from one of
-- them, else the whole.
function layout.held(bounds)
  return bounds.hold or bounds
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
-- their targets' resolved rects, the rest at their entry in positions. homes, by name, are anchors of elements that
-- leave a place behind. Also returns the rect each anchored element was placed against, for capturing its gap and
-- offset back.
function layout.resolve(positions, anchors, bounds, homes)
  local out = {}
  local rects = {}
  local against = {}
  local visiting = {}

  -- name's bounds, or none for an element placed or anchored but not built, such as an empty buff group.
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
  -- of target, or one that says follow, keeps to target.
  local function hung(anchor, target)
    local home = homes ~= nil and homes[anchor.target] or nil
    if home == nil or anchor.follow or home.side ~= anchor.side or boundsOf(home.target) == nil then
      return target
    end
    if visiting[home.target] and out[home.target] == nil then
      return target
    end
    local base = rectOf(home.target, resolveOne(home.target))
    local hold = boundsOf(anchor.target).hold
    local at = hold and layout.rect(out[anchor.target], hold) or target
    local x, y = layout.place(home, base, at.w, at.h)
    local near = math.abs(at.x - x) <= REACH and math.abs(at.y - y) <= REACH
    if near and (target.h > 0 or math.abs(home.gap) > REACH) then
      return target
    end
    return edgeOf(base, home)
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
    local target = hung(anchor, rectOf(anchor.target, position))
    against[name] = target
    local b = layout.held(boundsOf(name))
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
  return out, against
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

-- Tile layout for a cooldown group of count tiles, each size wide with gap between, in rows of up to perRow centred
-- on its axis, that stack in the grow direction: "down" or "up" rows, or "left" or "right" columns. The box fits max
-- tiles, or more when count or perRow is larger. Returns { w, h, originX, originY, tiles = { { x, y } }, bounds }:
-- the group's place is the box's point at the origin, which keeps the edge opposite grow still as rows are added.
function layout.grid(count, size, gap, perRow, grow, max, least)
  local step = size + gap
  local vertical = grow == "up" or grow == "down"
  local along = (perRow > max and perRow or math.min(max, perRow)) * step - gap
  local across = math.ceil(math.max(max, count) / perRow) * step - gap
  local extra = across - (math.ceil(max / perRow) * step - gap)
  local w = vertical and along or across
  local h = vertical and across or along

  -- x, y of a span along and across the axis, flipping across from the far edge for up and left.
  local function place(alongAt, acrossAt, acrossSize)
    if grow == "up" then
      return alongAt, h - acrossAt - acrossSize
    end
    if grow == "left" then
      return w - acrossAt - acrossSize, alongAt
    end
    if vertical then
      return alongAt, acrossAt
    end
    return acrossAt, alongAt
  end

  local tiles = {}
  for i = 0, count - 1 do
    local row = i // perRow
    local inRow = math.min(perRow, count - row * perRow)
    local x, y = place((along - (inRow * step - gap)) // 2 + (i % perRow) * step, row * step, size)
    tiles[#tiles + 1] = { x = x, y = y }
  end

  -- bounds spans the shown tiles from the origin, as wide as least tiles when fewer show. An empty group's are one
  -- row deep with their sides meeting at the axis.
  local widest = count == 0 and 0 or math.min(math.max(count, least or 0), perRow) * step - gap
  local deep = math.max(1, math.ceil(count / perRow)) * step - gap
  local bx, by = place((along - widest) // 2, 0, deep)
  local originX, originY = grow == "left" and extra or 0, grow == "up" and extra or 0
  local bounds = {
    x = bx - originX,
    y = by - originY,
    w = vertical and widest or deep,
    h = vertical and deep or widest,
  }
  return { w = w, h = h, originX = originX, originY = originY, tiles = tiles, bounds = bounds }
end

-- box, a layout.grid or layout.line, in a layer with reach pixels more on every side for what is drawn past its tiles,
-- such as a border outside them. Its place and bounds stay where they are. Changes box and returns it.
function layout.widen(box, reach)
  box.w, box.h = box.w + 2 * reach, box.h + 2 * reach
  box.originX, box.originY = box.originX + reach, box.originY + reach
  if box.tiles ~= nil then
    for _, tile in ipairs(box.tiles) do
      tile.x, tile.y = tile.x + reach, tile.y + reach
    end
  else
    box.x, box.y = box.x + reach, box.y + reach
  end
  return box
end

-- The way each icon of a layout.line goes from the last, across and down.
local LINE_STEPS = {
  default = { 1, 0 },
  center = { 1, 0 },
  right = { 1, 0 },
  left = { -1, 0 },
  down = { 0, 1 },
  up = { 0, -1 },
}

-- The layout of count icons in a line of up to max, each size square over foot pixels of its own, gap apart in a layer
-- with a margin, and spread more, nil for none, about the place a line gap apart has. They run the way of grow from
-- where one alone sits at align, or both ways for "center", or gather at align for "default". Returns x and y, the
-- first icon's, stepX and stepY to the next, the layer's w and h, originX and originY, the line's place in it at any
-- count, and from there bounds, the box round the icons, at least one, and hold, that of the one they run from, nil for
-- "default".
function layout.line(count, max, size, foot, gap, margin, align, grow, spread)
  spread = spread or 0
  local step = size + gap + spread
  local stepX, stepY = LINE_STEPS[grow][1] * step, LINE_STEPS[grow][2] * (step + foot)

  -- The left side of the first of n icons, from the line's place.
  local function first(n)
    local spare = max * (size + gap) + spread - (grow == "default" and n or 1) * step
    local x = margin + (align == "right" and spare or align == "centre" and spare // 2 or 0)
    return grow == "center" and x - (n - 1) * step // 2 or x
  end

  -- The box round n icons, from the line's place.
  local function box(n)
    local x, y = (n - 1) * stepX, (n - 1) * stepY
    return {
      x = first(n) + math.min(0, x),
      y = margin + math.min(0, y),
      w = size + math.abs(x),
      h = size + foot + math.abs(y),
    }
  end

  local shown, full = math.max(1, count), box(max)
  local originX, originY = math.max(0, margin - full.x), margin - full.y
  return {
    x = originX + first(shown),
    y = originY + margin,
    stepX = stepX,
    stepY = stepY,
    originX = originX,
    originY = originY,
    w = originX + full.x + full.w + margin,
    h = originY + full.y + full.h + margin,
    bounds = box(shown),
    hold = grow ~= "default" and box(1) or nil,
  }
end

-- The space layout.beside keeps between a box and the rects it avoids.
local CLEAR = 8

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
      if layout.touches(x, y, w, h, r, CLEAR) then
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
-- range, or else one of its ends onto a multiple of grid. Returns the shift and the line it lands on, or 0.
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
      try(from, math.floor(from / grid + 0.5) * grid)
    end
  end
  return best or 0, line
end

-- Snaps a dragged rect onto the lines of others, a list of rects, or onto a grid of that spacing when no
-- element line is within range. Returns { x, y, guideX, guideY }, each guide being the line an axis snapped
-- to, or nil.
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

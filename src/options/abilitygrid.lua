-- The Cooldown manager's ability tiles: the abilities on the bar chosen in rows that scroll, a "+" after the last,
-- and dragging one onto another to swap them or between two to move it.
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")
local editor = require("src/lib/editor")
local savedgroups = require("src/settings/savedgroups")
local scrollbar = require("src/ui/scrollbar")
local zoomicon = require("src/elements/zoomicon")

local abilitygrid = {}

local COLOURS = draw.WINDOW
local TILE = 36
local GAP = 3
local STEP = TILE + GAP
local ROWS = 2
local ACROSS = 12
abilitygrid.H = ROWS * STEP - GAP
-- How far the ring round the chosen icon reaches past its tile.
local RING = 2
-- How far off the tiles a drop still counts.
local REACH = 10
-- The opacity of an ability the game no longer has, which stays on the bar so it can be removed.
local GONE = 0.3

-- A tile on layer as a draw.group. Its edge is the hit area, which src/ui/dragdrop drags.
local function newTile(layer)
  local group = draw.group()
  local t = {
    group = group,
    size = TILE,
    edge = group.add(draw.hitArea(draw.rect(layer, COLOURS.border, 0, 0, TILE, TILE)), 0, 0),
    bg = group.add(draw.rect(layer, savedgroups.TILE_COLOURS.background, 0, 0, TILE - 2, TILE - 2), 1, 1),
  }
  t.clip, t.icon = zoomicon.create(layer)
  group.add(t.clip, 1, 1)
  draw.size(t.clip, TILE - 2, TILE - 2)
  t.lock = group.add(draw.padlock(layer, 0, 0, TILE))
  local initials = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, TILE - 6, 12)
  t.initials = group.add(initials, 4, TILE - 15)
  return t
end

-- The "+" tile on layer as a draw.group, which runs onClick().
local function newPlus(layer, onClick)
  local plus = draw.group()
  local edge = plus.add(draw.hitArea(draw.rect(layer, COLOURS.bronze, 0, 0, TILE, TILE)), 0, 0)
  plus.add(draw.rect(layer, COLOURS.sidebar, 0, 0, TILE - 2, TILE - 2), 1, 1)
  local glyph = plus.add(draw.windowText(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, TILE, TILE), 0, 0)
  draw.set(glyph, "content", "+")
  draw.set(glyph, "rgb", COLOURS.accent)
  draw.on(edge, "ONCLICK", onClick)
  return plus
end

-- The tiles at x, y on layer, which lies at the top left of page, where a dragged tile's ghost draws. bar is
-- src/options/cooldownpage's chosen bar, whose chosen icon has a ring and changes on a click. onAdd() runs on the "+".
-- Returns { show(keys, models), hovered() returning the tile under the mouse, follow, cancel, destroy }.
function abilitygrid.create(layer, page, x, y, bar, onAdd)
  local saved, state = bar.saved, bar.state
  local grid = {}
  local drag

  -- The position of the ith tile shown.
  local function slotPos(i)
    return x + (i - 1) % ACROSS * STEP, y + (i - 1) // ACROSS * STEP
  end

  -- The area the tiles scroll over, which takes the wheel between them.
  local back = draw.hitArea(draw.rect(layer, COLOURS.panel, x, y, ACROSS * STEP, abilitygrid.H))
  local function rows()
    return #bar.keys() // ACROSS + 1
  end
  -- In a layer of its own, hidden while there is nothing to scroll.
  local scrollLayer = draw.new(ui.Layer, layer)
  draw.pos(scrollLayer, x + ACROSS * STEP, y)
  draw.size(scrollLayer, scrollbar.WIDTH, abilitygrid.H)
  local scroll
  scroll = scrollbar.create(scrollLayer, 0, 0, abilitygrid.H, function(to)
    if not drag.dragging() then
      local snapped = scrollbar.snap(to, state.firstRow * STEP, STEP)
      state.firstRow = scroll.set(snapped, rows() * STEP - GAP) // STEP
      bar.redraw()
    end
  end)
  scroll.wheel(back)

  -- Round the chosen icon, built first so the tiles cover all but its edge.
  local ring = draw.rect(layer, COLOURS.accent, x, y, TILE + 2 * RING, TILE + 2 * RING)
  local tiles = {}
  for i = 1, ROWS * ACROSS do
    tiles[i] = newTile(layer)
    scroll.wheel(tiles[i].edge)
  end
  local plus = newPlus(layer, onAdd)
  -- The number of abilities shown and the number scrolled past.
  local count, skipped = 0, 0

  -- Fades t's icon while the game no longer has its ability or the player has not unlocked it.
  local function fade(t)
    local alpha = t.locked and draw.LOCKED_ALPHA or 1
    draw.set(t.icon, "alpha", (t.key == nil or bar.book.available(bar.shown(t.key))) and alpha or GONE)
  end

  function grid.show(keys, models)
    state.firstRow = math.min(state.firstRow, math.max(0, rows() - ROWS))
    draw.set(scrollLayer, "hidden", rows() <= ROWS)
    scroll.set(state.firstRow * STEP, rows() * STEP - GAP)
    skipped = state.firstRow * ACROSS
    count = math.min(#keys - skipped, #tiles)
    -- The slot of the chosen icon, nil while it is scrolled out of view.
    local at = nil
    for i, t in ipairs(tiles) do
      local model = models[skipped + i]
      t.key = model and keys[skipped + i]
      if model == nil then
        t.group.set("hidden", true)
      else
        t.x, t.y = slotPos(i)
        t.group.place(t.x, t.y)
        draw.hideAll({ t.edge, t.bg, t.clip }, false)
        local picture, art = bar.picture(model)
        draw.set(t.bg, "rgb", picture.background)
        draw.iconOrInitials(t.icon, t.initials, picture)
        zoomicon.place(t.icon, TILE - 2, art)
        t.locked = bar.missing(bar.shown(t.key)) ~= nil
        draw.set(t.lock, "hidden", not t.locked)
        fade(t)
        if t.key == bar.chosen() then
          at = i
        end
      end
    end
    draw.set(ring, "hidden", at == nil)
    if at ~= nil then
      local ringX, ringY = slotPos(at)
      draw.pos(ring, ringX - RING, ringY - RING)
    end
    plus.place(slotPos(count + 1))
    plus.set("hidden", count >= #tiles)
  end

  -- The drop target under px, py, its slot counted from the first shown, or nil off the tiles.
  local function targetAt(px, py)
    local gx, gy = px - x, py - y
    if gx < -REACH or gx > ACROSS * STEP or gy < -REACH or gy > abilitygrid.H + REACH then
      return nil
    end
    return editor.gridDropTarget({ count = count, step = STEP, size = TILE, perRow = ACROSS }, gx, gy)
  end

  -- Swaps the ability key with the one at target, or moves it there.
  local function dropAt(key, target)
    local at = { kind = target.kind, index = target.index + skipped }
    local action = editor.dropAction(bar.keys(), key, at)
    if action == nil then
      return
    end
    if action.op == "swap" then
      saved.swap(key, action.other, state.bar, bar.listId())
    else
      saved.move(key, state.bar, bar.listId(), action.index)
    end
    bar.changed()
  end

  local dropTarget = nil
  local feedback = dragdrop.feedback(page, TILE, GAP)
  drag = dragdrop.create(page, TILE // 2, {
    press = function(t)
      if t.key == nil then
        return false
      end
      bar.closePopups()
      return true
    end,
    ghost = function(t)
      return (bar.picture(bar.tiles({ t.key })[1]))
    end,
    click = function(t)
      bar.choose(t.key)
    end,
    start = function(t)
      t.group.set("alpha", 0.3)
      draw.set(t.icon, "alpha", 0.3)
    end,
    move = function(_, px, py)
      dropTarget = targetAt(px, py)
      local tx, ty
      if dropTarget ~= nil then
        tx, ty = slotPos(dropTarget.index)
      end
      feedback.show(dropTarget, tx, ty)
    end,
    drop = function(t)
      if dropTarget ~= nil then
        dropAt(t.key, dropTarget)
      end
    end,
    finish = function(t)
      t.group.set("alpha", 1)
      fade(t)
      dropTarget = nil
      feedback.hide()
    end,
  })
  for _, t in ipairs(tiles) do
    drag.attach(t)
  end
  scroll.grip(layer, x + ACROSS * STEP, y)

  local hover = bar.tooltip.hover(tiles, function() end)
  function grid.hovered()
    local t = hover.index and tiles[hover.index]
    return t ~= nil and t.key ~= nil and not drag.dragging() and t or nil
  end

  function grid.follow()
    drag.follow()
    scroll.follow()
  end

  function grid.cancel()
    drag.cancel()
    scroll.cancel()
  end

  grid.dragging = drag.dragging
  grid.destroy = scroll.destroy
  return grid
end

return abilitygrid

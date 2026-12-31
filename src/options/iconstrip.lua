-- The preview of a bar of icons, for telling what is on it: it draws them in their borders with no text, time or bar
-- over them. A click shows the settings of one, a drag moves it along the bar or swaps two, and the "+" after the last
-- adds more. It draws as many as there is room for, timer bars with their names, and the one being set among them. The
-- part of the bar has icons,
--
-- { list(), name(key), picture(key),     what is on it, each by the key its settings are saved under, with its name
--                                        and its small picture, { icon, initials, background }
--   find(), remove(key), drop(key, to),  what src/options/finder adds from, and what taking one off or dropping it on
--                                        a src/lib/editor drop target does
--   waits(key, state), sections(key),    as a part's, for one icon
--   empty() }                            optional: the words for a list with nothing on it, or nil for the usual ones
local dragdrop = require("src/ui/dragdrop")
local draw = require("src/ui/draw")
local editor = require("src/lib/editor")
local labels = require("src/settings/labels")
local layout = require("src/lib/layout")
local outerborder = require("src/settings/outerborder")
local previewstage = require("src/options/previewstage")
local tileicon = require("src/settings/tileicon")
local timerlist = require("src/elements/timerlist")
local util = require("src/lib/util")

local iconstrip = {}

local W = draw.WINDOW
-- The box the icons go in, clear of the buttons over it and the words under it, and how big an icon can be there.
local SIDE, TOP, BOX_H = 10, 30, 52
local LARGEST, SMALLEST = 46, 16
-- The lines timer bars go in, the widest one can be, the narrowest and the tallest.
local BAR_LINES, BAR_W, BAR_LEAST, BAR_H = 2, 176, 130, 25
-- How far over or under the icons a drop still counts.
local REACH = 10
-- How dark the place an icon was dragged from gets, and how big its small picture is and how far from the cursor.
local LIFTED, GHOST_SIZE, GHOST_OFFSET = 0.7, 20, 8
-- How far the line where an icon would go reaches past the icon's top and bottom, and its width.
local LINE_REACH, LINE_W = 4, 2
local EMPTY = "Nothing on this bar yet. Click the + to add to it."
local PICKED = "Changes show on every bar with this icon."

-- How big count icons and the "+" after them can be in a box w by h, up to size, how many go in a line, the icon
-- spacing they take, up to gap, less only where the smallest do not fit, and how many fit. gaps is the bar's.
local function fit(count, size, gap, gaps, w, h)
  local side = math.min(size, LARGEST)
  while true do
    local beside, under = gaps(side, gap)
    local per = (w + beside) // (side + beside)
    local most = per * ((h + under) // (side + under)) - 1
    if side <= SMALLEST and gap <= 0 or most >= count then
      return side, per, gap, most
    elseif side > SMALLEST then
      side = side - 1
    else
      gap = gap - 1
    end
  end
end

-- The "+" on layer, which runs onClick(). Returns place(box), which puts it at box, { x, y, w, h }.
local function addSlot(layer, onClick)
  local edge = draw.hitArea(draw.rect(layer, W.bronze, 0, 0, 0, 0))
  local face = draw.rect(layer, W.button, 0, 0, 0, 0)
  local plus = draw.windowText(layer, draw.FONTS.seconds, ui.AlignMode.CENTRE, 0, 0, 0, 0)
  draw.set(plus, "content", "+")
  draw.set(plus, "rgb", W.accent)
  draw.on(edge, "ONCLICK", onClick)
  return function(box)
    for count, c in pairs({ [0] = edge, [1] = face }) do
      local inset = draw.px(layer, count)
      draw.pos(c, box.x + inset, box.y + inset)
      draw.size(c, box.w - 2 * inset, box.h - 2 * inset)
    end
    draw.pos(plus, box.x, box.y)
    draw.size(plus, box.w, box.h)
  end
end

-- The small picture on layer that follows the cursor as an icon is dragged. Returns show(picture, x, y), which puts
-- picture, { icon, initials }, by the cursor at x, y, and hides it for nil.
local function addGhost(layer)
  local ghost = draw.group()
  local icon = ghost.add(draw.new(ui.Sprite, layer), 0, 0)
  local initials = draw.text(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, GHOST_SIZE, GHOST_SIZE)
  ghost.add(initials, 0, 0)
  draw.size(icon, GHOST_SIZE, GHOST_SIZE)
  draw.set(icon, "alpha", 0.7)
  ghost.set("hidden", true)
  return function(picture, x, y)
    if picture == nil then
      ghost.set("hidden", true)
      return
    end
    draw.iconOrInitials(icon, initials, picture)
    ghost.place(x + GHOST_OFFSET, y + GHOST_OFFSET)
  end
end

-- What marks where a drop on layer would land. Returns show(target, box): an outline round box, the icon a src/lib/
-- editor drop target would swap with, or a line before it for one that inserts there. A nil target hides both.
local function addFeedback(layer)
  local swapBox = draw.outline(layer, W.accent, LINE_W)
  local line = draw.rect(layer, W.accent, 0, 0, 0, 0)

  local function show(target, box)
    local swap = target ~= nil and target.kind == "swap"
    draw.hideAll(swapBox, not swap)
    draw.set(line, "hidden", target == nil or swap)
    if swap then
      draw.placeOutline(swapBox, box.x, box.y, box.w, box.h)
    elseif target ~= nil then
      local lineW = draw.px(line, LINE_W)
      draw.pos(line, box.x - lineW, box.y - LINE_REACH)
      draw.size(line, lineW, box.h + 2 * LINE_REACH)
    end
  end

  show(nil)
  return show
end

-- What the strip draws texts by in place of settings, src/settings/labels ones by id: the same beside timer bars, and
-- with each off on icons. asBars is whether it shows timer bars.
function iconstrip.labels(settings, asBars)
  if asBars then
    return settings
  end
  local out = {}
  for id, setting in pairs(settings) do
    out[id] = labels.with(setting, "on", false)
  end
  return out
end

-- And an icon in place of art, its src/settings/tileicon record or nil, which may turn texts of its own on.
function iconstrip.art(art, asBars)
  return asBars and art or tileicon.with(art, "labels", nil)
end

-- Draws the strip on layer for the part on stage, as src/options/previewstage gives them. bar draws the icons:
--
-- element                        the src/elements/view element, whose box(i) is where the ith icon was drawn
-- timers()                       its src/settings/timerbars record, which says whether it shows timer bars
-- size()                         the bar's own icon size
-- gap()                          its Icon spacing
-- gaps(size, gap)                the space between two icons beside each other and between two lines of them, each size
--                                pixels square, with gap for Icon spacing
-- show(keys, w, h, per, gap)     draws keys as icons w pixels square, gap their Icon spacing, or as timer bars w by h,
--                                per to a line, the lines running right and then down
function iconstrip.create(layer, stage, bar)
  local ctx, icons = stage.ctx, stage.part.icons
  local boxW = stage.w - 2 * SIDE
  -- The src/ui/grab handle over each icon, with its key, of which the first count are in use, and the box of each of
  -- those.
  local tiles, count, boxes = {}, 0, {}
  -- How many of the bar's icons come before the first one drawn, and how many are not drawn at all.
  local skipped, left = 0, 0
  -- The key of the icon being set, or nil.
  local picked = nil
  -- The box of the "+", where a drop past the last icon goes too.
  local slot = nil
  -- Where a drop now would put the dragged icon, or nil.
  local target = nil
  -- Whether the strip changed during a drag, and so is yet to be drawn again.
  local late = false

  local function sayHint()
    if count == 0 then
      stage.say(icons.empty and icons.empty() or EMPTY)
    elseif picked ~= nil then
      stage.say(PICKED)
    else
      local one = bar.timers().show == "bars" and "a bar" or "an icon"
      local drag, change = "Drag to reorder.", " Click " .. one .. " to change it."
      local more = left > 0 and " The list above has " .. left .. " more." or ""
      stage.say(drag .. change .. more, drag .. (left > 0 and more or change))
    end
  end

  local place = addSlot(layer, function()
    ctx.find(icons.find())
  end)
  local lifted = draw.rect(layer, W.panel, 0, 0, 0, 0)
  draw.set(lifted, "alpha", LIFTED)
  draw.set(lifted, "hidden", true)
  local ring, feedback, ghost = previewstage.ring(layer), addFeedback(layer), addGhost(layer)

  local drag = dragdrop.create(layer, {
    move = function(tile, x, y)
      draw.pos(lifted, tile.box.x, tile.box.y)
      draw.size(lifted, tile.box.w, tile.box.h)
      draw.set(lifted, "hidden", false)
      ghost(icons.picture(tile.key), x, y)
      local last = boxes[count]
      local on = y > boxes[1].y - REACH and y < last.y + last.h + REACH
      target = on and editor.dropTarget(boxes, x, y) or nil
      feedback(target, target and (boxes[target.index] or slot))
    end,
    drop = function(tile)
      if target ~= nil then
        icons.drop(tile.key, { kind = target.kind, index = target.index + skipped })
      end
    end,
    click = function(tile)
      ctx.pick(tile.key ~= picked and tile.key or nil)
    end,
    finish = function()
      draw.set(lifted, "hidden", true)
      target = nil
      feedback(nil)
      ghost(nil)
      if late then
        late = false
        ctx.changed()
      end
    end,
    hover = function(tile)
      if tile == nil then
        sayHint()
      else
        stage.say(icons.name(tile.key))
      end
    end,
  })

  -- Puts a hit area over the ith icon, for the one kept under key, at box.
  local function cover(i, key, box)
    local tile = tiles[i]
    if tile == nil then
      tile = { edge = draw.hitArea(draw.rect(layer, W.panel, 0, 0, 0, 0)) }
      tiles[i] = tile
      draw.set(tile.edge, "alpha", 0)
      drag.add(tile)
    end
    tile.key, tile.box = key, box
    drag.place(tile)
  end

  -- Draws those of all, the keys of the bar's icons, that have room in the middle of the strip, icon among them.
  local function lay(all, icon)
    local timers, gap = bar.timers(), bar.gap()
    local outer = outerborder.ofElement(ctx.saved, stage.part.id)
    local reach = outer and outerborder.reach(outer).side or 0
    -- The room inside the outer border.
    local roomW, roomH = boxW - 2 * reach, BOX_H - 2 * reach
    -- The size of each, the space beside it and under it, how many go in a line and how many in all, less one for the
    -- "+".
    local w, h, beside, under, per, most
    if timers.show == "bars" then
      beside, under = timerlist.BESIDE, timerlist.GAP
      per = math.min(math.ceil((#all + 1) / BAR_LINES), (roomW + beside) // (BAR_LEAST + beside))
      w = math.min(BAR_W, timers.width, (roomW + beside) // per - beside)
      h = math.min(BAR_H, timers.height, (roomH - under) // BAR_LINES)
      most = per * BAR_LINES - 1
    else
      w, per, gap, most = fit(#all, bar.size(), gap, bar.gaps, roomW, roomH)
      h, beside, under = w, bar.gaps(w, gap)
    end
    skipped = math.max(0, (util.indexOf(all, icon) or 0) - most)
    local keys = { table.unpack(all, skipped + 1, skipped + most) }
    bar.show(keys, w, h, per, gap)
    local b, o = bar.element.bounds, bar.element.origin
    -- The "+" goes on the end of the only line, or starts another under a full one.
    local long, tall = b.w, b.h
    if #keys == 0 then
      long, tall = w, h
    elseif #keys < per then
      long = b.w + beside + w
    elseif #keys % per == 0 then
      tall = b.h + under + h
    end
    local x, y = SIDE + (boxW - long) // 2, TOP + stage.down + (BOX_H - tall) // 2
    -- Its outer border goes round the "+" too.
    bar.element.framed = { x = b.x, y = b.y, w = long, h = tall }
    previewstage.borders({ bar.element }, { stage.part.id }, ctx.saved)
    local around = layout.boxOf(bar.element)
    previewstage.put({ bar.element }, { { x = x + around.x - b.x, y = y + around.y - b.y } })
    count, boxes = 0, {}
    for i, key in ipairs(keys) do
      local box = bar.element.box(i)
      -- The client can be out of components.
      if box == nil then
        break
      end
      box.x, box.y = x - b.x - o.x + box.x, y - b.y - o.y + box.y
      count, boxes[i] = i, box
      cover(i, key, box)
    end
    slot = { x = x, y = y, w = w, h = h }
    if count % per > 0 then
      slot.x, slot.y = boxes[count].x + w + beside, boxes[count].y
    elseif count > 0 then
      slot.y = boxes[count].y + h + under
    end
    place(slot)
    left = #all - count
  end

  local strip = {}

  -- Draws the bar with a ring round the icon called icon, or none for nil. Changes made while one is dragged show once
  -- it is let go.
  function strip.show(icon)
    if drag.dragging() then
      late = true
      return
    end
    picked = icon
    lay(icons.list(), icon)
    for i = count + 1, #tiles do
      tiles[i].box = nil
      drag.place(tiles[i])
    end
    draw.hideAll(ring, true)
    for i = 1, count do
      if tiles[i].key == icon then
        draw.hideAll(ring, false)
        draw.placeOutline(ring, boxes[i].x, boxes[i].y, boxes[i].w, boxes[i].h)
      end
    end
    sayHint()
  end

  strip.cancel, strip.close = drag.cancel, drag.destroy
  return strip
end

return iconstrip

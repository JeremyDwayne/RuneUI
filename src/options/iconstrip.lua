-- The preview of a bar of icons, which shows them as the HUD draws them: a click shows the settings of one, a drag
-- moves it along the bar or swaps two, and the "+" after the last adds more. Timer bars show only as many as have room
-- for their names, with the one being set among them. The part of the bar has icons,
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
local previewstage = require("src/options/previewstage")
local util = require("src/lib/util")

local iconstrip = {}

local W = draw.WINDOW
-- The box the icons go in, clear of the buttons over it and the words under it, and how big an icon can be there.
local SIDE, TOP, BOX_H = 10, 30, 52
local LARGEST, SMALLEST = 46, 20
-- The most a timer bar's height can be there, the lines they go in, the widest one, the narrowest and the space between
-- two.
iconstrip.BAR_H = 25
local BAR_LINES, BAR_W, BAR_LEAST, BAR_GAP = 2, 176, 130, 8
-- The space before the "+", and how far over or under the icons a drop still counts.
local GAP, REACH = 3, 10
-- How dark the place an icon was dragged from gets.
local LIFTED = 0.7
local EMPTY = "Nothing on this bar yet. Click the + to add to it."
local PICKED = "Changes show on every bar with this icon."

-- How big count icons and the "+" after them can be in a box w wide, up to size, with gap between them, and how many
-- go in a line.
local function fit(count, size, gap, w)
  for side = math.min(size, LARGEST), SMALLEST + 1, -1 do
    local per = (w + gap) // (side + gap)
    if per * ((BOX_H + gap) // (side + gap)) > count then
      return side, per
    end
  end
  return SMALLEST, (w + gap) // (SMALLEST + gap)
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
    for inset, c in pairs({ [0] = edge, [1] = face }) do
      draw.pos(c, box.x + inset, box.y + inset)
      draw.size(c, box.w - 2 * inset, box.h - 2 * inset)
    end
    draw.pos(plus, box.x, box.y)
    draw.size(plus, box.w, box.h)
  end
end

-- Draws the strip on layer for the part on stage, as src/options/previewstage gives them. bar draws the icons:
--
-- element                        the src/elements/view element, whose box(i) is where the ith icon was drawn
-- asBars()                       whether it shows timer bars
-- sizes()                        the bar's own icon size, the space between two icons, and the texts on them, as
--                                src/settings/labels' strip takes those
-- show(keys, icon, size, per)    draws keys, the one called icon as the one being set, each size pixels square, or wide
--                                for timer bars, per to a line, the lines running right and then down
function iconstrip.create(layer, stage, bar)
  local ctx, icons = stage.ctx, stage.part.icons
  local boxW = stage.w - 2 * SIDE
  -- The hit area over each icon, { edge, box, key }, of which the first count are in use, and the box of each of those.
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
      local more = left > 0 and " The list above has " .. left .. " more." or ""
      stage.say("Drag to reorder. Click " .. (bar.asBars() and "a bar" or "an icon") .. " to change it." .. more)
    end
  end

  local place = addSlot(layer, function()
    ctx.find(icons.find())
  end)
  local lifted = draw.rect(layer, W.panel, 0, 0, 0, 0)
  draw.set(lifted, "alpha", LIFTED)
  draw.set(lifted, "hidden", true)
  local ring, feedback = previewstage.ring(layer), dragdrop.feedback(layer)

  local drag = dragdrop.create(layer, SMALLEST, {
    ghost = function(tile)
      return icons.picture(tile.key)
    end,
    start = function(tile)
      draw.pos(lifted, tile.box.x, tile.box.y)
      draw.size(lifted, tile.box.w, tile.box.h)
      draw.set(lifted, "hidden", false)
    end,
    move = function(_, x, y)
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
      if late then
        late = false
        ctx.changed()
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
      drag.attach(tile)
      draw.on(tile.edge, "ONMOUSEOVER", function()
        stage.say(icons.name(tile.key))
      end)
      draw.on(tile.edge, "ONMOUSELEAVE", sayHint)
    end
    tile.key, tile.box = key, box
    draw.pos(tile.edge, box.x, box.y)
    draw.size(tile.edge, box.w, box.h)
    draw.set(tile.edge, "hidden", false)
  end

  -- Draws the icons in all, the keys of the bar's, in the middle of the strip, or as timer bars those with room.
  local function lay(all, icon)
    local keys, above, below, h = all, 0, 0, iconstrip.BAR_H
    local size, per
    skipped = 0
    if bar.asBars() then
      per = math.min(math.ceil((#all + 1) / BAR_LINES), (boxW + BAR_GAP) // (BAR_LEAST + BAR_GAP))
      size = math.min(BAR_W, (boxW + BAR_GAP) // per - BAR_GAP)
      -- One place is the "+"'s.
      local most = per * BAR_LINES - 1
      skipped = math.max(0, (util.indexOf(all, icon) or 0) - most)
      keys = { table.unpack(all, skipped + 1, skipped + most) }
    else
      local own, gap, texts = bar.sizes()
      size, above, below = labels.strip(texts, own, BOX_H)
      size, per = fit(#keys, size, gap, boxW)
      h = size
    end
    bar.show(keys, icon, size, per)
    local b, o = bar.element.bounds, bar.element.origin
    -- The "+" goes on the end of the only line, or starts another under a full one.
    local w = b.w
    if #keys == 0 then
      w = size
    elseif #keys < per then
      w = b.w + GAP + size
    end
    local x, y = SIDE + (boxW - w) // 2, TOP + above + (BOX_H - above - below - math.max(b.h, h)) // 2
    previewstage.put(bar.element, x, y)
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
    slot = { x = x, y = y, w = size, h = h }
    if count > 0 then
      local last, full = boxes[count], count % per == 0
      slot.x, slot.y = full and boxes[1].x or last.x + last.w + GAP, full and last.y + last.h + GAP or last.y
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
      draw.set(tiles[i].edge, "hidden", true)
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

  strip.follow, strip.cancel = drag.follow, drag.cancel
  return strip
end

return iconstrip

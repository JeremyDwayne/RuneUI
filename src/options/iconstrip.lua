-- The preview of a bar of icons, which shows all of them as the HUD draws them: a click shows the settings of one, a
-- drag moves it along the bar or swaps two, and the "+" after the last adds more. The part of the bar has icons,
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

local iconstrip = {}

local W = draw.WINDOW
-- The box the icons go in, clear of the buttons over it and the words under it, and how big an icon can be there.
local SIDE, TOP, BOX_H = 10, 30, 52
local LARGEST, SMALLEST = 46, 20
-- The most a timer bar's height can be there, the lines they go in, the widest one and the space between two.
iconstrip.BAR_H = 25
local BAR_LINES, BAR_W, BAR_GAP = 2, 176, 8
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

-- Draws the strip on layer for view, as src/options/previewstage gives them. bar draws the icons: element is the
-- src/elements/view element, asBars() whether it shows timer bars, sizes() gives the bar's own icon size, the space
-- between icons and the texts on them, as src/settings/labels' strip takes those, and show(keys, icon, size, per)
-- draws keys with the one called icon as the one being set, size pixels square or for timer bars wide, in lines of per
-- that run right and then down, after which element.box(i) is where the ith is.
function iconstrip.create(layer, view, bar)
  local ctx, icons = view.ctx, view.part.icons
  local boxW = view.w - 2 * SIDE
  -- The hit area over each icon, { edge, box, key }, those of them in use and the box of each, and the one picked.
  local tiles, count, boxes, picked = {}, 0, {}, nil
  -- The box of the "+", where a drop past the last icon goes too.
  local slot = nil
  -- Where a drop now would put the dragged icon, or nil, and whether the strip changed during the drag.
  local target, late = nil, false

  local function sayHint()
    if count == 0 then
      view.say(icons.empty and icons.empty() or EMPTY)
    elseif picked ~= nil then
      view.say(PICKED)
    else
      view.say("Drag to reorder. Click " .. (bar.asBars() and "a bar" or "an icon") .. " to change it.")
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
        icons.drop(tile.key, target)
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
        view.say(icons.name(tile.key))
      end)
      draw.on(tile.edge, "ONMOUSELEAVE", sayHint)
    end
    tile.key, tile.box = key, box
    draw.pos(tile.edge, box.x, box.y)
    draw.size(tile.edge, box.w, box.h)
    draw.set(tile.edge, "hidden", false)
  end

  -- Draws keys in the middle of the strip. Returns the size of one, { w, h }.
  local function lay(keys, icon)
    local size, per, above, below, h
    if bar.asBars() then
      per, above, below, h = math.ceil((#keys + 1) / BAR_LINES), 0, 0, iconstrip.BAR_H
      size = math.min(BAR_W, (boxW + BAR_GAP) // per - BAR_GAP)
    else
      local own, gap, texts = bar.sizes()
      size, above, below = labels.strip(texts, own, BOX_H)
      size, per = fit(#keys, size, gap, boxW)
      h = size
    end
    bar.show(keys, icon, size, per)
    local b, o = bar.element.bounds, bar.element.origin
    local w = #keys > 0 and (#keys < per and b.w + GAP + size or b.w) or size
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

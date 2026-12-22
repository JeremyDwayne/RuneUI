-- The list down the left of an options page: entries of a name over a smaller line, the one chosen gold, and a longer
-- list of saved records that scrolls and is put in order by dragging.
local controls = require("src/controls")
local draw = require("src/draw")
local listdrag = require("src/listdrag")
local scrollbar = require("src/scrollbar")

local sidelist = {}

sidelist.ROW_H = 44
local ROW_H = sidelist.ROW_H
local CHECK = 20
local PAD = 12
-- The room kept at the right end of an entry with a tick box or a count.
sidelist.END_W = 40

-- An entry w wide on parent, its text from x with room px kept right of it. onPick() runs as it is clicked, and with
-- onTick(ticked) it ends in a tick box. Returns { hit, title, note, labels, tick, group, show(name, line, picked) }:
-- labels lists its texts, which show colours, tick is its controls.check, and group moves and hides it all.
function sidelist.entry(parent, w, x, room, onPick, onTick)
  local W, group = draw.WINDOW, draw.group()
  local textW = w - x - room
  local hit = group.add(draw.hitArea(draw.rect(parent, W.panel, 0, 0, w, ROW_H)), 0, 0)
  local title = group.add(draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, textW, 20), x, 5)
  local note = group.add(draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, textW, 14), x, 24)
  draw.on(hit, "ONCLICK", function()
    onPick()
  end)
  local tick = nil
  if onTick ~= nil then
    tick = controls.check(parent, 0, 0, CHECK, onTick)
    group.add(tick.check, w - PAD - CHECK, (ROW_H - CHECK) // 2)
  end
  local entry = { hit = hit, title = title, note = note, tick = tick, group = group, labels = { title, note } }
  function entry.show(name, line, picked)
    draw.set(title, "content", name)
    draw.set(note, "content", line)
    draw.set(hit, "rgb", picked and W.accent or W.panel)
    for _, label in ipairs(entry.labels) do
      draw.set(label, "rgb", picked and W.accentText or W.text)
      draw.set(label, "isShadowed", not picked)
    end
  end
  return entry
end

-- A scrolling list of rows entries w wide from y on parent, each with a grip that drags it to another place, for deps:
-- { names(), every entry's id in order; movable(), how many of them, from the first, have a grip; title(id), for the
-- drag; move(id, to), putting one at place to; pick(id); tick(id, ticked), when entries have a tick box; fill(entry,
-- id, scrolls), drawing id on a sidelist.entry, scrolls true while the scrollbar shows; redraw(), run as it scrolls }.
-- state.first is how many entries are scrolled above it. Returns the functions below.
function sidelist.create(parent, y, w, rows, state, deps)
  state.first = state.first or 0
  local entries, bar = {}, nil
  local barLayer = draw.new(ui.Layer, parent)
  draw.pos(barLayer, w - scrollbar.WIDTH, y)
  draw.size(barLayer, scrollbar.WIDTH, rows * ROW_H)
  bar = scrollbar.create(barLayer, 0, 0, rows * ROW_H, function(to)
    state.first = bar.set(scrollbar.snap(to, state.first * ROW_H, ROW_H), #deps.names() * ROW_H) // ROW_H
    deps.redraw()
  end)
  for i = 1, rows do
    local entry
    entry = sidelist.entry(parent, w, listdrag.TEXT_X, sidelist.END_W, function()
      if entry.id ~= nil then
        deps.pick(entry.id)
      end
    end, deps.tick and function(ticked)
      deps.tick(entry.id, ticked)
    end)
    entry.group.place(0, y + (i - 1) * ROW_H)
    bar.wheel(entry.hit)
    entries[i] = entry
  end
  local grips = listdrag.create(parent, 0, y, w, ROW_H, rows, {
    count = deps.movable,
    first = function()
      return state.first
    end,
    title = function(index)
      return deps.title(deps.names()[index])
    end,
    dim = function(row, dimmed)
      for _, label in ipairs(entries[row].labels) do
        draw.set(label, "alpha", dimmed and 0.4 or 1)
      end
    end,
    move = function(from, to)
      deps.move(deps.names()[from], to)
    end,
  })
  for _, grip in ipairs(grips.grips) do
    bar.wheel(grip)
  end

  local list = { entries = entries }

  -- Draws the entries that show, and returns where the last ends.
  function list.show()
    local names = deps.names()
    local scrolls = #names > rows
    state.first = math.min(state.first, math.max(0, #names - rows))
    draw.set(barLayer, "hidden", not scrolls)
    bar.set(state.first * ROW_H, #names * ROW_H)
    for i, entry in ipairs(entries) do
      entry.id = names[state.first + i]
      entry.group.set("hidden", entry.id == nil)
      if entry.id ~= nil then
        -- Clear of the scrollbar while it shows.
        local shownW = w - (scrolls and scrollbar.WIDTH or 0)
        draw.size(entry.hit, shownW, ROW_H)
        if entry.tick ~= nil then
          draw.pos(entry.tick.check, shownW - PAD - CHECK, entry.group.y + (ROW_H - CHECK) // 2)
        end
        deps.fill(entry, entry.id, scrolls)
      end
    end
    grips.show()
    return y + math.min(#names, rows) * ROW_H
  end

  -- Scrolls to the last entry, as after one is added.
  function list.last()
    state.first = math.max(0, #deps.names() - rows)
  end

  -- Builds the scrollbar's grab area, after everything on parent it must sit above.
  function list.grip()
    bar.grip(parent, w - scrollbar.WIDTH, y)
  end

  function list.follow()
    bar.follow()
    grips.follow()
  end

  function list.cancel()
    bar.cancel()
    grips.cancel()
  end

  list.destroy = bar.destroy
  return list
end

return sidelist

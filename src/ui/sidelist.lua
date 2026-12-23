-- The list down the left of an options page: entries of a name over a smaller line, the one chosen dark gold in a
-- gold edge, and a longer list of saved records that scrolls and is put in order by dragging.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local listdrag = require("src/ui/listdrag")
local scrollbar = require("src/ui/scrollbar")

local sidelist = {}

sidelist.ROW_H = 44
local ROW_H = sidelist.ROW_H
local CHECK = 20
local PAD = 12
-- The room kept at the right end of an entry with a tick box or a count.
sidelist.END_W = 40

-- An entry w wide on parent, its text from x with room px kept right of it. onPick() runs as it is clicked, and with
-- onTick(ticked) it ends in a tick box. lineH makes it a name alone, lineH tall, with no note. Returns { hit, face,
-- title, note, labels, tick, group, show(name, line, picked) }: face is the fill 1px inside hit, labels lists its
-- texts, which a drag dims, tick is its controls.check, and group moves and hides it all.
function sidelist.entry(parent, w, x, room, onPick, onTick, lineH)
  local W, group = draw.WINDOW, draw.group()
  local textW, h = w - x - room, lineH or ROW_H
  local function text(font, y, textH)
    return group.add(draw.windowText(parent, font, ui.AlignMode.TOPLEFT, 0, 0, textW, textH), x, y)
  end
  local hit = group.add(draw.hitArea(draw.rect(parent, W.panel, 0, 0, w, h)), 0, 0)
  local face = group.add(draw.rect(parent, W.panel, 0, 0, w - 2, h - 2), 1, 1)
  local title = text(draw.FONTS.body, lineH and 0 or 5, lineH or 20)
  local note = lineH == nil and text(draw.FONTS.small, 24, 14) or nil
  draw.on(hit, "ONCLICK", function()
    controls.forgetAsk()
    onPick()
  end)
  local tick = nil
  if onTick ~= nil then
    tick = controls.check(parent, 0, 0, CHECK, onTick)
    group.add(tick.check, w - PAD - CHECK, (ROW_H - CHECK) // 2)
  end
  local entry = { hit = hit, face = face, title = title, note = note, tick = tick, group = group }
  entry.labels = { title, note }
  function entry.show(name, line, picked)
    draw.set(title, "content", name)
    if note ~= nil then
      draw.set(note, "content", line)
    end
    controls.paintChosen(hit, face, picked, W.panel)
  end
  return entry
end

-- A scrolling list of rows entries w wide from y on parent, each with a grip that drags it to another place, for
-- deps: { names(), every entry's id in order; movable(), how many of them, from the first, have a grip; title(id),
-- for the drag; move(id, to), putting one at place to; pick(id); tick(id, ticked), when entries have a tick box;
-- fill(entry, id, scrolls), drawing id on a sidelist.entry, scrolls true while the scrollbar shows; redraw(), run as
-- it scrolls; lineH, when entries are a name alone }. state.first is how many entries are scrolled above it. Returns
-- the functions below.
function sidelist.create(parent, y, w, rows, state, deps)
  local rowH = deps.lineH or ROW_H
  state.first = state.first or 0
  local entries, bar = {}, nil
  local barLayer = draw.new(ui.Layer, parent)
  draw.pos(barLayer, w - scrollbar.WIDTH, y)
  draw.size(barLayer, scrollbar.WIDTH, rows * rowH)
  bar = scrollbar.create(barLayer, 0, 0, rows * rowH, function(to)
    state.first = bar.set(scrollbar.snap(to, state.first * rowH, rowH), #deps.names() * rowH) // rowH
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
    end, deps.lineH)
    entry.group.place(0, y + (i - 1) * rowH)
    bar.wheel(entry.hit)
    entries[i] = entry
  end
  local grips = listdrag.create(parent, 0, y, w, rowH, rows, {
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
    bar.set(state.first * rowH, #names * rowH)
    for i, entry in ipairs(entries) do
      entry.id = names[state.first + i]
      entry.group.set("hidden", entry.id == nil)
      if entry.id ~= nil then
        -- Clear of the scrollbar while it shows.
        local shownW = w - (scrolls and scrollbar.WIDTH or 0)
        draw.size(entry.hit, shownW, rowH)
        draw.size(entry.face, shownW - 2, rowH - 2)
        if entry.tick ~= nil then
          draw.pos(entry.tick.check, shownW - PAD - CHECK, entry.group.y + (rowH - CHECK) // 2)
        end
        deps.fill(entry, entry.id, scrolls)
      end
    end
    grips.show()
    return y + math.min(#names, rows) * rowH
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

  list.dragging = grips.dragging
  list.destroy = bar.destroy
  return list
end

return sidelist

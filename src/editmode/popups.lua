-- Where edit mode's popups sit: beside the click that opened them, clear of every part of the HUD, the toolbar and each
-- other. A popup is { layer, w, h }, its size as it last drew.
local draw = require("src/ui/draw")
local edittoolbar = require("src/editmode/edittoolbar")
local layout = require("src/lib/layout")

local popups = {}

-- edit is what src/editmode/editmode shares with its parts. Returns { open, settle, close }.
function popups.create(edit)
  -- The open popups in the order opened, each { popup, name, x, y }: the part it works on and where it sits.
  local open = {}
  local self = {}

  local function find(popup)
    for i, entry in ipairs(open) do
      if entry.popup == popup then
        return i, entry
      end
    end
  end

  -- What entry's popup has to stay clear of, all of it first, then less while there is no room: every part in use,
  -- then only its own and the one that is anchored to, then nothing but the toolbar and the other popups.
  local function avoids(entry)
    local own = edit.overlays.box(entry.name)
    local fixed = {}
    local bar = edittoolbar.BOX
    fixed[1] = { x = bar.x, y = bar.y - edit.h, w = bar.w, h = bar.h }
    for _, other in ipairs(open) do
      if other ~= entry then
        fixed[#fixed + 1] = { x = other.x, y = other.y, w = other.popup.w, h = other.popup.h }
      end
    end
    local every = { own, table.unpack(fixed) }
    for name, o in pairs(edit.overlays.byName) do
      if o.element.inUse ~= false and edit.resolved[name] ~= nil then
        every[#every + 1] = edit.rectOf(name)
      end
    end
    local anchor = edit.saved.anchors()[entry.name]
    local pair = { own, table.unpack(fixed) }
    if anchor ~= nil and edit.resolved[anchor.target] ~= nil and edit.elements[anchor.target] ~= nil then
      pair[#pair + 1] = edit.rectOf(anchor.target)
    end
    return { every, pair, fixed }
  end

  -- Puts entry's popup as near to at, a point from the window's bottom center, as it goes.
  local function place(entry, at)
    local w, h = entry.popup.w, entry.popup.h
    local area = { x = -edit.w // 2, y = -edit.h, w = edit.w, h = edit.h }
    local x, y = nil, nil
    for _, avoid in ipairs(avoids(entry)) do
      if x == nil then
        x, y = layout.beside(at, w, h, avoid, area)
      end
    end
    entry.x, entry.y = x or area.x, y or area.y
    draw.place(entry.popup.layer, entry.x, entry.y, 0.5, 1)
  end

  -- Puts popup, which works on the part called name, beside the cursor, or leaves it where it is when it is open
  -- already.
  function self.open(popup, name)
    local _, entry = find(popup)
    if entry ~= nil then
      entry.name = name
      self.settle()
      return
    end
    entry = { popup = popup, name = name, x = 0, y = 0 }
    local mx, my = draw.cursor()
    local own = edit.overlays.box(name)
    local at = { x = own.x + own.w // 2, y = own.y + own.h // 2 }
    if mx ~= nil then
      at.x, at.y = mx - edit.w // 2, my - edit.h
    end
    place(entry, at)
    open[#open + 1] = entry
  end

  -- Moves each popup that its part, or a new size, has left over the part or past the window's edge, no further than
  -- it needs to go.
  function self.settle()
    for _, entry in ipairs(open) do
      local w, h = entry.popup.w, entry.popup.h
      local over = layout.touches(entry.x, entry.y, w, h, edit.overlays.box(entry.name), 0)
      if over or entry.x + w > edit.w // 2 or entry.y + h > 0 then
        place(entry, { x = entry.x + w // 2, y = entry.y + h // 2 })
      end
    end
  end

  function self.close(popup)
    local i = find(popup)
    if i ~= nil then
      table.remove(open, i)
    end
  end

  return self
end

return popups

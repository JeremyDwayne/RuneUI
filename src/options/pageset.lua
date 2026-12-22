-- The options window's pages, one shown at a time, each built on its first visit on a layer of its own. Every page is
-- made and called the same way, so the window never asks which one shows.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")

local pageset = {}

local function nothing() end
-- What a page's module returns besides open(), which redraws the page from settings as it comes to the front. One
-- with no use for a function leaves it out.
local PAGE = {
  open = nothing,
  -- Runs every frame, to move a held drag.
  follow = nothing,
  -- Closes its popups, as a click on the page's background or Esc does, and says whether one shows.
  closePopups = nothing,
  popupOpen = nothing,
  -- Ends its drags as the window closes.
  close = nothing,
  -- Frees what it built outside its layer.
  destroy = nothing,
  -- Adds the right click menu's entries over the icon under the mouse to e, through add(e, text, action, arg).
  menuEntries = nothing,
  -- Runs each server tick while the page shows.
  tick = nothing,
  -- Redraws the page as the worn weapon changes style, for the colours on it that follow the style.
  restyle = nothing,
}

-- The most pages kept built, as the biggest hold about 1,000 of the plugin layer's 4,096 ids each.
local KEPT = 3

-- The pages of list on layers w by h at x, 0 on parent. list: { id, label, settings, create } each, create(layer, w,
-- h, deps, state) making a page, settings true for one whose backdrop takes the wheel. states holds each page's state
-- by id, a table for the choices made on it, which outlives its page and the window. Returns the functions below and
-- the other PAGE functions, which run on the page shown.
function pageset.create(parent, x, w, h, list, deps, states)
  -- Holds the pages' layers, so one built later still draws under what the window built after them.
  local body = draw.new(ui.Layer, parent)
  draw.pos(body, x, 0)
  draw.size(body, w, h)
  -- The pages built, { id, page, layer } each, the one shown last at the end, and the page shown.
  local built = {}
  local shown = PAGE

  local pages = {}
  for name in pairs(PAGE) do
    pages[name] = function(...)
      return shown[name](...)
    end
  end
  local function each(name)
    for _, b in ipairs(built) do
      b.page[name]()
    end
  end

  function pages.closePopups()
    each("closePopups")
    controls.forgetAsk()
  end

  function pages.destroy()
    each("destroy")
  end

  -- Forgets the choices made on every page too, but for how far a settings page is scrolled.
  function pages.close()
    pages.closePopups()
    each("close")
    for _, entry in ipairs(list) do
      local state = states[entry.id]
      states[entry.id] = entry.settings and state and { scroll = state.scroll } or nil
    end
  end

  local function indexOf(id)
    for i, b in ipairs(built) do
      if b.id == id then
        return i
      end
    end
  end

  local function add(entry)
    local layer = draw.new(ui.Layer, body)
    draw.size(layer, w, h)
    if not entry.settings then
      local backdrop = draw.hitArea(draw.rect(layer, draw.WINDOW.panel, 0, 0, w, h))
      draw.on(backdrop, "ONCLICK", pages.closePopups)
    end
    states[entry.id] = states[entry.id] or {}
    local page = setmetatable(entry.create(layer, w, h, deps, states[entry.id]), { __index = PAGE })
    built[#built + 1] = { id = entry.id, page = page, layer = layer }
  end

  -- Builds page id unless it is, in place of the one shown longest ago once KEPT are.
  function pages.build(id)
    if indexOf(id) ~= nil then
      return
    end
    if #built == KEPT then
      local oldest = table.remove(built, 1)
      oldest.page.closePopups()
      oldest.page.close()
      oldest.page.destroy()
      draw.destroy(oldest.layer)
    end
    for _, entry in ipairs(list) do
      if entry.id == id then
        add(entry)
      end
    end
  end

  -- Shows page id alone, building it on its first visit.
  function pages.show(id)
    pages.build(id)
    pages.closePopups()
    local front = table.remove(built, indexOf(id))
    built[#built + 1] = front
    shown = front.page
    for _, b in ipairs(built) do
      draw.set(b.layer, "hidden", b ~= front)
    end
    shown.open()
  end

  return pages
end

return pageset

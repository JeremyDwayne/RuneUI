-- What RuneUI adds to the filter menu of the game's ability books, which their funnel button opens: a panel against
-- that menu with a tick for RuneUI's own filter of the page the book is turned to, and a button that opens the list of
-- what that page shows in the options. The game's menu is only read, and the panel goes when it does. The prayer
-- window's funnel opens no menu, so src/game/menus has the same two for it.
--
-- Nothing tells of the menu opening, so frame looks for it for a moment after each click, follows it while it is open,
-- and reads nothing at any other time.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local popup = require("src/ui/popup")

local bookmenu = {}

-- Frames after a click in which the menu it opens is looked for, about half a second.
local LOOKS = 15
-- The panel's padding, the heights of its tick's row and its button, and the least width both fit in.
local PAD = 6
local ROW_H = 18
local BUTTON_H = 22
local MIN_W = 150
local H = 3 * PAD + ROW_H + BUTTON_H

-- root is a layer over the game's windows that spans the screen at the game's own size. deps:
--
-- menu()          the src/data/abilitybooks page that the game's open drop-down menu is for, and that menu's box, x, y,
--                 w, h, or nil when it is for none
-- isOn(page)      whether RuneUI filters that page
-- set(page, on)   turns that on or off
-- list(page)      opens the options on that page's list
--
-- Returns { clicked = function run on each click, frame = function run on each rendered frame }.
function bookmenu.create(root, deps)
  local looks = 0
  -- The panel while it is open: { page, menuW, w, layer, tick }, menuW being the width of the menu it is against.
  local panel = nil

  local function build(page, menuW)
    local W = draw.WINDOW
    local w = math.max(menuW, MIN_W)
    local layer = draw.new(ui.Layer, root)
    draw.size(layer, w, H)
    draw.hitArea(draw.rect(layer, W.bronze, 0, 0, w, H))
    draw.inside(layer, W.popup, 0, 0, w, H)
    -- Its label ticks it too, as in the game's menu.
    local row = draw.hitArea(draw.rect(layer, W.popup, PAD, PAD, w - 2 * PAD, ROW_H))
    draw.on(row, "ONCLICK", function()
      deps.set(page, not deps.isOn(page))
    end)
    local tick = controls.check(layer, PAD, PAD + (ROW_H - controls.CHECK) // 2, function(on)
      deps.set(page, on)
    end)
    local x = PAD + controls.CHECK + controls.GAP
    local label = draw.windowText(layer, draw.FONTS.tipText, ui.AlignMode.TOPLEFT, x, PAD, w - PAD - x, ROW_H)
    draw.set(label, "content", "RuneUI filter")
    controls.button(layer, "Choose " .. page.noun, PAD, 2 * PAD + ROW_H, w - 2 * PAD, BUTTON_H, "dark", function()
      deps.list(page)
    end)
    return { page = page, menuW = menuW, w = w, layer = layer, tick = tick }
  end

  local m = {}

  function m.clicked()
    looks = LOOKS
  end

  function m.frame()
    if panel == nil and looks == 0 then
      return
    end
    looks = math.max(looks - 1, 0)
    local page, x, y, w, h = deps.menu()
    if panel ~= nil and (panel.page ~= page or panel.menuW ~= w) then
      draw.destroy(panel.layer)
      panel = nil
    end
    if page == nil then
      return
    end
    panel = panel or build(page, w)
    draw.pos(panel.layer, popup.place({ x = x, y = y, h = h }, panel.w, H, draw.window(root)))
    panel.tick.show(deps.isOn(page))
  end

  return m
end

return bookmenu

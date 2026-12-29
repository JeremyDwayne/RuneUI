-- What RuneUI adds to the filter menu of the game's ability books, which their funnel button opens: two more rows in
-- that menu, under the game's own and drawn as they are. One ticks RuneUI's own filter of the page the book is turned
-- to, and the other opens the list of what that page shows in the options. They go when the menu does. The prayer
-- window's funnel opens no menu, so src/game/menus has the same two for it.
--
-- Nothing tells of the menu opening, so frame looks for it for a moment after each click and while it is open, and
-- reads nothing at any other time.
local draw = require("src/ui/draw")
local dropdown = require("src/game/dropdown")
local id = require("src/data/gameids")

local bookmenu = {}

-- Frames after a click in which the menu it opens is looked for, about half a second.
local LOOKS = 15
-- The side of a tick's picture and where the game starts it in a row, and the picture for on and for off.
local TICK, TICK_X = 14, 5
local TICKS = { [true] = id.Sprite.RS3_BTN_CHECKBOX_SMALL_2, [false] = id.Sprite.RS3_BTN_CHECKBOX_SMALL_0 }

-- deps:
--
-- menu()          the src/data/abilitybooks page that the game's open drop-down menu is for and the interface that
--                 opened it, or nil when it is for none
-- isOn(page)      whether RuneUI filters that page
-- set(page, on)   turns that on or off
-- list(page)      opens the options on that page's list
--
-- Returns { clicked = function run on each click, frame = function run on each rendered frame, close = function that
-- takes the rows out of the menu }.
function bookmenu.create(deps)
  local looks = 0
  -- The rows while the menu is open: { page, owner, layer, tick }.
  local rows = nil

  local function build(page, owner)
    local room = dropdown.grow(2)
    if room == nil then
      return nil
    end
    local layer = draw.new(ui.Layer, room.parent)
    draw.pos(layer, 0, room.y)
    draw.size(layer, room.w, 2 * room.h)
    local light = draw.rect(layer, draw.WINDOW.buttonHover, 0, 0, room.w, room.h)
    draw.set(light, "hidden", true)
    -- The row the mouse is on, as the client can tell of the next before it tells that this one was left.
    local lit = nil

    local function row(place, words, onClick)
      local y = (place - 1) * room.h
      local hit = draw.hitArea(draw.rect(layer, 0x000000, 0, y, room.w, room.h))
      draw.set(hit, "alpha", 0)
      draw.on(hit, "ONMOUSEOVER", function()
        lit = place
        draw.set(light, "rgb", dropdown.light(false) or draw.WINDOW.buttonHover)
        draw.pos(light, 0, y)
        draw.set(light, "hidden", false)
      end)
      draw.on(hit, "ONMOUSELEAVE", function()
        if lit == place then
          lit = nil
          draw.set(light, "hidden", true)
          dropdown.light(true)
        end
      end)
      draw.on(hit, "ONCLICK", onClick)
      local font = room.font or draw.FONTS.tipText
      local label = draw.text(layer, font, ui.AlignMode.TOPLEFT, room.x, y, room.w - room.x, room.h)
      draw.set(label, "rgb", room.rgb or draw.COLOURS.tipText)
      draw.set(label, "content", words)
    end

    row(1, "RuneUI filter", function()
      deps.set(page, not deps.isOn(page))
    end)
    row(2, "Choose " .. page.noun, function()
      deps.list(page)
    end)
    local tick = draw.new(ui.Sprite, layer)
    draw.pos(tick, TICK_X, (room.h - TICK) // 2)
    draw.size(tick, TICK, TICK)
    return { page = page, owner = owner, layer = layer, tick = tick }
  end

  local m = {}

  function m.clicked()
    looks = LOOKS
  end

  function m.close()
    if rows ~= nil then
      dropdown.shrink()
      draw.destroy(rows.layer)
      rows = nil
    end
  end

  function m.frame()
    if rows == nil and looks == 0 then
      return
    end
    looks = math.max(looks - 1, 0)
    local page, owner = deps.menu()
    if rows ~= nil and (rows.page ~= page or rows.owner ~= owner) then
      m.close()
    end
    if page == nil then
      return
    end
    rows = rows or build(page, owner)
    if rows ~= nil then
      dropdown.hold()
      draw.set(rows.tick, "sprite", TICKS[deps.isOn(page)])
    end
  end

  return m
end

return bookmenu

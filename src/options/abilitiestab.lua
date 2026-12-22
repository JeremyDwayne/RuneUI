-- The Cooldown manager's Abilities tab: the src/options/abilitygrid tiles of the bar chosen with the popups that
-- change them, and beside them which list of abilities they are.
local abilitygrid = require("src/options/abilitygrid")
local abilityicon = require("src/options/abilityicon")
local abilitypicker = require("src/options/abilitypicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local showrules = require("src/track/showrules")

local abilitiestab = {}

local LIST_W = 104
local BUTTON_H = 28
-- The search popup's place on the page.
local FIND_X = 14
local FIND_Y = 12

-- The choices of a list for each style or one for all, and under them on a per-style bar which hands' list of the
-- style the tiles are, ending at right. Any's shows unless the list for the hands wielded holds an ability. Returns
-- show(group, keys).
local function listChoices(layer, right, y, bar)
  local x, w = right - 2 * LIST_W + 4, 2 * LIST_W - 4
  local shared = {}
  for i, choice in ipairs({ { false, "Per style" }, { true, "Every style" } }) do
    shared[i] = controls.option(layer, choice[2], x + (i - 1) * LIST_W, y, LIST_W - 4, BUTTON_H, function()
      if bar.saved.setGroup(bar.state.bar, "shared", choice[1]) then
        bar.changed()
      end
    end)
    shared[i].shared = choice[1]
  end

  local handsY = y + BUTTON_H + 12
  local heading = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, handsY, w, 22)
  draw.set(heading, "content", "Hands")
  local parts = { heading }
  local hands = {}
  for i, choice in ipairs(showrules.HANDS) do
    local choiceY = handsY + 26 + (i - 1) * (BUTTON_H + 4)
    hands[i] = controls.option(layer, choice.label, x, choiceY, w, BUTTON_H, function()
      bar.state.hands, bar.state.firstRow = choice.id, 0
      bar.closePopups()
      bar.redraw()
    end)
    hands[i].id = choice.id
    table.move({ hands[i].bg, hands[i].label, hands[i].canvas }, 1, 3, #parts + 1, parts)
  end
  local noteY = handsY + 26 + #showrules.HANDS * (BUTTON_H + 4) + 2
  local note = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, x, noteY, w, 36)
  draw.set(note, "rgb", draw.WINDOW.mutedText)
  parts[#parts + 1] = note
  local clear = controls.askButton(layer, "Clear this list", "Click to clear", x, noteY + 40, w, BUTTON_H, function()
    for _, key in ipairs({ table.unpack(bar.keys()) }) do
      bar.saved.remove(bar.state.bar, bar.listId(), key)
    end
    bar.changed()
  end)

  return function(group, keys)
    for _, choice in ipairs(shared) do
      controls.showOption(choice, choice.shared == group.shared)
    end
    draw.hideAll(parts, group.shared)
    for _, choice in ipairs(hands) do
      controls.showOption(choice, choice.id == bar.state.hands)
    end
    local own = bar.state.hands ~= "any"
    draw.set(note, "content", own and (#keys == 0 and "Empty, so Any's list shows" or "Own list of " .. #keys) or "")
    clear.group.set("hidden", group.shared or not own or #keys == 0)
  end
end

-- The tab in box, { x, y, w }, on layer, its popups on page, width by height, at whose top left layer lies. bar is
-- src/options/cooldownpage's chosen bar. Returns { show, closePopups, popupOpen, menuEntries, follow, cancel, destroy
-- }.
function abilitiestab.create(layer, page, width, height, box, bar)
  local grid, picker
  local iconX = box.x + (box.w - abilityicon.W) // 2
  local icons = abilityicon.create(page, iconX, box.y + abilitygrid.H + 8, bar, function()
    grid.mark()
  end)
  grid = abilitygrid.create(layer, page, box.x, box.y, bar, icons, function()
    picker.open()
  end)
  local showChoices = listChoices(layer, box.x + box.w, box.y, bar)
  picker = abilitypicker.create(page, FIND_X, FIND_Y, width - 2 * FIND_X, height - 2 * FIND_Y, bar)

  local tab = { cancel = grid.cancel }

  function tab.show()
    local keys = bar.keys()
    showChoices(bar.group(), keys)
    grid.show(keys, bar.tiles(keys))
    icons.redraw()
  end

  function tab.closePopups()
    picker.close()
    icons.close()
  end

  function tab.popupOpen()
    return picker.isOpen() or icons.isOpen()
  end

  -- Adds the right click menu's entries over the tile under the mouse, as a page does.
  function tab.menuEntries(e, add)
    local t = grid.hovered()
    if t ~= nil then
      icons.menuEntries(e, add, t)
    end
  end

  function tab.follow()
    grid.follow()
    picker.follow()
    icons.follow()
  end

  function tab.destroy()
    grid.destroy()
    picker.destroy()
    icons.destroy()
  end

  return tab
end

return abilitiestab

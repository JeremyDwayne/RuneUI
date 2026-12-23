-- The Cooldown manager's Abilities tab: the src/options/abilitygrid tiles of the bar chosen, beside them which list
-- of abilities they are, and under them the src/options/iconpanel settings of the icon chosen among them.
local abilitygrid = require("src/options/abilitygrid")
local abilitypicker = require("src/options/abilitypicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local iconpanel = require("src/options/iconpanel")
local ids = require("src/data/ids")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local abilitiestab = {}

local LIST_W = 104
local BUTTON_H = 28
local HANDS_X = 56
-- How far down the tab the panel of the icon chosen starts.
local PANEL_Y = 128
-- The lines between the tiles and the panel that say what the abilities not unlocked need, and the most that a
-- character of theirs averages.
local NEEDS, NEEDS_H, NEEDS_CHAR_W = 3, 14, 6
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

  local handsY = y + BUTTON_H + 8
  local noteY = handsY + BUTTON_H + 4
  local heading = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, handsY, HANDS_X, BUTTON_H)
  draw.set(heading, "content", "Hands")
  local note = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, x, noteY, w, 14)
  draw.set(note, "rgb", draw.WINDOW.mutedText)
  local clear = controls.askButton(layer, "Clear this list", "Click to clear", x, noteY + 18, w, BUTTON_H, function()
    for _, key in ipairs({ table.unpack(bar.keys()) }) do
      bar.saved.remove(bar.state.bar, bar.listId(), key)
    end
    bar.changed()
  end)
  -- Built last, so its open list covers what is under it.
  local hands = controls.choices(layer, x + HANDS_X, handsY, w - HANDS_X, BUTTON_H, showrules.HANDS, function(id)
    bar.state.hands, bar.state.firstRow = id, 0
    bar.closePopups()
    bar.redraw()
  end)

  return function(group, keys)
    for _, choice in ipairs(shared) do
      controls.showOption(choice, choice.shared == group.shared)
    end
    draw.hideAll({ heading, note, hands.list }, group.shared)
    hands.show(bar.state.hands)
    local own = bar.state.hands ~= "any"
    draw.set(note, "content", own and (#keys == 0 and "Empty, so Any's list shows" or "Own list of " .. #keys) or "")
    clear.group.set("hidden", group.shared or not own or #keys == 0)
  end
end

-- The lines w wide at x, y on layer that say what each ability on bar the player has not unlocked needs, the icon
-- chosen first. With more than fit, the last counts the rest. Returns show(keys).
local function needsLines(layer, x, y, w, bar)
  local lines = {}
  for i = 1, NEEDS do
    lines[i] = draw.windowText(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, x, y + (i - 1) * NEEDS_H, w, NEEDS_H)
    draw.set(lines[i], "rgb", draw.WINDOW.accent)
  end
  return function(keys)
    local needs = {}
    for _, tileKey in ipairs(keys) do
      local key = bar.shown(tileKey)
      local missing = bar.missing(key)
      if missing ~= nil then
        table.insert(needs, tileKey == bar.chosen() and 1 or #needs + 1, bar.tracker.name(key) .. " needs " .. missing)
      end
    end
    if #needs > NEEDS then
      needs[NEEDS] = #needs - NEEDS + 1 .. " more are not unlocked"
    end
    for i, line in ipairs(lines) do
      draw.set(line, "content", util.cut(needs[i] or "", w // NEEDS_CHAR_W))
    end
  end
end

-- The tab in box, { x, y, w }, on layer, its popups on page, width by height, at whose top left layer lies. bar is
-- src/options/cooldownpage's chosen bar. Returns { show, closePopups, popupOpen, menuEntries, follow, cancel, destroy
-- }.
function abilitiestab.create(layer, page, width, height, box, bar)
  local picker
  local grid = abilitygrid.create(layer, page, box.x, box.y, bar, function()
    picker.open()
  end)
  local needsY = box.y + abilitygrid.H + 3
  local showNeeds = needsLines(layer, box.x, needsY, box.w - 2 * LIST_W, bar)
  local panel = iconpanel.create(layer, page, box.x, box.y + PANEL_Y, box.w, height, bar)
  local showChoices = listChoices(layer, box.x + box.w, box.y, bar)
  picker = abilitypicker.create(page, FIND_X, FIND_Y, width - 2 * FIND_X, height - 2 * FIND_Y, bar)

  local tab = { cancel = grid.cancel, dragging = grid.dragging }

  function tab.show()
    local keys = bar.keys()
    showChoices(bar.group(), keys)
    grid.show(keys, bar.tiles(keys))
    showNeeds(keys)
    panel.show()
  end

  -- Draws an open search again, for rows the player has just unlocked.
  tab.refill = picker.refill

  function tab.closePopups()
    picker.close()
    panel.close()
  end

  function tab.popupOpen()
    return picker.isOpen() or panel.isOpen()
  end

  local function changeIcon(key)
    bar.choose(key)
    panel.choose()
  end

  local function remove(key)
    bar.saved.remove(bar.state.bar, bar.listId(), key)
    bar.closePopups()
    bar.changed()
  end

  local function switchEssence(key)
    bar.saved.setFromEssence(key, not bar.saved.fromEssence(key))
    bar.changed()
  end

  -- Each ability's Remove entry by key, as the client builds the menu every frame.
  local removeLabels = {}

  -- Adds the right click menu's entries over the tile under the mouse, as a page does.
  function tab.menuEntries(e, add)
    local t = grid.hovered()
    if t == nil then
      return
    end
    removeLabels[t.key] = removeLabels[t.key] or "Remove " .. bar.name(t.key)
    add(e, "Change icon", changeIcon, t.key)
    add(e, removeLabels[t.key], remove, t.key)
    if ids.isWeapon(t.key) then
      local use = bar.saved.fromEssence(t.key) and "Use from equipped weapon" or "Use from Essence of Finality"
      add(e, use, switchEssence, t.key)
    end
  end

  function tab.follow()
    grid.follow()
    picker.follow()
    panel.follow()
  end

  function tab.destroy()
    grid.destroy()
    picker.destroy()
    panel.close()
  end

  return tab
end

return abilitiestab

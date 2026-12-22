-- A row of tab buttons over a layer for each tab, built on the tab's first visit.
local controls = require("src/controls")
local draw = require("src/draw")

local tabs = {}

local GAP = 6
local BUTTON_H = 28

-- Tabs for list, { id, label } each, the first in front, their buttons from box.x, box.y on parent, box.w wide. Each
-- tab's layer is width by height at parent's top left. build[id](layer) fills a tab's layer and returns its show(), and
-- picked() runs as the player picks a tab. Returns { show() }, which draws the tab in front, building it first.
function tabs.create(parent, box, width, height, list, build, picked)
  -- Holds the tabs' layers, so a tab built later still draws under what the page builds after its tabs.
  local body = draw.new(ui.Layer, parent)
  draw.size(body, width, height)
  local front, built, buttons = list[1].id, {}, {}
  local group = controls.optionGroup(parent)
  for i, tab in ipairs(list) do
    buttons[i] = controls.option(parent, tab.label, box.x + (i - 1) * (box.w + GAP), box.y, box.w, BUTTON_H, function()
      front = tab.id
      picked()
    end, group)
  end
  return {
    show = function()
      if built[front] == nil then
        local layer = draw.new(ui.Layer, body)
        draw.size(layer, width, height)
        built[front] = { layer = layer, show = build[front](layer) }
      end
      for i, tab in ipairs(list) do
        controls.showOption(buttons[i], tab.id == front)
      end
      for id, tab in pairs(built) do
        draw.set(tab.layer, "hidden", id ~= front)
      end
      built[front].show()
    end,
  }
end

return tabs

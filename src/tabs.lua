-- Layers shown one at a time, each built on its first showing, and the row of buttons that picks among them.
local controls = require("src/controls")
local draw = require("src/draw")

local tabs = {}

local GAP = 6
local BUTTON_H = 28

-- Layers width by height at parent's top left. Returns show(key, build), which puts key's layer in front and redraws
-- it, after build(layer) has filled it on its first showing and returned its redraw.
function tabs.stack(parent, width, height)
  -- Holds the layers, so one built later still draws under what the page built after the stack.
  local body = draw.new(ui.Layer, parent)
  draw.size(body, width, height)
  local built = {}
  return function(key, build)
    if built[key] == nil then
      local layer = draw.new(ui.Layer, body)
      draw.size(layer, width, height)
      built[key] = { layer = layer, show = build(layer) }
    end
    for other, pane in pairs(built) do
      draw.set(pane.layer, "hidden", other ~= key)
    end
    built[key].show()
  end
end

-- A button for each of list, { id, label }, the first in front, box.w wide from box.x, box.y on parent, over a stack of
-- layers width by height. builds[id] fills a tab's layer, as tabs.stack's build, and picked() runs as the player picks
-- a tab. Returns { show() }, which draws the tab in front.
function tabs.create(parent, box, width, height, list, builds, picked)
  local front, buttons = list[1].id, {}
  local showLayer = tabs.stack(parent, width, height)
  local group = controls.optionGroup(parent)
  for i, tab in ipairs(list) do
    buttons[i] = controls.option(parent, tab.label, box.x + (i - 1) * (box.w + GAP), box.y, box.w, BUTTON_H, function()
      front = tab.id
      picked()
    end, group)
  end
  return {
    show = function()
      for i, tab in ipairs(list) do
        controls.showOption(buttons[i], tab.id == front)
      end
      showLayer(front, builds[front])
    end,
  }
end

return tabs

-- Layers shown one at a time, each built on its first showing, and the row of buttons that picks among them.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")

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

-- A button for each of list, { id, label }, box.w wide in a row from box.x, box.y on parent, the one for state.tab
-- lit, the first until the player picks another, which runs picked(). group is the controls.optionGroup they share,
-- or nil for a frame each, so one can hide. Returns their redraw and the buttons.
function tabs.buttons(parent, box, list, state, picked, group)
  state.tab = state.tab or list[1].id
  local buttons = {}
  for i, tab in ipairs(list) do
    buttons[i] = controls.option(parent, tab.label, box.x + (i - 1) * (box.w + GAP), box.y, box.w, BUTTON_H, function()
      state.tab = tab.id
      controls.forgetAsk()
      picked()
    end, group)
  end
  return function()
    for i, tab in ipairs(list) do
      controls.showOption(buttons[i], tab.id == state.tab)
    end
  end,
    buttons
end

-- tabs.buttons in one group over a stack of layers width by height. builds[id] fills a tab's layer, as tabs.stack's
-- build. Returns the redraw of the buttons and the tab in front.
function tabs.create(parent, box, width, height, list, state, builds, picked)
  local showLayer = tabs.stack(parent, width, height)
  local showButtons = tabs.buttons(parent, box, list, state, picked, controls.optionGroup(parent))
  return function()
    showButtons()
    showLayer(state.tab, builds[state.tab])
  end
end

return tabs

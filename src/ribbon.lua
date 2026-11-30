-- RuneUI's panel on the plugin ribbon: the Options button, and switches for out of combat fading and action bar
-- fading, so a player can turn either off, such as while skilling, without opening the options window. src/options
-- builds it each time the client builds the ribbon's content layer.
local autohide = require("src/autohide")
local controls = require("src/controls")
local draw = require("src/draw")

local ribbon = {}

-- The Options button's spot and size, and the switches under it: each a check box, then its label.
local OPTIONS_X = 10
local OPTIONS_Y = 10
local OPTIONS_W = 100
local OPTIONS_H = 28
local SWITCHES_Y = 50
local CHECK = 18
local LABEL_GAP = 8
local LABEL_W = 160
local SWITCH_GAP = 8

-- The switches top down: each label, whether it is on for an appearance, and set(saved, on) saving it.
local SWITCHES = {
  {
    label = "Out of combat",
    on = autohide.reads,
    set = function(saved, on)
      saved.setOutOfCombat(on)
    end,
  },
  {
    label = "Action bar fading",
    on = function(appearance)
      return appearance.fadeBars
    end,
    set = function(saved, on)
      saved.setAppearance("fadeBars", on)
    end,
  },
}

-- Builds the panel on layer, the ribbon's content layer. deps: { saved = src/settings, open = function opening the
-- options window, changed = function run after a switch saves }. Returns show(), which ticks each check box from
-- the settings.
function ribbon.create(layer, deps)
  controls.gameButton(layer, "Options", OPTIONS_X, OPTIONS_Y, OPTIONS_W, OPTIONS_H, deps.open)
  local boxes = {}

  -- Runs after any page change, also while the panel is closed and the client may have destroyed its layer,
  -- so each write goes through pcall.
  local function show()
    local appearance = deps.saved.appearance()
    for i, switch in ipairs(SWITCHES) do
      pcall(boxes[i].show, switch.on(appearance) == true)
    end
  end

  for i, switch in ipairs(SWITCHES) do
    local y = SWITCHES_Y + (i - 1) * (CHECK + SWITCH_GAP)
    boxes[i] = controls.check(layer, OPTIONS_X, y, CHECK, function(ticked)
      switch.set(deps.saved, ticked)
      deps.changed()
    end)
    local label =
      draw.text(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, OPTIONS_X + CHECK + LABEL_GAP, y, LABEL_W, CHECK)
    draw.set(label, "content", switch.label)
  end
  show()
  return show
end

return ribbon

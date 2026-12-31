-- RuneUI's panel on the plugin ribbon: the Options button, the Profile dropdown, and switches for out of combat fading,
-- action bar fading and the minimap button, so a player can change profile or turn any off, such as while skilling,
-- without opening the options window. The minimap button's right click menu offers the same switches.
-- src/options/options builds it each time the client builds the ribbon's content layer.
local autohide = require("src/settings/autohide")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local windowpalette = require("src/settings/windowpalette")

local ribbon = {}

-- The Options button's spot and size, the Profile heading and dropdown under it, and the switches under those:
-- each a check box, then its label.
local OPTIONS_X = 10
local OPTIONS_Y = 10
local OPTIONS_W = 100
local OPTIONS_H = 28
local PROFILE_Y = 48
local DROPDOWN_W = 200
local SWITCHES_Y = 104
local LINE_H = 18
local LABEL_GAP = 8
local LABEL_W = 160
local SWITCH_GAP = 8

-- The switches top down: each label, whether it is on for an appearance, set(saved, on) saving it, and what its
-- entry on the minimap button's right click menu reads while it is off and while it is on.
local SWITCHES = {
  {
    label = "Out of combat",
    turnOn = "Turn on out of combat fading",
    turnOff = "Turn off out of combat fading",
    on = autohide.reads,
    set = function(saved, on)
      saved.setOutOfCombat(on)
    end,
  },
  {
    label = "Action bar fading",
    turnOn = "Turn on action bar fading",
    turnOff = "Turn off action bar fading",
    on = function(appearance)
      return appearance.fadeBars
    end,
    set = function(saved, on)
      saved.setAppearance("fadeBars", on)
    end,
  },
  {
    label = "Minimap button",
    turnOn = "Show minimap button",
    turnOff = "Hide minimap button",
    on = function(appearance)
      return appearance.minimapButton
    end,
    set = function(saved, on)
      saved.setAppearance("minimapButton", on)
    end,
  },
}

ribbon.SWITCHES = SWITCHES

local menu = { { text = "Edit mode" } }
for i, switch in ipairs(SWITCHES) do
  menu[i + 1] = { switch = switch }
end

-- The entries of the minimap button's right click menu for an appearance, each { text, switch }: edit mode, which has
-- no switch, then each of SWITCHES. The list is the same one each time, as the client builds the menu every frame.
function ribbon.menu(appearance)
  for _, entry in ipairs(menu) do
    local switch = entry.switch
    if switch ~= nil then
      entry.text = switch.on(appearance) and switch.turnOff or switch.turnOn
    end
  end
  return menu
end

-- Turns a switch on when it is off and off when it is on, saving it.
function ribbon.flip(saved, switch)
  switch.set(saved, not switch.on(saved.appearance()))
end

-- Builds the panel on layer, the ribbon's content layer. deps: { saved = src/settings/settings, open = function
-- opening the options window, useProfile(id) putting a profile in use, changed = function run after a switch saves }.
-- Returns show(), which shows the profile in use and ticks each check box from the settings.
function ribbon.create(layer, deps)
  controls.gameButton(layer, "Options", OPTIONS_X, OPTIONS_Y, OPTIONS_W, OPTIONS_H, deps.open)
  local heading = draw.text(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, OPTIONS_X, PROFILE_Y, LABEL_W, LINE_H)
  draw.set(heading, "content", "Profile")
  draw.set(heading, "rgb", windowpalette.PLAIN.accent)
  -- The profiles' version when the dropdown last listed them, and whether a pick on it is being put in use. The
  -- dropdown shows its own pick, so it is not listed again from inside its own event.
  local listed = nil
  local picking = false
  local dropdown = controls.dropdown(layer, OPTIONS_X, PROFILE_Y + 20, DROPDOWN_W, OPTIONS_H, function(id)
    picking = true
    deps.useProfile(id)
    picking = false
  end)
  local boxes = {}

  -- Runs after any page change, also while the panel is closed and the client may have destroyed its layer,
  -- so each write goes through pcall. The dropdown lists the profiles again only after they change.
  local function show()
    local appearance = deps.saved.appearance()
    for i, switch in ipairs(SWITCHES) do
      pcall(boxes[i].show, switch.on(appearance) == true)
    end
    local list = deps.saved.profiles()
    if listed ~= list.version() then
      listed = list.version()
      if not picking then
        pcall(dropdown.show, list.list(), list.active())
      end
    end
  end

  for i, switch in ipairs(SWITCHES) do
    local y, labelX = SWITCHES_Y + (i - 1) * (LINE_H + SWITCH_GAP), OPTIONS_X + controls.CHECK + LABEL_GAP
    boxes[i] = controls.check(layer, OPTIONS_X, y + (LINE_H - controls.CHECK) // 2, function(ticked)
      switch.set(deps.saved, ticked)
      deps.changed()
    end)
    local label = draw.text(layer, draw.FONTS.small, ui.AlignMode.TOPLEFT, labelX, y, LABEL_W, LINE_H)
    draw.set(label, "content", switch.label)
  end
  show()
  return show
end

return ribbon

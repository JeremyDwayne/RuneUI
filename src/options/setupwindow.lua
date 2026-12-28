-- The guided setup's window, one step at a time: what the HUD shows, how it looks, and saving it. It draws what is
-- picked and hands each pick to src/options/setup, which puts it on the HUD behind. Built again for each step.
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local paint = require("src/ui/paint")
local popupwindow = require("src/ui/popupwindow")
local profiles = require("src/settings/profiles")
local savedappearance = require("src/settings/savedappearance")
local savedscale = require("src/settings/savedscale")
local setuplooks = require("src/settings/setuplooks")
local slider = require("src/ui/slider")
local style = require("src/settings/style")
local swatch = require("src/ui/swatch")
local templates = require("src/settings/templates")

local setupwindow = {}

setupwindow.W = 664
setupwindow.H = 412
local CONTENT_W = setupwindow.W - 2 * popupwindow.BORDER
local CONTENT_H = setupwindow.H - popupwindow.TITLE_H - popupwindow.BORDER
local PAD = 14
local WIDTH = CONTENT_W - 2 * PAD
local RIGHT = PAD + WIDTH

local FONTS = draw.FONTS
local COLOURS = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT

-- A choice's height, the space from one to the next, and where its name and its note start in it.
local CHOICE_H, CHOICE_STEP = 36, 42
local NAME_X, NOTE_X = 42, 138
-- The side of a radio button, and the game's sprites for one that is on and one that is off.
local DOT = 16
local ON, OFF = id.Sprite.RS3_BTN_RADIO_ON, id.Sprite.RS3_BTN_RADIO_OFF
-- The side of a look's swatch, with its edges, the gap between two, the side of the one that is picked, and how far
-- from the end of their choice they end.
local SWATCH, SWATCH_GAP, OWN_SWATCH, SWATCH_INSET = 18, 2, 26, 9
local BUTTON_H, BUTTON_Y = 28, 332
local TIP_H, TIP_STEP = 30, 32

local SAMPLE = "The HUD below shows a sample fight. A padlock marks what this character has not unlocked, which stays "
  .. "off your HUD until it is."
local FIGHTING = "You are in a fight, so the HUD below shows your own. A sample fight takes its place once it ends."
local TOO_BIG = "Part of the HUD is off your screen"
local EASIEST = "Blue and orange are the easiest to tell apart with red-green colour blindness."
-- What to do, then what it opens or shows.
local TIPS = {
  { "Click the RuneUI button on the minimap", "Options" },
  { "Right click it, then Edit mode", "Move, resize and anchor each part" },
  { "Hold Shift and hover over the HUD", "What each part is" },
  { "Guided setup in the options", "This window again" },
}

local function text(parent, content, x, y, w, h, rgb, font)
  local t = draw.windowText(parent, font or FONTS.body, LEFT, x, y, w, h)
  draw.set(t, "content", content)
  draw.set(t, "rgb", rgb or COLOURS.text)
  return t
end

-- A row w by h at x, y, shaded inside a thin edge. Returns its edge and its face.
local function row(parent, x, y, w, h)
  return draw.rect(parent, COLOURS.line, x, y, w, h), draw.inside(parent, COLOURS.row, x, y, w, h)
end

-- A choice w wide at x, y: a radio button, its name, and a note or nil. onPick runs on a click anywhere on it. Returns
-- show(chosen).
local function choice(parent, x, y, w, name, note, onPick)
  local edge, face = row(parent, x, y, w, CHOICE_H)
  local dot = draw.new(ui.Sprite, parent)
  draw.pos(dot, x + 13, y + (CHOICE_H - DOT) // 2)
  draw.size(dot, DOT, DOT)
  text(parent, name, x + NAME_X, y, w - NAME_X, CHOICE_H)
  if note ~= nil then
    text(parent, note, x + NOTE_X, y, w - NOTE_X - 6, CHOICE_H, COLOURS.mutedText)
  end
  draw.on(draw.hitArea(edge), "ONCLICK", onPick)
  return function(chosen)
    controls.paintChosen(edge, face, chosen, COLOURS.row, COLOURS.line)
    draw.set(dot, "sprite", chosen and ON or OFF)
  end
end

-- Draws colours side by side as swatches that end at right, in the middle of a choice at y.
local function swatches(parent, right, y, colours)
  local step = SWATCH + SWATCH_GAP
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, right - #colours * step + SWATCH_GAP, y + (CHOICE_H - SWATCH) // 2)
  draw.size(canvas, #colours * step, SWATCH)
  local function redraw()
    canvas:Clear()
    for i, rgb in ipairs(colours) do
      local x = (i - 1) * step
      paint.rect(canvas, x, 0, SWATCH, SWATCH, draw.opaque(COLOURS.bronze))
      paint.box(canvas, x + 1, 1, SWATCH - 2, SWATCH - 2, draw.opaque(COLOURS.border), draw.opaque(rgb))
    end
  end
  redraw()
  draw.onRecolour(canvas, redraw)
end

-- Buttons side by side that end at the content's right edge, each { label, width, onPress }, the last one rightmost.
local function buttons(parent, list)
  local x = RIGHT
  for i = #list, 1, -1 do
    local label, w, onPress = table.unpack(list[i])
    x = x - w
    controls.gameButton(parent, label, x, BUTTON_Y, w, BUTTON_H, onPress)
    x = x - 10
  end
end

-- What fills the window at each step, on content. Each returns the redraw from picks and, if it has them, close(), run
-- before the window goes, and popup, a src/options/colourpicker. deps is setupwindow.open's.
local STEPS = {}

-- What the HUD shows, a template or a profile the player already has, and how large.
STEPS[1] = function(content, deps)
  local picks, saved, list = deps.picks, deps.saved, deps.saved.profiles()
  text(content, "Choose a preset and size", PAD, 10, WIDTH, 26, nil, FONTS.seconds)
  local shows = {}
  local y = 46
  for _, template in ipairs(templates.LIST) do
    local show = choice(content, PAD, y, WIDTH, template.name, template.about, function()
      deps.pickTemplate(template)
    end)
    shows[#shows + 1] = function()
      show(picks.profile == nil and picks.template == template)
    end
    y = y + CHOICE_STEP
  end
  local own = not list.untouched()
  -- The profile the dropdown names, which it keeps while a template is picked.
  local named = picks.profile or list.active()
  if own then
    local show = choice(content, PAD, y, WIDTH, "Existing profile", nil, function()
      deps.pickProfile(named)
    end)
    shows[#shows + 1] = function()
      show(picks.profile ~= nil)
    end
  end
  local about = text(content, SAMPLE, PAD, 260, WIDTH, 36, COLOURS.mutedText)
  -- The slider sits under the dropdown, which is as far inside its choice at the right as it is above and below.
  local inset, sizeY = (CHOICE_H - controls.H) // 2, 299
  local controlX = RIGHT - inset - slider.W
  text(content, "HUD scale", PAD, sizeY, 80, slider.H, COLOURS.accent)
  local tooBig = text(content, TOO_BIG, PAD + 86, sizeY, controlX - PAD - 86, slider.H)
  local size = slider.withBox(content, controlX, sizeY, savedscale.HUD, deps.pickScale)
  local forward = controls.gameButton(content, "Next", RIGHT - 120, BUTTON_Y, 120, BUTTON_H, function()
    if picks.profile ~= nil then
      deps.useProfile()
    else
      deps.go(2)
    end
  end)
  if own then
    local dropdown = controls.dropdown(content, controlX, y + inset, slider.W, controls.H, function(picked)
      named = picked
      deps.pickProfile(picked)
    end)
    dropdown.show(list.list(), named)
  end
  return function()
    for _, show in ipairs(shows) do
      show()
    end
    draw.set(about, "content", deps.sampling() and SAMPLE or FIGHTING)
    draw.set(tooBig, "hidden", deps.fits())
    size.show(saved.hudScale())
    draw.set(forward, "label", picks.profile ~= nil and "Use profile" or "Next")
  end,
    size.close
end

-- How it looks: its colours, font and text size.
STEPS[2] = function(content, deps)
  local picks, saved = deps.picks, deps.saved
  text(content, "Choose a style", PAD, 10, WIDTH, 26, nil, FONTS.seconds)
  text(content, "Colours", PAD, 48, WIDTH, 20, COLOURS.accent)
  local redraw
  local popup = colourpicker.create(content, CONTENT_W, CONTENT_H, saved, function()
    redraw()
  end)
  -- The colour the player picks for a HUD in one colour, as the popup takes it.
  local own = {
    label = "Colour",
    choices = style.COLOURS,
    get = function()
      return picks.own
    end,
    rgbOf = function(value)
      return style.barRgb("playerColour", value)
    end,
    set = function(value)
      deps.pickLook("own", value)
    end,
  }
  -- The choices are in two columns, and the font and the text size under them end where those do.
  local w = (WIDTH - 10) // 2
  local second = PAD + w + 10
  local shows, showOwn = {}, nil
  for i, look in ipairs(setuplooks.LIST) do
    local x, y = i % 2 == 1 and PAD or second, 74 + (i - 1) // 2 * CHOICE_STEP
    local left, top = x + w - SWATCH_INSET - OWN_SWATCH, y + (CHOICE_H - OWN_SWATCH) // 2
    local function openOwn()
      popup.open({ row = own }, { x = left, y = top, w = OWN_SWATCH, h = OWN_SWATCH })
    end
    local show = choice(content, x, y, w, look.label, nil, function()
      deps.pickLook(look.id, picks.own)
      if look.id == "own" then
        openOwn()
      end
    end)
    shows[i] = function()
      show(picks.look == look.id)
    end
    if look.id == "own" then
      showOwn = swatch.create(content, left, top, OWN_SWATCH, OWN_SWATCH, true, openOwn)
    else
      swatches(content, x + w - SWATCH_INSET, y, look.swatches)
    end
  end
  text(content, EASIEST, PAD, 158, WIDTH, 20, COLOURS.mutedText)
  local lineY = 194
  text(content, "Font", PAD, lineY, 80, controls.H, COLOURS.accent)
  text(content, "Text size", second, lineY, 80, controls.H, COLOURS.accent)
  local size = savedappearance.TEXT_SIZE
  local stepper = controls.stepper(content, RIGHT - controls.W, lineY, size.min, size.max, 1, function(n)
    deps.pickText("textStep", n - style.ROLES.body)
  end, function(n)
    return style.fontsAt(saved.appearance().font, n)
  end)
  buttons(content, {
    {
      "Back",
      120,
      function()
        deps.go(1)
      end,
    },
    {
      "Next",
      120,
      function()
        deps.go(3)
      end,
    },
  })
  local fontX = PAD + w - controls.W
  local fonts = controls.choices(content, fontX, lineY, controls.W, controls.H, style.FAMILIES, function(picked)
    deps.pickText("font", picked)
  end)
  function redraw()
    for _, show in ipairs(shows) do
      show()
    end
    showOwn(own, popup.isOpen())
    popup.redraw()
    fonts.show(saved.appearance().font)
    stepper.show(style.ROLES.body + saved.appearance().textStep)
  end
  return redraw, popup.close, popup
end

-- Saving it under a name, and where to find things later.
STEPS[3] = function(content, deps)
  local picks = deps.picks
  text(content, "Save the profile", PAD, 10, WIDTH, 26, nil, FONTS.seconds)
  text(content, "Name", PAD, 50, 60, controls.H, COLOURS.accent)
  local name = controls.inputField(content, PAD + 60, 50, 260, controls.H, profiles.NAME_MAX)
  draw.set(name, "content", picks.name or picks.template.name)
  controls.onEdit(name, function(_, reason, contents)
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      picks.name = contents
    end
  end)
  text(content, "Once it is saved", PAD, 100, WIDTH, 20, COLOURS.accent)
  for i, tip in ipairs(TIPS) do
    local y = 126 + (i - 1) * TIP_STEP
    row(content, PAD, y, WIDTH, TIP_H)
    text(content, tip[1], PAD + 12, y, 310, TIP_H)
    text(content, tip[2], PAD + 328, y, WIDTH - 334, TIP_H, COLOURS.mutedText)
  end
  buttons(content, {
    {
      "Back",
      100,
      function()
        deps.go(2)
      end,
    },
    {
      "Save and move parts",
      170,
      function()
        deps.save(true)
      end,
    },
    {
      "Save",
      110,
      function()
        deps.save(false)
      end,
    },
  })
  return function() end
end

-- Opens the window on parent, showing the step with that number, its top left at position, { x, y }. deps:
--
-- saved                          src/settings/settings
-- picks                          what src/options/setup holds as picked
-- fits()                         whether the whole HUD is on the screen
-- sampling()                     whether the HUD shows the sample fight
-- closed()                       run as Not now or the X closes the window
-- go(step)                       opens another step
-- pickTemplate(template), pickProfile(id), pickScale(percent), pickLook(id, own), pickText(field, value),
-- useProfile(), save(move)       run by the controls
--
-- Returns the functions below with the popupwindow's position.
function setupwindow.open(parent, step, position, deps)
  local show, close, popup
  local function release()
    if close ~= nil then
      close()
    end
  end
  local title = "Set up RuneUI, " .. step .. " of " .. #STEPS
  local win = popupwindow.create(parent, title, setupwindow.W, setupwindow.H, function()
    release()
    deps.closed()
  end, { position = position })
  controls.gameButton(win.content, "Not now", PAD, BUTTON_Y, 120, BUTTON_H, win.close)
  show, close, popup = STEPS[step](win.content, deps)
  show()

  return {
    show = show,
    position = win.position,
    -- Closes the colour popup, or the window when it is not open.
    escape = function()
      if popup ~= nil and popup.isOpen() then
        popup.close()
      else
        win.close()
      end
    end,
    -- Frees the window without running closed.
    destroy = function()
      release()
      win.destroy()
    end,
  }
end

return setupwindow

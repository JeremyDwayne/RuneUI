-- The settings rows the Cooldown manager, Bars and Party pages share, and the form of them that edits a
-- src/showrules rule: a dropdown for when it shows, a check box for each combat style and a dropdown for the hands the
-- weapon takes.
local controls = require("src/controls")
local draw = require("src/draw")
local form = require("src/form")
local showrules = require("src/showrules")
local styling = require("src/style")

local ruleform = {}

local CHECK = 20
-- The space between a row's edge and its label or control.
ruleform.PAD = 14
local PAD = ruleform.PAD
ruleform.DROPDOWN_W = 150
local DROPDOWN_H = 28
-- The rows a form takes.
ruleform.ROWS = #showrules.STYLES + 2

-- One settings row, h tall on parent, shaded by its number i. Returns its label.
function ruleform.row(parent, i, x, y, w, h, label)
  draw.rect(parent, i % 2 == 1 and draw.WINDOW.row or draw.WINDOW.rowAlt, x, y, w, h)
  local t = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x + PAD, y, w - 2 * PAD, h)
  draw.set(t, "content", label)
  return t
end

-- A dropdown at the right end of the row w by h at x, y, boxW wide, ruleform.DROPDOWN_W when nil, over choices, { id,
-- label }. Returns { show(id), list }: show
-- marks id chosen, and list is the game List. A dropdown opens over the parts built before it, so build the one lowest
-- on the page first.
function ruleform.dropdown(parent, x, y, w, h, choices, onPick, boxW)
  local entries = {}
  for i, choice in ipairs(choices) do
    entries[i] = { id = choice.id, name = choice.label }
  end
  boxW = boxW or ruleform.DROPDOWN_W
  local left, top = x + w - PAD - boxW, y + (h - DROPDOWN_H) // 2
  local dropdown = controls.dropdown(parent, left, top, boxW, DROPDOWN_H, onPick)
  local shown = nil
  return {
    list = dropdown.list,
    show = function(id)
      if id ~= shown then
        shown = id
        dropdown.show(entries, id)
      end
    end,
  }
end

-- A check box at the right end of the row w by h at x, y; see controls.check.
function ruleform.check(parent, x, y, w, h, onToggle)
  return controls.check(parent, x + w - PAD - CHECK, y + (h - CHECK) // 2, CHECK, onToggle)
end

-- A colour setting's box at the right end of the row w by h at x, y on a page: a swatch and the colour's name. A click
-- opens popup, the page's src/colourpicker, on setting. Returns { show(), edge }: show draws the setting's value, with
-- a white edge while the popup is open on it, and edge is the box that takes the click.
function ruleform.swatch(parent, x, y, w, h, popup, setting)
  local W, boxW = draw.WINDOW, ruleform.DROPDOWN_W
  local left, top = x + w - PAD - boxW, y + (h - DROPDOWN_H) // 2
  local edge = draw.hitArea(draw.rect(parent, W.bronze, left, top, boxW, DROPDOWN_H))
  draw.rect(parent, W.border, left + 1, top + 1, boxW - 2, DROPDOWN_H - 2)
  draw.rect(parent, W.text, left + 8, top + 6, 46, DROPDOWN_H - 12)
  local fill = draw.rect(parent, W.border, left + 9, top + 7, 44, DROPDOWN_H - 14)
  local name = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, left + 62, top, boxW - 66, DROPDOWN_H)
  local function show()
    local value = setting.get()
    local choice = type(value) == "string" and styling.find(setting.choices, value)
    draw.set(fill, "rgb", setting.rgbOf(value))
    draw.set(name, "content", choice and choice.label or styling.formatHex(value))
    draw.set(edge, "rgb", popup.shows(setting) and W.ring or W.bronze)
  end
  draw.on(edge, "ONCLICK", function()
    popup.openBeside(left + boxW, top, top + DROPDOWN_H, setting)
    show()
  end)
  return { show = show, edge = edge }
end

-- The showrules.SHOWS a setting beside a tick box offers, whose box stands for Never.
ruleform.SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    ruleform.SHOWS[#ruleform.SHOWS + 1] = show
  end
end

-- The src/form rows that edit a src/showrules rule, get() giving it and set(rule) saving one: a dropdown reading title
-- over shows, the showrules.SHOWS it offers, a check box for each combat style and a dropdown for the hands.
function ruleform.rows(title, shows, get, set)
  local field = form.fields(function(name)
    return get()[name]
  end, function(name, value)
    set(showrules.with(get(), name, value))
  end)
  local rows = { field("dropdown", title, "show", { choices = shows }) }
  for _, style in ipairs(showrules.STYLES) do
    rows[#rows + 1] = field("check", showrules.STYLE_LABELS[style], nil, {
      get = function()
        return showrules.hasStyle(get(), style)
      end,
      set = function(ticked)
        set(showrules.withStyle(get(), style, ticked))
      end,
    })
  end
  rows[#rows + 1] = field("dropdown", "Hands", "hands", { choices = showrules.HANDS })
  return rows
end

-- The form's rows, each w by h from x, y on parent. shows: the showrules.SHOWS the first row offers. onChange(rule)
-- takes each rule the player makes. Returns { show(rule) }.
function ruleform.create(parent, x, y, w, h, title, shows, onChange)
  local rule = nil
  local function rowY(i)
    return y + (i - 1) * h
  end
  ruleform.row(parent, 1, x, rowY(1), w, h, title)
  local checks = {}
  for i, style in ipairs(showrules.STYLES) do
    ruleform.row(parent, i + 1, x, rowY(i + 1), w, h, showrules.STYLE_LABELS[style])
    checks[style] = ruleform.check(parent, x, rowY(i + 1), w, h, function(ticked)
      onChange(showrules.withStyle(rule, style, ticked))
    end)
  end
  ruleform.row(parent, ruleform.ROWS, x, rowY(ruleform.ROWS), w, h, "Hands")
  local hands = ruleform.dropdown(parent, x, rowY(ruleform.ROWS), w, h, showrules.HANDS, function(id)
    onChange(showrules.with(rule, "hands", id))
  end)
  local show = ruleform.dropdown(parent, x, rowY(1), w, h, shows, function(id)
    onChange(showrules.with(rule, "show", id))
  end)
  return {
    show = function(shown)
      rule = shown
      show.show(rule.show)
      hands.show(rule.hands)
      for style, check in pairs(checks) do
        check.show(showrules.hasStyle(rule, style))
      end
    end,
  }
end

return ruleform

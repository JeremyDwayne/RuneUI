-- The rows that edit a src/showrules rule, shared by the Cooldown manager and Bars pages: a dropdown for when it
-- shows, a check box for each combat style and a dropdown for the hands the weapon takes.
local controls = require("src/controls")
local draw = require("src/draw")
local showrules = require("src/showrules")

local ruleform = {}

local CHECK = 20
local PAD = 14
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

-- A dropdown at the right end of the row w by h at x, y, over choices, { id, label }. Returns { show(id) }, which
-- marks id chosen. A dropdown opens over the parts built before it, so build the one lowest on the page first.
function ruleform.dropdown(parent, x, y, w, h, choices, onPick)
  local entries = {}
  for i, choice in ipairs(choices) do
    entries[i] = { id = choice.id, name = choice.label }
  end
  local left, top = x + w - PAD - ruleform.DROPDOWN_W, y + (h - DROPDOWN_H) // 2
  local dropdown = controls.dropdown(parent, left, top, ruleform.DROPDOWN_W, DROPDOWN_H, onPick)
  local shown = nil
  return {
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

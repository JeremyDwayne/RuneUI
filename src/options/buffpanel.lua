-- The Buffs page's panel right of the icons, which edits the icon chosen: the group it is in, Keep up for an upkeep
-- buff, the weapons it shows with and its bar colour. A custom group's icon sets only its bar colour. It shows a hint
-- while no icon is chosen.
local bufftabs = require("src/options/bufftabs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local showrules = require("src/track/showrules")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")

local buffpanel = {}

local COLOURS = draw.WINDOW
local FONTS = draw.FONTS
buffpanel.W = 268
local W = buffpanel.W
-- Where it starts down the content, and its padding.
local TOP = 8
local PAD = 14
local INNER_W = W - 2 * PAD
local ICON = 44
local OPTION_H = 28
local CHECK = 20
local CHECK_ROW = 30
-- Its height while it shows its hint, and for a custom group's icon.
local HINT_H = 88
local HINT = "Click an icon to choose its row and the weapons it shows with."
local CUSTOM_HINT = "Click an icon to set its bar colour."
-- The characters of an icon's description it has room for.
local INFO_CHARS = 100
-- Where each part starts, under its heading.
local ROW_Y = 136
local KEEP_Y = ROW_Y + OPTION_H + 10
local STYLES_Y = KEEP_Y + 60
local CHECKS_Y = STYLES_Y + OPTION_H + 10
local HANDS_Y = CHECKS_Y + #showrules.STYLES * CHECK_ROW + 32
local BAR_Y = HANDS_Y + OPTION_H + 36
local FORM_H = BAR_Y + OPTION_H + 4 + PAD
local CUSTOM_H = ROW_Y + OPTION_H + 4 + PAD

local function text(parent, font, x, y, w, h)
  return draw.windowText(parent, font, ui.AlignMode.TOPLEFT, x, y, w, h)
end

local function heading(parent, y, label)
  draw.set(text(parent, FONTS.body, PAD, y - 26, INNER_W, 22), "content", label)
end

-- The icon chosen, its name and its description on parent. Returns show(icon, info).
local function header(parent)
  draw.rect(parent, COLOURS.border, PAD, 12, ICON, ICON)
  draw.rect(parent, tileicon.BACKGROUND, PAD + 1, 13, ICON - 2, ICON - 2)
  local picture = draw.new(ui.Sprite, parent)
  draw.pos(picture, PAD + 1, 13)
  draw.size(picture, ICON - 2, ICON - 2)
  local nameX = PAD + ICON + 12
  local name = text(parent, FONTS.body, nameX, 12, W - nameX - 8, ICON)
  draw.set(name, "rgb", COLOURS.accent)
  local about = text(parent, FONTS.small, PAD, 64, INNER_W, 42)
  draw.set(about, "rgb", COLOURS.mutedText)
  return function(icon, info)
    draw.set(picture, "hidden", icon == nil)
    if icon ~= nil then
      draw.icon(picture, icon)
    end
    draw.set(name, "content", info.name or "Unknown effect")
    draw.set(about, "content", info.info and util.cut(util.firstLine(info.info), INFO_CHARS) or "")
  end
end

-- What a buff row's or a debuff tab's icon sets, on layer. Returns show(t), t the icon's src/options/bufficons tile.
local function rules(layer, tab, popup, barColour)
  local saved, scroll = tab.saved, tab.scroll
  -- The tile shown and its src/track/showrules rule.
  local shown, rule = nil, nil
  local function saveRule(changed)
    saved.setAuraRule(bufftabs.kindOf(shown.def), shown.sprite, changed)
    tab.changed()
  end

  -- A button that counts a click only where it shows. pane is a layer top down this one, this one when nil.
  local function option(label, x, y, w, onClick, pane, top)
    local o = controls.option(pane or layer, label, x, y - (top or 0), w, OPTION_H, function(_, cy)
      if scroll.inView(TOP + y + cy) then
        onClick()
      end
    end)
    scroll.wheel(o.bg)
    return o
  end
  -- A tick box with label at y. Returns it and its label.
  local function check(label, y, onTick)
    local c = controls.check(layer, PAD, y, CHECK, onTick)
    scroll.wheel(c.check)
    local name = text(layer, FONTS.body, PAD + CHECK_ROW, y - 1, INNER_W - CHECK_ROW, 22)
    draw.set(name, "content", label)
    return c, name
  end

  heading(layer, ROW_Y, "Row")
  -- One button for each group of a tab, on a layer for each way the tabs name theirs.
  local rows = {}
  for id, labels in pairs({ buff = { "Combat", "Upkeep", "Hidden" }, debuff = { "Tracked", "Not tracked" } }) do
    local pane = draw.new(ui.Layer, layer)
    draw.pos(pane, 0, ROW_Y - 4)
    draw.size(pane, W, OPTION_H + 8)
    local x = PAD
    rows[id] = { pane = pane }
    for i, label in ipairs(labels) do
      local w = #label * 8 + 18
      rows[id][i] = option(label, x, ROW_Y, w, function()
        if tab.def.groups[i] ~= shown.def then
          tab.icons.append(shown, i)
        end
      end, pane, ROW_Y - 4)
      x = x + w + 4
    end
  end
  local keep, keepLabel = check("Keep a tile while missing", KEEP_Y, function(ticked)
    saved.setKeepUp(shown.sprite, ticked)
    tab.changed()
  end)

  heading(layer, STYLES_Y, "Show while wielding")
  local anyStyle = option("Any weapon", PAD, STYLES_Y, 114, function()
    saveRule(showrules.with(rule, "styles", nil))
  end)
  -- Starts on the style worn, since ticking every style is the same as any weapon.
  local onlyThese = option("Only these", PAD + 118, STYLES_Y, 114, function()
    if rule.styles == nil then
      saveRule(showrules.with(rule, "styles", { [tab.tracker.style() or showrules.STYLES[1]] = true }))
    end
  end)
  local styles = {}
  for i, name in ipairs(showrules.STYLES) do
    styles[name] = check(showrules.STYLE_LABELS[name], CHECKS_Y + (i - 1) * CHECK_ROW, function(ticked)
      saveRule(showrules.withStyle(rule, name, ticked))
    end)
  end

  heading(layer, HANDS_Y, "Hands")
  local hands = {}
  local handsX = PAD
  for i, choice in ipairs(showrules.HANDS) do
    local w = #choice.label * 8 + 16
    hands[i] = option(choice.label, handsX, HANDS_Y, w, function()
      saveRule(showrules.with(rule, "hands", choice.id))
    end)
    handsX = handsX + w + 4
  end

  heading(layer, BAR_Y, "Bar colour")
  local colour = form.swatch(layer, PAD, BAR_Y + 2, popup, barColour)
  scroll.wheel(colour.edge)

  return function(t)
    shown, rule = t, saved.auraRule(bufftabs.kindOf(t.def), t.sprite)
    local kind = t.def.kind == "buff" and "buff" or "debuff"
    for id, options in pairs(rows) do
      draw.set(options.pane, "hidden", id ~= kind)
      for i, o in ipairs(options) do
        controls.showOption(o, id == kind and tab.def.groups[i] == t.def)
      end
    end
    draw.hideAll({ keep.check, keepLabel }, t.def.value ~= "upkeep")
    keep.show(saved.keepsUp(t.sprite))
    controls.showOption(anyStyle, rule.styles == nil)
    controls.showOption(onlyThese, rule.styles ~= nil)
    for name, c in pairs(styles) do
      c.show(showrules.hasStyle(rule, name))
    end
    for i, choice in ipairs(showrules.HANDS) do
      controls.showOption(hands[i], choice.id == rule.hands)
    end
    colour.show()
  end
end

-- The panel at x on the content of tab.scroll, tab being src/options/buffspage's tab shown. Returns show(t, bottom),
-- which shows the src/options/bufficons tile t, or the hint when nil, reaches down to the icons' end at bottom, and
-- returns where the icons and the panel end.
function buffpanel.create(tab, x)
  local scroll = tab.scroll
  local panel = draw.new(ui.Layer, scroll.content)
  draw.pos(panel, x, TOP)
  local back = draw.hitArea(draw.rect(panel, COLOURS.row, 0, 0, W, 0))
  scroll.wheel(back)
  local line = draw.rect(panel, COLOURS.line, 0, 0, 1, 0)
  local hint = text(panel, FONTS.body, PAD, 14, INNER_W, 60)
  local function pane(parent)
    local layer = draw.new(ui.Layer, parent)
    draw.size(layer, W, FORM_H)
    return layer
  end
  local chosen = pane(panel)
  local showHeader = header(chosen)
  local popup = scroll.popupIn({ x = x, y = TOP })
  local rulesPane, customPane = pane(chosen), pane(chosen)
  local barColour = tab.barColourOf(function()
    return tab.state.icon
  end)
  local showRules = rules(rulesPane, tab, popup, barColour)
  heading(customPane, ROW_Y, "Bar colour")
  local customColour = form.swatch(customPane, PAD, ROW_Y + 2, popup, barColour)
  scroll.wheel(customColour.edge)

  return function(t, bottom)
    local custom = tab.def.custom == true
    draw.set(chosen, "hidden", t == nil)
    draw.set(hint, "hidden", t ~= nil)
    draw.set(hint, "content", custom and CUSTOM_HINT or HINT)
    draw.set(rulesPane, "hidden", custom)
    draw.set(customPane, "hidden", not custom)
    local h = math.max(bottom - TOP, t == nil and HINT_H or custom and CUSTOM_H or FORM_H)
    draw.size(panel, W, h)
    draw.size(back, W, h)
    draw.size(line, 1, h)
    if t ~= nil then
      showHeader(tab.icon(t.sprite), tab.info(t.sprite))
      local show = custom and customColour.show or showRules
      show(t)
    end
    return TOP + h
  end
end

return buffpanel

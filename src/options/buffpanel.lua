-- The Buffs page's panel right of the icons, which edits the icon chosen: the row it is in, Keep up for an upkeep
-- buff or one in a custom group, the weapons it shows with, its bar colour, its icon's background and border, how it
-- says it is missing or running out, and the name it shows. It shows a hint while no icon is chosen.
local buffpreview = require("src/options/buffpreview")
local bufftabs = require("src/options/bufftabs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local namefield = require("src/options/namefield")
local showrules = require("src/track/showrules")
local tilelook = require("src/options/tilelook")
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
-- Where the chosen icon's preview sits, and its name beside it.
local PREVIEW_X, PREVIEW_Y = 6, 2
local NAME_X = PREVIEW_X + buffpreview.SIDE + 6
local OPTION_H = 28
local CHECK = 20
local CHECK_ROW = 30
-- Its height while it shows its hint.
local HINT_H = 88
local HINT = "Click an icon to choose its row and the weapons it shows with."
-- The characters of an icon's description it has room for.
local INFO_CHARS = 100
-- The name an icon shows, under its description, and its field's width.
local NAMED_Y = 108
local FIELD_W = 180
-- Where each part starts, under its heading.
local ROW_Y = NAMED_Y + namefield.H + 38
local KEEP_Y = ROW_Y + OPTION_H + 10
local STYLES_Y = KEEP_Y + 60
local CHECKS_Y = STYLES_Y + OPTION_H + 10
local HANDS_Y = CHECKS_Y + #showrules.STYLES * CHECK_ROW + 32
local COLOURS_Y = HANDS_Y + OPTION_H + 14
local COLOUR_ROW = 34

local function text(parent, font, x, y, w, h)
  return draw.windowText(parent, font, ui.AlignMode.TOPLEFT, x, y, w, h)
end

-- A heading over the part at y, reading label when given. Returns its text.
local function heading(parent, y, label)
  local c = text(parent, FONTS.body, PAD, y - 26, INNER_W, 22)
  draw.set(c, "content", label or "")
  return c
end

-- The icon chosen, its name and its description on parent. Returns show(t), t its src/options/bufficons tile.
local function header(parent, tab)
  local showPreview = buffpreview.create(parent, PREVIEW_X, PREVIEW_Y, tab)
  local name = text(parent, FONTS.body, NAME_X, PREVIEW_Y, W - NAME_X - 8, buffpreview.SIDE)
  draw.set(name, "rgb", COLOURS.accent)
  local about = text(parent, FONTS.small, PAD, 64, INNER_W, 42)
  draw.set(about, "rgb", COLOURS.mutedText)
  return function(t)
    local info = tab.info(t.sprite)
    showPreview(t, (bufftabs.kindOf(t.def, t.sprite)))
    draw.set(name, "content", info.name or "Unknown effect")
    draw.set(about, "content", info.info and util.cut(util.firstLine(info.info), INFO_CHARS) or "")
  end
end

-- What an icon sets, on layer. Returns show(t), t the icon's src/options/bufficons tile, and where the settings end.
local function rules(layer, tab, popup)
  local saved, scroll = tab.saved, tab.scroll
  -- The tile shown, the kind and key its settings save under and its src/track/showrules rule.
  local shown, kind, key, rule = nil, nil, nil, nil
  local function saveRule(changed)
    saved.setAuraRule(kind, key, changed)
    tab.changed()
  end
  -- Every icon the game can show the buff or debuff under.
  local function sprites()
    return type(key) == "string" and tab.tracker.buffSprites(key) or { key }
  end
  -- Moves the icon to the ith group of its tab. A custom group's stays in it as its buff changes rows.
  local function pickRow(i)
    if shown.def.kind ~= "custom" then
      if tab.def.groups[i] ~= shown.def then
        tab.icons.append(shown, i)
      end
      return
    end
    for _, sprite in ipairs(sprites()) do
      bufftabs.assign(saved, bufftabs.BY_KIND[kind].groups[i], sprite)
    end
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

  local rowHeading = heading(layer, ROW_Y)
  -- One button for each group of a tab, on a layer for each way the tabs name theirs.
  local rows = {}
  for id, labels in pairs({ buffs = { "Combat", "Upkeep", "Hidden" }, debuff = { "Tracked", "Not tracked" } }) do
    local pane = draw.new(ui.Layer, layer)
    draw.pos(pane, 0, ROW_Y - 4)
    draw.size(pane, W, OPTION_H + 8)
    local x = PAD
    rows[id] = { pane = pane }
    for i, label in ipairs(labels) do
      local w = #label * 8 + 18
      rows[id][i] = option(label, x, ROW_Y, w, function()
        pickRow(i)
      end, pane, ROW_Y - 4)
      x = x + w + 4
    end
  end
  local keep, keepLabel = check("Keep a tile while missing", KEEP_Y, function(ticked)
    saved.setKeepUp(key, ticked)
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

  local barColour = tab.barColourOf(function()
    return tab.state.icon
  end)
  barColour.kind, barColour.label = "colour", "Bar colour"
  -- What src/options/tilelook reads and saves of the icon, whose row's is above(entry, def, field).
  local function iconSource(above)
    return {
      follow = { id = "row", label = "Same as row" },
      get = function(field)
        local art = saved.auraIcon(shown.sprite)
        return art and art[field]
      end,
      above = function(field)
        return above(shown.sprite, shown.def, field)
      end,
      set = function(field, value, unsaved)
        if saved.setAuraIcon(shown.sprite, field, value, unsaved) then
          tab.changed()
        end
      end,
    }
  end
  local view = { wheel = scroll.wheel }
  local colours = form.create(layer, { x = 0, y = COLOURS_Y, w = W, rowH = COLOUR_ROW }, popup, {
    barColour,
    tilelook.rows(iconSource(tab.rowLook)),
  }, view)
  local alertsY = COLOURS_Y + colours.h + 32
  heading(layer, alertsY, tilelook.ALERTS.label)
  local marks = form.create(layer, { x = 0, y = alertsY, w = W, rowH = COLOUR_ROW }, popup, {
    tilelook.alerts(iconSource(tab.rowAlert)),
  }, view)
  draw.set(text(layer, FONTS.body, PAD, NAMED_Y, INNER_W - FIELD_W, namefield.H), "content", "Name")
  local named = namefield.create(layer, W - PAD - FIELD_W, NAMED_Y, FIELD_W, {
    key = function()
      return shown.sprite
    end,
    get = function()
      local art = saved.auraIcon(shown.sprite)
      return art and art.text
    end,
    set = function(content)
      if saved.setAuraIcon(shown.sprite, "text", content) then
        tab.changed()
      end
    end,
    label = function()
      return tab.label(shown, "Name"), tab.rowLabel(tab.rowOf(shown), "Name")
    end,
    turnOn = function(own)
      if own then
        tab.setLabel(shown, "Name", "on", true)
      else
        saved.setAuraIconLabel(shown.sprite, "Name", nil)
      end
      tab.changed()
    end,
    named = function()
      return tab.info(shown.sprite).name or ""
    end,
  })
  scroll.wheel(named.field)
  scroll.edge({
    y = TOP + NAMED_Y,
    h = namefield.H,
    clip = function(clipped)
      draw.set(named.field, "hidden", clipped)
    end,
  })

  return function(t)
    shown, kind, key = t, bufftabs.kindOf(t.def, t.sprite)
    rule = saved.auraRule(kind, key)
    local custom, home = t.def.kind == "custom", bufftabs.BY_KIND[kind]
    draw.set(rowHeading, "content", custom and "Row in " .. home.label or "Row")
    local row = bufftabs.rowOf(saved, kind, sprites())
    for id, options in pairs(rows) do
      local used = (id == "buffs") == (kind == "buffs")
      draw.set(options.pane, "hidden", not used)
      for i, o in ipairs(options) do
        controls.showOption(o, used and home.groups[i].value == row)
      end
    end
    draw.hideAll({ keep.check, keepLabel }, kind ~= "buffs" or not custom and t.def.value ~= "upkeep")
    keep.show(saved.keepsUp(key))
    controls.showOption(anyStyle, rule.styles == nil)
    controls.showOption(onlyThese, rule.styles ~= nil)
    for name, c in pairs(styles) do
      c.show(showrules.hasStyle(rule, name))
    end
    for i, choice in ipairs(showrules.HANDS) do
      controls.showOption(hands[i], choice.id == rule.hands)
    end
    colours.show()
    marks.show()
    named.show()
  end,
    alertsY + marks.h + PAD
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
  local hint = text(panel, FONTS.body, PAD, 14, INNER_W, 60)
  draw.set(hint, "content", HINT)
  local chosen = draw.new(ui.Layer, panel)
  local showHeader = header(chosen, tab)
  local showRules, formH = rules(chosen, tab, scroll.popupIn({ x = x, y = TOP }))
  draw.size(chosen, W, formH)
  -- Over the rows the colours are on.
  local line = draw.rect(panel, COLOURS.line, 0, 0, 1, 0)

  return function(t, bottom)
    draw.set(chosen, "hidden", t == nil)
    draw.set(hint, "hidden", t ~= nil)
    local h = math.max(bottom - TOP, t == nil and HINT_H or formH)
    draw.size(panel, W, h)
    draw.size(back, W, h)
    draw.size(line, 1, h)
    if t ~= nil then
      showHeader(t)
      showRules(t)
    end
    return TOP + h
  end
end

return buffpanel

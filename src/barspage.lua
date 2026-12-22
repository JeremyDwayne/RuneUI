-- The options window's Bars page: the list of resource bars under a heading for each combat style that folds, each
-- with a tick box that turns it on or off, beside a preview of those that show with the chosen bar and two tabs for
-- it: Settings, with its look, its place in the stack bars group, when it shows and when its colour changes, and
-- Labels, with the table of its labels, for a bar that has any.
local bardefs = require("src/bardefs")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local frames = require("src/frames")
local labeltable = require("src/labeltable")
local ruleform = require("src/ruleform")
local savedbars = require("src/savedbars")
local showrules = require("src/showrules")
local style = require("src/style")
local util = require("src/util")

local barspage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_W = 190
local LIST_Y = 8
local LIST_ROW = 44
local LIST_CHECK = 20
local LIST_HEAD = 28
-- The most characters of a bar's name its list row shows, the most that fit before the row's tick box.
local TITLE_CHARS = 19
local DETAIL_X = LIST_W + 14
local PREVIEW_Y = 10
local PREVIEW_H = 140
local PREVIEW_FILL = 0x3c4a40
local PREVIEW_GAP = 3
-- The white ring round the chosen bar in the preview: its distance from the bar and its thickness.
local RING_GAP = 2
local RING = 2
local BUTTON_H = 28
local TABS_Y = PREVIEW_Y + PREVIEW_H + 8
local TAB_W = 140
local TABS = { { id = "settings", label = "Settings" }, { id = "labels", label = "Labels" } }
local HEAD_Y = TABS_Y + BUTTON_H + 8
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 34
local COLUMN_GAP = 14
local PAD = 14

-- What a bar's width can come from, by its match setting. Adrenaline has no Match adrenaline.
local MATCHES = {
  { id = false, label = "Own width" },
  { id = true, label = "Match adrenaline" },
  { id = "parent", label = "Match anchored parent" },
}
local MATCH_W = 190

-- The shows a resource bar offers: its tick box stands for Never.
local SHOWS = {}
for _, show in ipairs(showrules.SHOWS) do
  if show.id ~= "never" then
    SHOWS[#SHOWS + 1] = show
  end
end

-- style.BAR_COLOURS with Default reading as the colour it stands for, in place of a fixed one of that name.
local function coloursFrom(label)
  local choices = { { id = "default", label = label } }
  for _, choice in ipairs(style.BAR_COLOURS) do
    if choice.id ~= "default" and choice.label ~= label then
      choices[#choices + 1] = choice
    end
  end
  return choices
end
-- Each colour setting's choices, and what Default means when it is not the bar's own colour. Full cast colour's
-- Default is the Style page's next hit highlight.
local COLOUR_FIELDS = {
  colour = { choices = style.BAR_COLOURS },
  goldColour = { choices = coloursFrom("Next hit") },
  changeColour = { choices = coloursFrom("White"), rgb = bardefs.CHANGED },
  timerColour = { choices = coloursFrom("Gold"), rgb = bardefs.GOLD },
  cooldownColour = { choices = style.BAR_COLOURS, rgb = bardefs.COOLDOWN },
}

-- What the preview draws: adrenaline at 82%, 3 souls, 8 necrosis, 3 Death Spark, 2 Soul Reave, 2 Bloodlust, 6
-- Primordial Ice, 5 bow stacks, 18 Essence Corruption, 7 Deathspore stacks, 7 s of Icy Precision, a familiar short of
-- full, 1.1 s of a global cooldown gone and a channel two ticks from its end.
local SAMPLE = {
  adrenaline = 820,
  lantern = true,
  spenders = {
    COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 3,
    COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 8,
    COMBATV2_BUFF_NECRO_RASIAL_ARMGUARD_T95_PASSIVE_STACKS = 3,
    COMBATV2_BUFF_NECRO_DEVOURER_ARMGUARD_T95_PASSIVE_STACKS = 2,
    COMBATV2_BUFF_PRIMORDIAL_ICE_STACKS = 6,
    COMBATV2_BUFF_MAGIC_DEVOURER_T95_PASSIVE_STACKS = 18,
    COMBATV2_BUFF_MELEE_BLOODLUST_STACKS = 2,
    COMBATV2_BUFF_PERFECT_EQUILIBRIUM_STACKS = 5,
  },
  familiar = { life = 73, lifeMax = 100, points = 24 },
  wearing = { bow = true, sparks = true, reave = true, ice = true, corruption = true },
  ammo = {
    ammoStacks = { key = "ammoStacks", count = 7, max = 12, gold = 0, name = "Spore" },
    wenStacks = { key = "wenStacks", count = 8, max = 10, gold = 0, timer = "buff", text = "Icy 7s" },
  },
}
local SAMPLE_GLOBAL = { left = 0.7, length = 1.8 }
local SAMPLE_CAST = {
  start = 1,
  name = "Finger of Death",
  icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_FINGER_OF_DEATH,
  style = "necromancy",
  duration = 3.6,
  ticksLeft = 2,
  hits = { 0, 1.2, 2.4 },
}

-- The line under a bar's name in the list, own being the rule it starts with, which its heading already says.
local function note(def, bar, own)
  if not bar.on then
    return "Off"
  end
  local stacks = def.kind == "stacks"
  if stacks and showrules.same(bar.rule, own) then
    return def.needs or "Always"
  end
  return showrules.summary(bar.rule) or stacks and "Any style" or def.needs or "Always"
end

-- page: the options window's page layer, width by height. deps: { saved = src/settings, tracker = src/cooldowns
-- tracker, view = src/view, widthOf(name) = the width a bar draws at on the HUD, refresh() redrawing the HUD, edit()
-- entering edit mode }. Returns { open, closePopups, popupOpen, follow, cancel, destroy }: open redraws the page from
-- settings with the style in hand unfolded, follow runs every frame to move a held press on the colour popup, cancel
-- ends one, and destroy frees what the popup holds outside the page. The chosen bar's settings build the first time a
-- bar of its kind is chosen.
function barspage.create(page, width, height, deps)
  local saved = deps.saved
  local detailW = width - DETAIL_X - 14
  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  local selected = "resource"
  local redraw, popup

  local function chosen()
    return saved.bars()[selected]
  end

  -- Redraws the HUD, which works out each bar's width, then the page.
  local function changed()
    deps.refresh()
    redraw()
  end

  -- Saves one of the chosen bar's settings.
  local function setting(field)
    return function(value)
      saved.setBar(selected, field, value)
      changed()
    end
  end

  -- Bars ------------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  -- The style in hand as the page last opened, whose bars it lists first, the style whose bars are unfolded, one at a
  -- time so the list always fits, and whether the bars of every style are.
  local hand, unfolded, everyOpen = nil, nil, true
  -- The bars listed: every bar but an untilWorn one whose item has not been worn. sections holds their rows by combat
  -- style, those that build no style's stacks under "every", each { rows, group, arrow, title }.
  local isListed, listRows, sections = {}, {}, {}

  local function fold(key)
    popup.close()
    if key == "every" then
      everyOpen = not everyOpen
    elseif unfolded == key then
      unfolded = nil
    else
      unfolded = key
      selected = sections[key].rows[1].def.name
    end
    redraw()
  end

  local function addSection(key)
    local group = draw.group()
    local hit = group.add(hitArea(rect(page, COLOURS.rowAlt, 0, 0, LIST_W, LIST_HEAD - 2)), 0, 0)
    on(hit, "ONCLICK", function()
      fold(key)
    end)
    sections[key] = {
      rows = {},
      group = group,
      arrow = group.add(text(page, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 16, LIST_HEAD - 2), 8, 0),
      title = group.add(text(page, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, LIST_W - 40, LIST_HEAD - 2), 28, 0),
    }
  end

  local function addRow(def)
    local group = draw.group()
    local r = {
      def = def,
      own = bardefs.defaults(def.name).rule,
      group = group,
      hit = group.add(hitArea(rect(page, COLOURS.panel, 0, 0, LIST_W, LIST_ROW)), 0, 0),
      title = group.add(text(page, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, LIST_W - 52, 20), 12, 5),
      note = group.add(text(page, FONTS.small, ui.AlignMode.TOPLEFT, 0, 0, LIST_W - 52, 14), 12, 24),
    }
    set(r.title, "content", util.cut(def.label, TITLE_CHARS))
    on(r.hit, "ONCLICK", function()
      popup.close()
      selected = def.name
      redraw()
    end)
    r.check = controls.check(page, 0, 0, LIST_CHECK, function(ticked)
      saved.setBar(def.name, "on", ticked)
      changed()
    end)
    group.add(r.check.check, LIST_W - 12 - LIST_CHECK, (LIST_ROW - LIST_CHECK) // 2)
    return r
  end

  for _, def in ipairs(bardefs.BARS) do
    if not def.untilWorn or saved.seenBars()[def.name] then
      local key = def.style or "every"
      if sections[key] == nil then
        addSection(key)
      end
      local r = addRow(def)
      listRows[#listRows + 1] = r
      table.insert(sections[key].rows, r)
      isListed[def.name] = true
    end
  end

  -- Lays the list out: the bars of every style, the style in hand's, then the others', folded ones as their heading.
  local function showList()
    local y = LIST_Y
    local function showSection(key, label, open)
      local section = sections[key]
      if section == nil then
        return
      end
      set(section.arrow, "content", open and "v" or ">")
      set(section.title, "content", label)
      section.group.place(0, y)
      y = y + LIST_HEAD
      for _, r in ipairs(section.rows) do
        r.group.set("hidden", not open)
        if open then
          r.group.place(0, y)
          y = y + LIST_ROW
        end
      end
    end
    showSection("every", "Every style", everyOpen)
    if hand ~= nil then
      showSection(hand, showrules.STYLE_LABELS[hand] .. ", in hand", unfolded == hand)
    end
    for _, combat in ipairs(showrules.STYLES) do
      if combat ~= hand and sections[combat] ~= nil then
        local count = #sections[combat].rows
        local label = ("%s, %d %s"):format(showrules.STYLE_LABELS[combat], count, count == 1 and "bar" or "bars")
        showSection(combat, label, unfolded == combat)
      end
    end
  end

  -- Preview ---------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stageW, stageH = detailW - 2, PREVIEW_H - 2
  local stage = draw.new(ui.Layer, page)
  draw.pos(stage, DETAIL_X + 1, PREVIEW_Y + 1)
  draw.size(stage, stageW, stageH)
  rect(stage, PREVIEW_FILL, 0, 0, stageW, stageH)
  local preview = deps.view.resourceBars(stage)
  preview.globalbar.setGlobal(0, SAMPLE_GLOBAL.length, SAMPLE_GLOBAL.length)
  preview.castbar.update(SAMPLE_CAST)
  local ring = {}
  for i = 1, 4 do
    ring[i] = rect(stage, COLOURS.ring, 0, 0, RING, RING)
  end

  local function placeRing(x, y, w, h)
    local out = RING_GAP + RING
    x, y, w, h = x - out, y - out, w + 2 * out, h + 2 * out
    for i, box in ipairs({
      { x, y, w, RING },
      { x, y + h - RING, w, RING },
      { x, y, RING, h },
      { x + w - RING, y, RING, h },
    }) do
      draw.pos(ring[i], box[1], box[2])
      draw.size(ring[i], box[3], box[4])
    end
  end

  -- Every bar as the HUD stacks them, the stack bars in their group's order.
  local function inOrder()
    local out, stacks = {}, 0
    for i, def in ipairs(bardefs.BARS) do
      if def.kind == "stacks" then
        stacks = stacks + 1
        def = bardefs.BY_NAME[saved.stackOrder()[stacks]]
      end
      out[i] = def
    end
    return out
  end

  -- Stacks the chosen bar and the listed bars that are on with it, those that show with its combat style or, for a bar
  -- of every style, the one in hand, in the middle of the preview. A stack too tall for it scrolls to the chosen bar.
  local function showPreview()
    local bars, order = saved.bars(), inOrder()
    local combat = bardefs.BY_NAME[selected].style or hand
    local models = frames.resources(SAMPLE, saved.markers())
    deps.view.setLook(preview, style.look(saved.appearance(), deps.tracker.style(), bars))
    for name, element in pairs(preview) do
      element.fit(deps.widthOf(name))
    end
    local tall = -PREVIEW_GAP
    local chosenY = 0
    for _, def in ipairs(order) do
      local element, bar = preview[def.name], bars[def.name]
      local with = bar.on and (combat == nil and def.style == nil or showrules.hasStyle(bar.rule, combat))
      if isListed[def.name] and (with or def.name == selected) then
        element.show(models[def.name])
        if def.name == selected then
          chosenY = tall + PREVIEW_GAP
        end
        tall = tall + PREVIEW_GAP + element.bounds.h
      else
        element.conceal(false)
      end
    end
    preview.globalbar.step(SAMPLE_GLOBAL.length - SAMPLE_GLOBAL.left)
    local y = (stageH - tall) // 2
    if tall > stageH - 12 then
      y = math.max(stageH - 6 - tall, math.min(6, stageH // 2 - chosenY))
    end
    for _, def in ipairs(order) do
      local element = preview[def.name]
      local b = element.bounds
      if b.h > 0 then
        local x = (stageW - b.w) // 2
        draw.pos(element.layer, x, y)
        if def.name == selected then
          placeRing(x, y, b.w, b.h)
        end
        y = y + b.h + PREVIEW_GAP
      end
    end
  end

  -- Settings --------------------------------------------------------------------------------------------

  -- The src/colourpicker setting for one of the chosen bar's colours.
  local function colourSetting(field)
    return {
      choices = COLOUR_FIELDS[field].choices,
      rgbOf = function(value)
        local default = COLOUR_FIELDS[field].rgb or bardefs.BY_NAME[selected].rgb
        if field == "goldColour" then
          default = style.highlightRgb(saved.appearance(), "nextColour")
        end
        return style.colourRgb(value, default, style.STYLE_COLOURS[deps.tracker.style()] or default)
      end,
      value = function()
        return chosen()[field]
      end,
      preview = function(value)
        saved.previewBar(selected, field, value)
        changed()
      end,
      commit = function(value)
        if type(value) == "number" then
          saved.addRecentColour(value)
        end
        setting(field)(value)
      end,
      recent = saved.recentColours,
    }
  end

  -- The settings of every bar of def's kind on a layer of their own. Returns { layer, show(bar) }.
  local function buildPane(def)
    local kind = def.kind
    local layer = draw.new(ui.Layer, page)
    draw.size(layer, width, height)
    local shows = {}
    -- The left column's dropdowns, built last from the lowest up, so each opens over what is under it.
    local dropdowns = {}
    local count = 0

    local function heading(label, x, y)
      set(text(layer, FONTS.body, ui.AlignMode.TOPLEFT, x, y, columnW, HEAD_H), "content", label)
    end

    local function leftRow(label)
      count = count + 1
      local y = ROWS_Y + (count - 1) * ROW_H
      ruleform.row(layer, count, DETAIL_X, y, columnW, ROW_H, label)
      return y
    end

    local function stepperAt(x, y, limits, save)
      local left = x + columnW - PAD - controls.STEPPER_W
      return controls.stepper(layer, left, y + (ROW_H - BUTTON_H) // 2, limits.min, limits.max, 1, save)
    end

    -- A stepper row for field that follows something else while followed(bar), showing value(bar), and stops following
    -- it when stepped.
    local function followingStepper(label, field, limits, followed, value, unfollow)
      local stepper = stepperAt(DETAIL_X, leftRow(label), limits, function(n)
        unfollow()
        setting(field)(n)
      end)
      shows[#shows + 1] = function(bar)
        stepper.show(value(bar))
        stepper.fade(followed(bar))
      end
    end

    local function dropdownRow(label, choices, value, save, boxW)
      local y = leftRow(label)
      dropdowns[#dropdowns + 1] = function()
        local dropdown = ruleform.dropdown(layer, DETAIL_X, y, columnW, ROW_H, choices, save, boxW)
        shows[#shows + 1] = function(bar)
          dropdown.show(value(bar))
        end
      end
    end

    local function fieldRow(label, field, choices)
      dropdownRow(label, choices, function(bar)
        return bar[field]
      end, setting(field))
    end

    local function colourAt(x, y, field)
      shows[#shows + 1] = ruleform.swatch(layer, x, y, columnW, ROW_H, popup, colourSetting(field)).show
    end

    local function never()
      return false
    end

    heading("Look", DETAIL_X, HEAD_Y)
    local matches = def.name == "resource" and { MATCHES[1], MATCHES[3] } or MATCHES
    dropdownRow("Width from", matches, function(bar)
      return bar.match
    end, setting("match"), MATCH_W)
    followingStepper("Width", "width", bardefs.WIDTH, function(bar)
      return bar.match ~= false
    end, function()
      return deps.widthOf(selected)
    end, function()
      saved.setBar(selected, "match", false)
    end)
    followingStepper("Height", "height", bardefs.HEIGHTS[kind], never, function(bar)
      return bar.height
    end, never)
    if kind == "stacks" then
      fieldRow("Shape", "shape", bardefs.SHAPES)
    end
    colourAt(DETAIL_X, leftRow(def.ammo and "Stacks colour" or "Colour"), "colour")
    if kind == "stacks" then
      colourAt(DETAIL_X, leftRow(def.ammo and "Full stacks colour" or "Full cast colour"), "goldColour")
      if def.ammo then
        colourAt(DETAIL_X, leftRow("Buff timer colour"), "timerColour")
      end
      if def.cooldown then
        colourAt(DETAIL_X, leftRow("Cooldown colour"), "cooldownColour")
      end
    elseif kind ~= "global" then
      fieldRow("Shading", "texture", savedbars.TEXTURES)
    end
    if kind == "cast" then
      fieldRow("Font", "font", style.OWN_FONTS)
    end
    if def.name == "resource" then
      for _, marker in ipairs({ { "threshold", "Threshold marker" }, { "ultimate", "Ultimate marker" } }) do
        local stepper = stepperAt(DETAIL_X, leftRow(marker[2]), { min = 0, max = 100 }, function(n)
          saved.setMarker(marker[1], n)
          changed()
        end)
        shows[#shows + 1] = function()
          stepper.show(saved.markers()[marker[1]])
        end
      end
    end
    local bottom = ROWS_Y + count * ROW_H
    -- The rows for the group, and on a layer of its own for a bar that has it, for keeping the bar.
    local keepRow = nil
    if kind == "stacks" then
      -- The longest list of colours leaves no room for a heading.
      if not def.cooldown then
        heading("Group and weapon", DETAIL_X, bottom + 4)
        bottom = bottom + 4 + HEAD_H
      end
      ruleform.row(layer, 1, DETAIL_X, bottom, columnW, ROW_H, "In the stack bars group")
      local grouped = ruleform.check(layer, DETAIL_X, bottom, columnW, ROW_H, function(ticked)
        saved.setStackAlone(selected, not ticked)
        changed()
      end)
      shows[#shows + 1] = function()
        grouped.show(not saved.stackAlone(selected))
      end
      bottom = bottom + ROW_H
      keepRow = draw.new(ui.Layer, layer)
      draw.pos(keepRow, DETAIL_X, bottom)
      draw.size(keepRow, columnW, ROW_H)
      ruleform.row(keepRow, 2, 0, 0, columnW, ROW_H, "Keep after swapping weapon")
      local keep = ruleform.check(keepRow, 0, 0, columnW, ROW_H, setting("keep"))
      shows[#shows + 1] = function(bar)
        keep.show(bar.keep == true)
      end
    end
    for i = #dropdowns, 1, -1 do
      dropdowns[i]()
    end
    local move = controls.button(layer, "Move in edit mode", DETAIL_X, 0, 150, BUTTON_H, "dark", deps.edit)
    local reset = controls.button(layer, "Reset this bar", DETAIL_X + 160, 0, 120, BUTTON_H, "dark", function()
      popup.close()
      saved.resetBar(selected)
      if selected == "resource" then
        saved.resetMarkers()
      end
      changed()
    end)
    shows[#shows + 1] = function(bar)
      local under = bottom
      if keepRow ~= nil then
        set(keepRow, "hidden", bar.keep == nil)
        under = bar.keep ~= nil and bottom + ROW_H or bottom
      end
      local y = math.min(under + 10, height - BUTTON_H - 4)
      move.group.place(DETAIL_X, y)
      reset.group.place(DETAIL_X + 160, y)
    end

    heading("When to show", rightX, HEAD_Y)
    local y = ROWS_Y + ruleform.ROWS * ROW_H
    if kind == "stacks" then
      ruleform.row(layer, ruleform.ROWS + 1, rightX, y, columnW, ROW_H, "Hide at 0 stacks")
      local check = ruleform.check(layer, rightX, y, columnW, ROW_H, setting("hideEmpty"))
      shows[#shows + 1] = function(bar)
        check.show(bar.hideEmpty)
      end
      y = y + ROW_H
    end
    if kind == "stacks" or kind == "fill" then
      heading("Change colour", rightX, y + 4)
      local top = y + 4 + HEAD_H
      for i, label in ipairs({ "When", kind == "stacks" and "Stacks" or "Percent", "Colour" }) do
        ruleform.row(layer, i, rightX, top + (i - 1) * ROW_H, columnW, ROW_H, label)
      end
      colourAt(rightX, top + 2 * ROW_H, "changeColour")
      -- A bar holding fewer stacks than another of its kind keeps its own most, as src/savedbars saves it.
      local limits = { min = 0, max = kind == "stacks" and bardefs.BY_NAME.necrosis.max or 100 }
      local at = stepperAt(rightX, top + ROW_H, limits, setting("changeAt"))
      local when = ruleform.dropdown(layer, rightX, top, columnW, ROW_H, bardefs.CHANGES, setting("changeWhen"))
      shows[#shows + 1] = function(bar)
        when.show(bar.changeWhen)
        at.show(bar.changeAt)
        at.fade(bar.changeWhen == "off")
      end
    end
    local rule = ruleform.create(layer, rightX, ROWS_Y, columnW, ROW_H, "Show", SHOWS, setting("rule"))
    return {
      layer = layer,
      show = function(bar)
        for _, show in ipairs(shows) do
          show(bar)
        end
        rule.show(bar.rule)
      end,
    }
  end

  -- The panes built, by what their bars share: adrenaline has one of its own for its markers, and
  -- each ammo's stacks for the colours of its timers.
  local panes = {}
  local function paneFor(def)
    local key = (def.name == "resource" or def.ammo) and def.name or def.kind
    if panes[key] == nil then
      panes[key] = buildPane(def)
    end
    return panes[key]
  end

  -- Tabs and labels ---------------------------------------------------------------------------------------

  -- Each tab's button draws its frame on a canvas of its own, so Labels can hide for a bar with none.
  local tab = "settings"
  local tabButtons = {}
  for i, t in ipairs(TABS) do
    tabButtons[i] = controls.option(page, t.label, DETAIL_X + (i - 1) * (TAB_W + 6), TABS_Y, TAB_W, BUTTON_H, function()
      popup.close()
      tab = t.id
      redraw()
    end)
    tabButtons[i].id = t.id
  end

  -- The table of a kind of bar's labels with its Reset labels button, on a layer of its own. Returns { layer, show }.
  local function buildLabels(kind)
    local layer = draw.new(ui.Layer, page)
    draw.size(layer, width, height)
    local labelTable = labeltable.create(layer, DETAIL_X, HEAD_Y, detailW, bardefs.LABELS[kind], {
      popup = popup,
      value = function(labelID)
        return chosen().labels[labelID]
      end,
      set = function(labelID, field, value, unsaved)
        if saved.setBarLabel(selected, labelID, field, value, unsaved) then
          changed()
        end
      end,
      points = function()
        return style.ROLES[bardefs.BY_NAME[selected].role] + saved.appearance().textStep
      end,
      hudRgb = function()
        return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    controls.button(layer, "Reset labels", DETAIL_X, HEAD_Y + labelTable.h + 12, 130, BUTTON_H, "dark", function()
      popup.close()
      saved.resetBarLabels(selected)
      changed()
    end)
    return { layer = layer, show = labelTable.show }
  end

  -- The label tables built, by the kind of bar they serve.
  local labelPanes = {}

  popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })

  function redraw()
    showList()
    for _, r in ipairs(listRows) do
      local bar = saved.bars()[r.def.name]
      local picked = r.def.name == selected
      set(r.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
      set(r.note, "content", note(r.def, bar, r.own))
      r.check.show(bar.on)
      for _, label in ipairs({ r.title, r.note }) do
        set(label, "rgb", picked and COLOURS.accentText or COLOURS.text)
        set(label, "isShadowed", not picked)
      end
    end
    showPreview()
    local def = bardefs.BY_NAME[selected]
    local hasLabels = #bardefs.LABELS[def.kind] > 0
    if not hasLabels then
      tab = "settings"
    end
    local labelsTab = tabButtons[2]
    draw.hideAll({ labelsTab.bg, labelsTab.label, labelsTab.canvas }, not hasLabels)
    for _, t in ipairs(tabButtons) do
      controls.showOption(t, t.id == tab)
    end
    local pane = tab == "settings" and paneFor(def) or nil
    if tab == "labels" and labelPanes[def.kind] == nil then
      labelPanes[def.kind] = buildLabels(def.kind)
    end
    local labelPane = tab == "labels" and labelPanes[def.kind] or nil
    for _, other in pairs(panes) do
      set(other.layer, "hidden", other ~= pane)
    end
    for _, other in pairs(labelPanes) do
      set(other.layer, "hidden", other ~= labelPane)
    end
    if pane ~= nil then
      pane.show(chosen())
    else
      labelPane.show()
    end
    popup.redraw()
  end

  return {
    open = function()
      local combat = deps.tracker.style()
      if combat ~= hand then
        hand, unfolded = combat, combat
      end
      redraw()
    end,
    closePopups = popup.close,
    popupOpen = popup.isOpen,
    follow = popup.follow,
    cancel = popup.cancel,
    destroy = popup.destroy,
  }
end

return barspage

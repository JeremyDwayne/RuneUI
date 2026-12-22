-- The options window's Bars page: the list of resource bars under a heading for each combat style that folds, each
-- with a tick box that turns it on or off, beside a preview of those that show with the chosen bar and two tabs for
-- it: Settings, with its look, its place in the stack bars group, when it shows and when its colour changes, and
-- Labels, with the table of its labels, for a bar that has any.
local bardefs = require("src/bardefs")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local form = require("src/form")
local frames = require("src/frames")
local labeltable = require("src/labeltable")
local ruleform = require("src/ruleform")
local savedbars = require("src/savedbars")
local showrules = require("src/showrules")
local style = require("src/style")
local tabs = require("src/tabs")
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
local ROW_H = 34

-- What a bar's width can come from, by its match setting. Adrenaline has no Match adrenaline.
local MATCHES = {
  { id = false, label = "Own width" },
  { id = true, label = "Match adrenaline" },
  { id = "parent", label = "Match anchored parent" },
}
local MATCH_W = 190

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

  -- Makes form rows for the chosen bar's settings.
  local field = form.fields(function(name)
    return chosen()[name]
  end, function(name, value, unsaved)
    local save = unsaved and saved.previewBar or saved.setBar
    save(selected, name, value)
    changed()
  end)

  -- A row for one of the chosen bar's colours, a COLOUR_FIELDS name.
  local function colour(label, name)
    return field("colour", label, name, {
      choices = COLOUR_FIELDS[name].choices,
      rgbOf = function(value)
        local default = COLOUR_FIELDS[name].rgb or bardefs.BY_NAME[selected].rgb
        if name == "goldColour" then
          default = style.highlightRgb(saved.appearance(), "nextColour")
        end
        return style.colourRgb(value, default, style.STYLE_COLOURS[deps.tracker.style()] or default)
      end,
    })
  end

  local function marker(label, name)
    return {
      kind = "stepper",
      label = label,
      limits = { min = 0, max = 100 },
      get = function()
        return saved.markers()[name]
      end,
      set = function(n)
        saved.setMarker(name, n)
        changed()
      end,
    }
  end

  -- The bar's look, then for a stack bar whether it stacks in the group.
  local function leftRows(def)
    local kind, stacks = def.kind, def.kind == "stacks"
    local ammo, cooldown = def.ammo == true, def.cooldown == true
    return {
      { kind = "heading", label = "Look" },
      field("dropdown", "Width from", "match", {
        choices = def.name == "resource" and { MATCHES[1], MATCHES[3] } or MATCHES,
        boxW = MATCH_W,
      }),
      field("stepper", "Width", "width", {
        limits = bardefs.WIDTH,
        get = function()
          return deps.widthOf(selected)
        end,
        set = function(n)
          saved.setBar(selected, "match", false)
          saved.setBar(selected, "width", n)
          changed()
        end,
        faded = function()
          return chosen().match ~= false
        end,
      }),
      field("stepper", "Height", "height", { limits = bardefs.HEIGHTS[kind] }),
      stacks and field("dropdown", "Shape", "shape", { choices = bardefs.SHAPES }),
      colour(ammo and "Stacks colour" or "Colour", "colour"),
      stacks and colour(ammo and "Full stacks colour" or "Full cast colour", "goldColour"),
      ammo and colour("Buff timer colour", "timerColour"),
      cooldown and colour("Cooldown colour", "cooldownColour"),
      not stacks and kind ~= "global" and field("dropdown", "Shading", "texture", { choices = savedbars.TEXTURES }),
      kind == "cast" and field("dropdown", "Font", "font", { choices = style.OWN_FONTS }),
      def.name == "resource" and {
        marker("Threshold marker", "threshold"),
        marker("Ultimate marker", "ultimate"),
      },
      -- The longest list of colours leaves no room for a heading.
      stacks and not cooldown and { kind = "heading", label = "Group and weapon" },
      stacks and {
        kind = "check",
        label = "In the stack bars group",
        get = function()
          return not saved.stackAlone(selected)
        end,
        set = function(ticked)
          saved.setStackAlone(selected, not ticked)
          changed()
        end,
      },
    }
  end

  -- When the bar shows, then for a bar that can when its colour changes.
  local function rightRows(def)
    local stacks = def.kind == "stacks"
    local rule = field(nil, nil, "rule")
    return {
      { kind = "heading", label = "When to show" },
      ruleform.rows("Show", ruleform.SHOWS, rule.get, rule.set),
      stacks and field("check", "Hide at 0 stacks", "hideEmpty"),
      (stacks or def.kind == "fill") and {
        { kind = "heading", label = "Change colour" },
        field("dropdown", "When", "changeWhen", { choices = bardefs.CHANGES }),
        field("stepper", stacks and "Stacks" or "Percent", "changeAt", {
          -- A bar holding fewer stacks than another of its kind keeps its own most, as src/savedbars saves it.
          limits = { min = 0, max = stacks and bardefs.BY_NAME.necrosis.max or 100 },
          faded = function()
            return chosen().changeWhen == "off"
          end,
        }),
        colour("Colour", "changeColour"),
      },
    }
  end

  -- Fills layer with the settings every bar of the chosen one's kind has. Returns their redraw.
  local function buildSettings(layer)
    local def = bardefs.BY_NAME[selected]
    local box = { x = DETAIL_X, y = HEAD_Y, w = detailW, rowH = ROW_H }
    -- The row for keeping the bar, under the left column on a layer of its own that shows for a bar with the setting.
    local keepRow = draw.new(ui.Layer, layer)
    local columns = form.columns(layer, box, popup, leftRows(def), rightRows(def))
    local bottom = HEAD_Y + columns.left.h
    draw.pos(keepRow, DETAIL_X, bottom)
    draw.size(keepRow, form.columnW(detailW), ROW_H)
    local keep = form.create(keepRow, { x = 0, y = -ROW_H, w = form.columnW(detailW), rowH = ROW_H }, popup, {
      { kind = "skip", count = 1 },
      field("check", "Keep after swapping weapon", "keep"),
    })
    local move = controls.button(layer, "Move in edit mode", DETAIL_X, 0, 150, BUTTON_H, "dark", deps.edit)
    local reset = controls.button(layer, "Reset this bar", DETAIL_X + 160, 0, 120, BUTTON_H, "dark", function()
      popup.close()
      saved.resetBar(selected)
      if selected == "resource" then
        saved.resetMarkers()
      end
      changed()
    end)
    return function()
      columns.show()
      local keeps = chosen().keep ~= nil
      set(keepRow, "hidden", not keeps)
      if keeps then
        keep.show()
      end
      local y = math.min(bottom + (keeps and ROW_H or 0) + 10, height - BUTTON_H - 4)
      move.group.place(DETAIL_X, y)
      reset.group.place(DETAIL_X + 160, y)
    end
  end

  -- Fills layer with the table of the chosen kind of bar's labels. Returns its redraw.
  local function buildLabels(layer)
    return labeltable.create(layer, DETAIL_X, HEAD_Y, detailW, bardefs.LABELS[bardefs.BY_NAME[selected].kind], {
      popup = popup,
      saved = saved,
      changed = changed,
      get = function(labelID)
        return chosen().labels[labelID]
      end,
      set = function(...)
        return saved.setBarLabel(selected, ...)
      end,
      points = function(_, step)
        return style.ROLES[bardefs.BY_NAME[selected].role] + step
      end,
      reset = function()
        saved.resetBarLabels(selected)
      end,
    }).show
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  local showLayer = tabs.stack(page, width, height)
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

  -- Draws the tab in front. Bars of a kind share their layers, but for adrenaline, which has its markers, and each
  -- ammo's stacks, which have the colours of their timers.
  local function showTab()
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
    if tab == "labels" then
      showLayer("labels " .. def.kind, buildLabels)
    else
      showLayer((def.name == "resource" or def.ammo) and def.name or def.kind, buildSettings)
    end
  end

  popup = colourpicker.create(page, width, height, saved, function()
    redraw()
  end)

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
    showTab()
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

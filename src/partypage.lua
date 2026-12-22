-- The options window's Party page: the switch for the party frames and the sidebar, and the list of group
-- sizes beside the chosen one's preview and three tabs: Settings, with its cell size, fill, growth, colour and text,
-- Labels, with the table of its cells' labels, and Tags, with where a member's tags sit. Labels and Tags are built on
-- their first visit.
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local labeltable = require("src/labeltable")
local party = require("src/party")
local ruleform = require("src/ruleform")
local savedparty = require("src/savedparty")
local style = require("src/style")
local tagstab = require("src/tagstab")

local partypage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_W = 190
local LIST_Y = 48
local LIST_ROW = 44
local PAD = 14
local DETAIL_X = LIST_W + PAD
local PREVIEW_Y = 10
local PREVIEW_H = 158
local PREVIEW_FILL = 0x3c4a40
-- The least space kept left of and over the preview's cells.
local PREVIEW_EDGE = 6
local BUTTON_H = 28
local TABS_Y = PREVIEW_Y + PREVIEW_H + 8
local TAB_W = 140
local TABS = {
  { id = "settings", label = "Settings" },
  { id = "labels", label = "Labels" },
  { id = "tags", label = "Tags" },
}
local HEAD_Y = TABS_Y + BUTTON_H + 8
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 34
local COLUMN_GAP = 14
local ROWS = 7
-- The group sizes each tier covers, as the list says them, and how many members its preview has.
local SIZES = { duo = "2 players", party = "3 to 5 players", large = "6 to 7 players", raid = "8 or more players" }
local SAMPLE_SIZES = { duo = 2, party = 5, large = 7, raid = 8 }
-- The ways a grid fills, and the directions it grows in with the growY and growX of each.
local FILLS = { { id = "rows", label = "Rows" }, { id = "columns", label = "Columns" } }
local GROWS = {
  { id = "downright", label = "Down and right", growY = "down", growX = "right" },
  { id = "downleft", label = "Down and left", growY = "down", growX = "left" },
  { id = "upright", label = "Up and right", growY = "up", growX = "right" },
  { id = "upleft", label = "Up and left", growY = "up", growX = "left" },
}
-- The tier setting the fourth Cells row steps, by how the grid fills, and its label.
local LINES = { rows = { "columns", "Max per row" }, columns = { "rows", "Max per column" } }

-- The player, and the preview's group in the window's order: a leader tagged as the base tank and more, the player, a
-- member low on lifepoints with three tags, and one out of view with none among them.
local OWN = { name = "Mirelle", lifepoints = 9372, max = 13200 }
local MEMBERS = {
  {
    name = "Oakhelm",
    lifepoints = "12042/12042",
    rank = id.Sprite.RS3_ICON_GROUPING_SYSTEM_RANK_0,
    tags = { party.BASE_TANK, "Bomb" },
  },
  { name = OWN.name, lifepoints = "9372/13200", tags = { "TL5" } },
  { name = "Brunt", lifepoints = "2890/12000", tags = { "NT", "CPR", "PT" } },
  { name = "Tamsin", lifepoints = "10560/12000", far = true },
  { name = "Corvale", lifepoints = "7410/13200", tags = { "DPS" } },
  { name = "Ysolde", lifepoints = "11200/12500" },
  { name = "Hask", lifepoints = "6100/12000" },
  { name = "Corwin", lifepoints = "9900/9900" },
}
-- The preview's cells show no tooltip.
local function nothing() end
local NO_TOOLTIP = {
  show = nothing,
  hide = nothing,
  hover = function()
    return { add = nothing }
  end,
}

-- A src/party tracker holding the first count MEMBERS.
local function sampleGroup(count)
  local tracker = party.tracker()
  tracker.read({ open = true, title = MEMBERS[1].name .. "'s group", rows = { table.unpack(MEMBERS, 1, count) } })
  for i = 1, count do
    local member = MEMBERS[i]
    tracker.near(member.name, not member.far)
    for _, tag in ipairs(member.tags or {}) do
      tracker.toggleTag(member.name, tag)
    end
  end
  return tracker
end

-- page: the options window's page layer, width by height. deps: { saved = src/settings, tracker = src/cooldowns
-- tracker, view = src/view, refresh() redrawing the HUD }. Returns { open, closePopups, popupOpen, follow, cancel,
-- destroy }: open redraws the page from settings, follow runs every frame to move a held press on the colour popup,
-- cancel ends one, and destroy frees what the popup holds outside the page.
function partypage.create(page, width, height, deps)
  local saved = deps.saved
  local detailW = width - DETAIL_X - PAD
  local columnW = (detailW - COLUMN_GAP) // 2
  local rightX = DETAIL_X + columnW + COLUMN_GAP
  local selected = "party"
  -- Each setting's redraw, taking the chosen tier.
  local shows = {}
  local redraw

  local function chosen()
    return saved.partyTiers()[selected]
  end

  local function changed()
    redraw()
    deps.refresh()
  end

  -- Saves one of the chosen tier's settings.
  local function setting(field)
    return function(value)
      saved.setPartyTier(selected, field, value)
      changed()
    end
  end

  local function label(content, x, y, w, h, font, rgb)
    local t = text(page, font, ui.AlignMode.TOPLEFT, x, y, w, h)
    set(t, "content", content)
    if rgb ~= nil then
      set(t, "rgb", rgb)
    end
    return t
  end

  local popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })

  -- Group sizes ------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local sidebarCheck = controls.check(page, PAD, 14, 20, function(ticked)
    saved.setSidebar("on", ticked)
    changed()
  end)
  label("Party frames", PAD + 30, 12, LIST_W - PAD - 34, 24, FONTS.body)

  local listRows = {}
  for i, tier in ipairs(party.TIERS) do
    local y = LIST_Y + (i - 1) * LIST_ROW
    local hit = draw.hitArea(rect(page, COLOURS.panel, 0, y, LIST_W, LIST_ROW))
    draw.on(hit, "ONCLICK", function()
      popup.close()
      selected = tier.id
      redraw()
    end)
    listRows[i] = {
      id = tier.id,
      hit = hit,
      labels = {
        label(tier.label, 12, y + 5, LIST_W - 24, 20, FONTS.body),
        label(SIZES[tier.id], 12, y + 24, LIST_W - 24, 14, FONTS.small),
      },
    }
  end

  -- Preview -----------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stageW, stageH = detailW - 2, PREVIEW_H - 2
  local stage = draw.new(ui.Layer, page)
  draw.pos(stage, DETAIL_X + 1, PREVIEW_Y + 1)
  draw.size(stage, stageW, stageH)
  rect(stage, PREVIEW_FILL, 0, 0, stageW, stageH)
  local preview = deps.view.partyGrid(stage, NO_TOOLTIP)
  local groups = {}
  for id, count in pairs(SAMPLE_SIZES) do
    groups[id] = sampleGroup(count)
  end

  -- Draws the chosen tier's grid in the middle of the preview with its tags, leaving out the cells there is no room for
  -- but the first.
  local function showPreview()
    local tiers = saved.partyTiers()
    local tier = tiers[selected]
    preview.setLook(style.look(saved.appearance(), deps.tracker.style(), nil, tiers))
    local model = groups[selected].model(OWN, tiers)
    local box = party.fitCells(model, tier, stageW - 2 * PREVIEW_EDGE, stageH - 2 * PREVIEW_EDGE)
    preview.update(model)
    draw.pos(preview.layer, (stageW - box.w) // 2 - box.x, (stageH - box.h) // 2 - box.y)
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  local tab = "settings"
  local tabLayers = {}
  local tabButtons = {}
  local tabGroup = controls.optionGroup(page)
  for i, t in ipairs(TABS) do
    tabLayers[t.id] = draw.new(ui.Layer, page)
    draw.size(tabLayers[t.id], width, height)
    tabButtons[i] = controls.option(page, t.label, DETAIL_X + (i - 1) * (TAB_W + 6), TABS_Y, TAB_W, BUTTON_H, function()
      popup.close()
      tab = t.id
      redraw()
    end, tabGroup)
    tabButtons[i].id = t.id
  end
  local settingsTab = tabLayers.settings

  -- Settings ----------------------------------------------------------------------------------------------

  local function stepper(x, y, limits, save)
    local left = x + columnW - PAD - controls.STEPPER_W
    return controls.stepper(settingsTab, left, y + (ROW_H - BUTTON_H) // 2, limits[1], limits[2], 1, save)
  end

  local function rowY(i)
    return ROWS_Y + (i - 1) * ROW_H
  end

  local function cellRow(i, title)
    return ruleform.row(settingsTab, i, DETAIL_X, rowY(i), columnW, ROW_H, title)
  end

  local function textRow(i, title)
    return ruleform.row(settingsTab, i, rightX, rowY(i), columnW, ROW_H, title)
  end

  local function heading(content, x)
    set(text(settingsTab, FONTS.body, ui.AlignMode.TOPLEFT, x, HEAD_Y, columnW, HEAD_H), "content", content)
  end

  heading("Cells", DETAIL_X)
  for i, entry in ipairs({ { "w", "Width" }, { "h", "Height" } }) do
    cellRow(i, entry[2])
    local step = stepper(DETAIL_X, rowY(i), savedparty.TIER_RANGES[entry[1]], setting(entry[1]))
    shows[#shows + 1] = function(tier)
      step.show(tier[entry[1]])
    end
  end
  local lineLabel = cellRow(4, "")
  local line = stepper(DETAIL_X, rowY(4), savedparty.TIER_RANGES.columns, function(n)
    setting(LINES[chosen().fill][1])(n)
  end)
  cellRow(6, "Show my frame")
  local showSelf = ruleform.check(settingsTab, DETAIL_X, rowY(6), columnW, ROW_H, setting("showSelf"))
  cellRow(7, "Colour")
  local swatch = ruleform.swatch(settingsTab, DETAIL_X, rowY(7), columnW, ROW_H, popup, {
    choices = style.BAR_COLOURS,
    rgbOf = function(value)
      return style.partyRgb(value, deps.tracker.style())
    end,
    value = function()
      return chosen().colour
    end,
    preview = function(value)
      saved.previewPartyTier(selected, "colour", value)
      changed()
    end,
    commit = function(value)
      if type(value) == "number" then
        saved.addRecentColour(value)
      end
      setting("colour")(value)
    end,
    recent = saved.recentColours,
  })
  shows[#shows + 1] = function(tier)
    local lineOf = LINES[tier.fill]
    set(lineLabel, "content", lineOf[2])
    line.show(tier[lineOf[1]])
    showSelf.show(tier.showSelf)
    swatch.show()
  end

  heading("Text", rightX)
  local footY = rowY(ROWS + 1) + 10
  controls.button(
    settingsTab,
    "Copy colour, text and labels to every size",
    DETAIL_X,
    footY,
    310,
    BUTTON_H,
    "dark",
    function()
      popup.close()
      saved.copyPartyLook(selected)
      changed()
    end
  )
  local raidNote = label(
    "Raid cells show no number. Its label and Lifepoints apply to the cells over the game's group window.",
    rightX,
    rowY(5) + 6,
    columnW,
    32,
    FONTS.small
  )

  -- Last and the lowest first, so each dropdown opens over what is under it.
  cellRow(5, "Grow")
  local grow = ruleform.dropdown(settingsTab, DETAIL_X, rowY(5), columnW, ROW_H, GROWS, function(id)
    local picked = style.find(GROWS, id)
    saved.setPartyTier(selected, "growY", picked.growY)
    setting("growX")(picked.growX)
  end)
  cellRow(3, "Fill")
  local fill = ruleform.dropdown(settingsTab, DETAIL_X, rowY(3), columnW, ROW_H, FILLS, setting("fill"))
  shows[#shows + 1] = function(tier)
    grow.show(tier.growY .. tier.growX)
    fill.show(tier.fill)
  end
  for _, entry in ipairs({
    { 4, "Lifepoints", "lifepoints", party.LIFEPOINTS },
    { 3, "Text colour", "textColour", style.OWN_TEXT_COLOURS },
    { 2, "Text edge", "edge", style.OWN_EDGES },
    { 1, "Font", "font", style.OWN_FONTS },
  }) do
    local field = entry[3]
    textRow(entry[1], entry[2])
    local dropdown = ruleform.dropdown(settingsTab, rightX, rowY(entry[1]), columnW, ROW_H, entry[4], setting(field))
    shows[#shows + 1] = function(tier)
      dropdown.show(tier[field])
    end
  end

  -- Labels ------------------------------------------------------------------------------------------------

  local labelTable = nil

  -- Builds the Labels tab: the table of the chosen size's labels and a button that puts them back to their defaults.
  local function buildLabels()
    local layer = tabLayers.labels
    labelTable = labeltable.create(layer, DETAIL_X, HEAD_Y, detailW, party.LABELS, {
      popup = popup,
      value = function(labelID)
        return chosen().labels[labelID]
      end,
      set = function(labelID, field, value, unsaved)
        if saved.setPartyLabel(selected, labelID, field, value, unsaved) then
          changed()
        end
      end,
      points = function(labelID)
        return style.ROLES[style.partyRole(selected, labelID)] + saved.appearance().textStep
      end,
      hudRgb = function()
        local own = chosen().textColour
        return style.find(style.TEXT_COLOURS, own == "hud" and saved.appearance().textColour or own).rgb
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    controls.button(layer, "Reset labels", DETAIL_X, HEAD_Y + labelTable.h + 12, 130, BUTTON_H, "dark", function()
      popup.close()
      saved.resetPartyLabels(selected)
      changed()
    end)
  end

  local tags = nil

  function redraw()
    sidebarCheck.show(saved.sidebar().on)
    for _, row in ipairs(listRows) do
      local picked = row.id == selected
      set(row.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
      for _, t in ipairs(row.labels) do
        set(t, "rgb", picked and COLOURS.accentText or COLOURS.text)
        set(t, "isShadowed", not picked)
      end
    end
    if tab == "labels" and labelTable == nil then
      buildLabels()
    end
    if tab == "tags" and tags == nil then
      tags = tagstab.create(tabLayers.tags, DETAIL_X, HEAD_Y, columnW, COLUMN_GAP, function(field, value)
        setting(field)(value)
      end)
    end
    for _, t in ipairs(tabButtons) do
      controls.showOption(t, t.id == tab)
      set(tabLayers[t.id], "hidden", t.id ~= tab)
    end
    for _, show in ipairs(shows) do
      show(chosen())
    end
    if labelTable ~= nil then
      labelTable.show()
    end
    if tags ~= nil then
      tags.show(chosen())
    end
    set(raidNote, "hidden", selected ~= "raid")
    showPreview()
    popup.redraw()
  end

  return {
    open = redraw,
    closePopups = popup.close,
    popupOpen = popup.isOpen,
    follow = popup.follow,
    cancel = popup.cancel,
    destroy = popup.destroy,
  }
end

return partypage

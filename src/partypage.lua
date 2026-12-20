-- The options window's Party page: the switch for the party frames and the sidebar, how the party grid fills and
-- grows, and the list of group sizes beside the chosen one's preview, cell size, colour and text.
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local party = require("src/party")
local ruleform = require("src/ruleform")
local savedbars = require("src/savedbars")
local savedparty = require("src/savedparty")
local style = require("src/style")
local util = require("src/util")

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
local HEAD_Y = PREVIEW_Y + PREVIEW_H + 4
local HEAD_H = 24
local ROWS_Y = HEAD_Y + HEAD_H
local ROW_H = 34
local COLUMN_GAP = 14
local BUTTON_H = 28
local TEXT_ROWS = 7
-- The group sizes each tier covers, as the list says them, and how many members its preview has.
local SIZES = { duo = "2 players", party = "3 to 5 players", large = "6 to 7 players", raid = "8 or more players" }
local SAMPLE_SIZES = { duo = 2, party = 5, large = 7, raid = 8 }
-- The grid's choices under the list, each { field, value, label, x, y, width }, and the labels over them.
local GRID_OPTIONS = {
  { "fill", "rows", "Rows", 14, 258, 74 },
  { "fill", "columns", "Columns", 92, 258, 82 },
  { "growY", "down", "Down", 14, 310, 74 },
  { "growY", "up", "Up", 92, 310, 82 },
  { "growX", "right", "Right", 14, 338, 74 },
  { "growX", "left", "Left", 92, 338, 82 },
}
local GRID_LABELS = { { "Fill", 236 }, { "Grow", 288 } }
-- The tier setting the third Cells row steps, by how the grid fills, and its label.
local LINES = { rows = { "columns", "Max per row" }, columns = { "rows", "Max per column" } }

-- The player, and the preview's group in the window's order: a leader tagged as the base tank, the player, a member
-- low on lifepoints, one out of view and one with a long tag among them.
local OWN = { name = "Mirelle", lifepoints = 9372, max = 13200 }
local MEMBERS = {
  {
    name = "Oakhelm",
    lifepoints = "12042/12042",
    rank = id.Sprite.RS3_ICON_GROUPING_SYSTEM_RANK_0,
    tag = party.BASE_TANK,
  },
  { name = OWN.name, lifepoints = "9372/13200" },
  { name = "Brunt", lifepoints = "2890/12000", tag = "2" },
  { name = "Tamsin", lifepoints = "10560/12000", far = true },
  { name = "Corvale", lifepoints = "7410/13200", tag = "DPS" },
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
    tracker.setTag(member.name, member.tag)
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

  -- Group sizes and the grid ------------------------------------------------------------------------------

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

  for _, entry in ipairs(GRID_LABELS) do
    label(entry[1], PAD, entry[2], 80, 20, FONTS.small, COLOURS.mutedText)
  end
  local gridOptions = {}
  local optionFrames = controls.optionGroup(page)
  for i, option in ipairs(GRID_OPTIONS) do
    gridOptions[i] = controls.option(page, option[3], option[4], option[5], option[6], 22, function()
      saved.setPartyGrid(option[1], option[2])
      changed()
    end, optionFrames)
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

  -- Draws the chosen tier's grid in the middle of the preview, or from its top left when it is too big for it.
  local function showPreview()
    local tiers = saved.partyTiers()
    preview.setLook(style.look(saved.appearance(), deps.tracker.style(), nil, tiers))
    preview.update(groups[selected].model(OWN, tiers, saved.partyGrid()))
    local b = preview.bounds
    draw.pos(
      preview.layer,
      math.max(PREVIEW_EDGE, (stageW - b.w) // 2) - b.x,
      math.max(PREVIEW_EDGE, (stageH - b.h) // 2) - b.y
    )
  end

  -- Settings ----------------------------------------------------------------------------------------------

  local function stepper(x, y, limits, save)
    local left = x + columnW - PAD - controls.STEPPER_W
    return controls.stepper(page, left, y + (ROW_H - BUTTON_H) // 2, limits[1], limits[2], 1, save)
  end

  local function rowY(i)
    return ROWS_Y + (i - 1) * ROW_H
  end

  local function cellRow(i, title)
    return ruleform.row(page, i, DETAIL_X, rowY(i), columnW, ROW_H, title)
  end

  local function textRow(i, title)
    return ruleform.row(page, i, rightX, rowY(i), columnW, ROW_H, title)
  end

  label("Cells", DETAIL_X, HEAD_Y, columnW, HEAD_H, FONTS.body)
  for i, entry in ipairs({ { "w", "Width" }, { "h", "Height" } }) do
    cellRow(i, entry[2])
    local step = stepper(DETAIL_X, rowY(i), savedparty.TIER_RANGES[entry[1]], setting(entry[1]))
    shows[#shows + 1] = function(tier)
      step.show(tier[entry[1]])
    end
  end
  local lineLabel = cellRow(3, "")
  local line = stepper(DETAIL_X, rowY(3), savedparty.TIER_RANGES.columns, function(n)
    setting(LINES[saved.partyGrid().fill][1])(n)
  end)
  cellRow(4, "Show my frame")
  local showSelf = ruleform.check(page, DETAIL_X, rowY(4), columnW, ROW_H, setting("showSelf"))
  cellRow(5, "Colour")
  local swatch = ruleform.swatch(page, DETAIL_X, rowY(5), columnW, ROW_H, popup, {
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
    local lineOf = LINES[saved.partyGrid().fill]
    set(lineLabel, "content", lineOf[2])
    line.show(tier[lineOf[1]])
    showSelf.show(tier.showSelf)
    swatch.show()
  end

  label("Text", rightX, HEAD_Y, columnW, HEAD_H, FONTS.body)
  -- A text size setting in points, its own or the HUD's.
  local function points(field)
    local own = chosen()[field]
    if own ~= "hud" then
      return own
    end
    local size = style.ROLES[style.partyRole(selected, field)] + saved.appearance().textStep
    return util.whole(clamp(size, savedbars.TEXT_SIZE.min, savedbars.TEXT_SIZE.max))
  end

  -- Gives both text sizes the points they show, so stepping one leaves the other alone.
  local function ownSizes()
    local name, number = points("nameSize"), points("numberSize")
    saved.setPartyTier(selected, "nameSize", name)
    saved.setPartyTier(selected, "numberSize", number)
  end

  textRow(2, "Match HUD text size")
  local matches = ruleform.check(page, rightX, rowY(2), columnW, ROW_H, function(ticked)
    if ticked then
      saved.setPartyTier(selected, "nameSize", "hud")
      saved.setPartyTier(selected, "numberSize", "hud")
    else
      ownSizes()
    end
    changed()
  end)
  shows[#shows + 1] = function(tier)
    matches.show(tier.nameSize == "hud")
  end
  local textSize = { savedbars.TEXT_SIZE.min, savedbars.TEXT_SIZE.max }
  for i, entry in ipairs({ { "nameSize", "Name size" }, { "numberSize", "Number size" } }) do
    textRow(2 + i, entry[2])
    local step = stepper(rightX, rowY(2 + i), textSize, function(n)
      ownSizes()
      setting(entry[1])(n)
    end)
    shows[#shows + 1] = function(tier)
      step.show(points(entry[1]))
      step.fade(tier[entry[1]] == "hud")
    end
  end

  local footY = rowY(TEXT_ROWS + 1) + 10
  controls.button(page, "Copy colour and text to every size", DETAIL_X, footY, 270, BUTTON_H, "dark", function()
    popup.close()
    saved.copyPartyLook(selected)
    changed()
  end)
  local raidNote = label(
    "Raid cells show no number. Number size and Lifepoints apply to the cells over the game's group window.",
    rightX,
    footY,
    columnW,
    32,
    FONTS.small
  )

  -- Last and the lowest first, so each dropdown opens over what is under it.
  for _, entry in ipairs({
    { 7, "Lifepoints", "lifepoints", party.LIFEPOINTS },
    { 6, "Text colour", "textColour", style.OWN_TEXT_COLOURS },
    { 5, "Text edge", "edge", style.OWN_EDGES },
    { 1, "Font", "font", style.OWN_FONTS },
  }) do
    local field = entry[3]
    textRow(entry[1], entry[2])
    local dropdown = ruleform.dropdown(page, rightX, rowY(entry[1]), columnW, ROW_H, entry[4], setting(field))
    shows[#shows + 1] = function(tier)
      dropdown.show(tier[field])
    end
  end

  function redraw()
    sidebarCheck.show(saved.sidebar().on)
    local grid = saved.partyGrid()
    for i, option in ipairs(GRID_OPTIONS) do
      controls.showOption(gridOptions[i], grid[option[1]] == option[2])
    end
    for _, row in ipairs(listRows) do
      local picked = row.id == selected
      set(row.hit, "rgb", picked and COLOURS.accent or COLOURS.panel)
      for _, t in ipairs(row.labels) do
        set(t, "rgb", picked and COLOURS.accentText or COLOURS.text)
        set(t, "isShadowed", not picked)
      end
    end
    for _, show in ipairs(shows) do
      show(chosen())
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

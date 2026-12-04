-- The options window's Party page: how the party grid fills and grows, each tier's cell size, the most cells in
-- a row or column and Show my frame, with the switch for the party frames and the sidebar.
local controls = require("src/controls")
local draw = require("src/draw")
local party = require("src/party")
local savedparty = require("src/savedparty")

local partypage = {}

local set = draw.set
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local MARGIN = 16
-- A block per tier of three stepper rows and a check box. The third stepper sets the tier's columns while the
-- grid fills rows and its rows while it fills columns.
local STEP_ROW = 32
local TIER_FIELDS = { { "w", "Width" }, { "h", "Height" }, { "line", "" } }
local LINE_FIELD = { rows = "columns", columns = "rows" }
local LINE_LABEL = { rows = "Max per row", columns = "Max per col" }
-- The grid's choices on the page's first line, each { field, value, label, width }, with the gap before one
-- that starts a group and the label that sits in it.
local GRID_OPTIONS = {
  { "fill", "rows", "Rows", 50 },
  { "fill", "columns", "Columns", 68 },
  { "growY", "down", "Down", 50, gap = 52, lead = "Grow" },
  { "growY", "up", "Up", 34 },
  { "growX", "right", "Right", 50, gap = 8 },
  { "growX", "left", "Left", 42 },
}

-- page: the options window's page layer, width wide. deps: { saved = src/settings, refresh() redrawing the HUD }.
-- Returns { open, follow }: open redraws the page from settings, and follow, which the window runs each frame,
-- has nothing to move.
function partypage.create(page, width, _, deps)
  local saved = deps.saved
  local p = {}

  local function changed()
    p.open()
    deps.refresh()
  end

  local function label(content, x, y, w, h, font, rgb)
    local t = text(page, font or FONTS.body, ui.AlignMode.TOPLEFT, x, y, w, h)
    set(t, "content", content)
    if rgb ~= nil then
      set(t, "rgb", rgb)
    end
    return t
  end

  function p.follow() end

  -- Frame sizes --------------------------------------------------------------------------------------

  label("Frame sizes", MARGIN, 8, 96, 24, nil, COLOURS.accent)
  label("Fill", MARGIN + 100, 8, 30, 24, FONTS.small, COLOURS.mutedText)
  local gridOptions = {}
  local optionX = MARGIN + 130
  local optionFrames = controls.optionGroup(page)
  for i, option in ipairs(GRID_OPTIONS) do
    if option.lead ~= nil then
      label(option.lead, optionX + 14, 8, 36, 24, FONTS.small, COLOURS.mutedText)
    end
    optionX = optionX + (option.gap or 0)
    gridOptions[i] = controls.option(page, option[3], optionX, 9, option[4], 22, function()
      saved.setPartyGrid(option[1], option[2])
      changed()
    end, optionFrames)
    optionX = optionX + option[4] + 2
  end
  local sidebarCheck = controls.check(page, width - MARGIN - 116, 12, 16, function(ticked)
    saved.setSidebar("on", ticked)
    changed()
  end)
  label("Party frames", width - MARGIN - 92, 8, 92, 24)

  local blockW = (width - 2 * MARGIN - (#party.TIERS - 1) * MARGIN) // #party.TIERS
  local tierParts = {}
  for i, tier in ipairs(party.TIERS) do
    local x = MARGIN + (i - 1) * (blockW + MARGIN)
    label(tier.label, x, 34, blockW, 20)
    local parts = { steppers = {} }
    for row, field in ipairs(TIER_FIELDS) do
      local y = 56 + (row - 1) * STEP_ROW
      local name = label(field[2], x, y, 70, 28, FONTS.small, COLOURS.mutedText)
      if field[1] == "line" then
        parts.lineLabel = name
      end
      local limits = savedparty.TIER_RANGES[field[1] == "line" and "columns" or field[1]]
      parts.steppers[field[1]] = controls.stepper(page, x + 70, y, limits[1], limits[2], 1, function(n)
        saved.setPartyTier(tier.id, field[1] == "line" and LINE_FIELD[saved.partyGrid().fill] or field[1], n)
        changed()
      end)
    end
    local checkY = 56 + #TIER_FIELDS * STEP_ROW + 2
    parts.showSelf = controls.check(page, x, checkY, 16, function(ticked)
      saved.setPartyTier(tier.id, "showSelf", ticked)
      changed()
    end)
    label("Show my frame", x + 24, checkY - 4, blockW - 24, 24, FONTS.small, COLOURS.mutedText)
    tierParts[tier.id] = parts
  end

  function p.open()
    sidebarCheck.show(saved.sidebar().on)
    local grid = saved.partyGrid()
    for i, option in ipairs(GRID_OPTIONS) do
      controls.showOption(gridOptions[i], grid[option[1]] == option[2])
    end
    for id, tier in pairs(saved.partyTiers()) do
      for field, stepper in pairs(tierParts[id].steppers) do
        stepper.show(tier[field == "line" and LINE_FIELD[grid.fill] or field])
      end
      set(tierParts[id].lineLabel, "content", LINE_LABEL[grid.fill])
      tierParts[id].showSelf.show(tier.showSelf)
    end
  end

  p.open()
  return p
end

return partypage

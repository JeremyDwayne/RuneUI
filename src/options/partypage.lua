-- The options window's Party page: the switch for the party frames and the sidebar, and the list of group
-- sizes beside the chosen one's preview and three tabs: Settings, with its cell size, fill, growth, colour and text,
-- Labels, with the table of its cells' labels, and Tags, with where a member's tags sit. Labels and Tags are built on
-- their first visit.
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labeltable = require("src/options/labeltable")
local party = require("src/track/party")
local savedparty = require("src/settings/savedparty")
local sidelist = require("src/ui/sidelist")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")
local tagmap = require("src/options/tagmap")
local tagplaces = require("src/lib/tagplaces")

local partypage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_W = 190
local LIST_Y = 48
local PAD = 14
local DETAIL_X = LIST_W + PAD
local PREVIEW_Y = 10
local PREVIEW_H = 158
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
local ROW_H = 34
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
-- The tier setting that caps a line of cells, by how the grid fills, and its label.
local LINES = {
  rows = { field = "columns", label = "Max per row" },
  columns = { field = "rows", label = "Max per column" },
}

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
    return { add = nothing, clear = nothing }
  end,
}

-- A src/track/party tracker holding the first count MEMBERS.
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

-- A src/options/pageset page. deps: { saved = src/settings/settings, tracker = src/track/cooldowns tracker, view =
-- src/elements/view, refresh() redrawing the HUD }.
function partypage.create(page, width, height, deps, state)
  local saved = deps.saved
  local detailW = width - DETAIL_X - PAD
  -- The group size chosen, a src/track/party tier.
  state.tier = state.tier or "party"
  local redraw

  local function chosen()
    return saved.partyTiers()[state.tier]
  end

  local function changed()
    redraw()
    deps.refresh()
  end

  local popup = colourpicker.create(page, width, height, saved, function()
    redraw()
  end)

  -- Group sizes ------------------------------------------------------------------------------------------

  rect(page, COLOURS.line, LIST_W, 0, 1, height)
  local sidebarCheck = controls.check(page, PAD, 14, 20, function(ticked)
    saved.setSidebar("on", ticked)
    changed()
  end)
  set(text(page, FONTS.body, ui.AlignMode.TOPLEFT, PAD + 30, 12, LIST_W - PAD - 34, 24), "content", "Party frames")

  local entries = {}
  for i, tier in ipairs(party.TIERS) do
    entries[i] = sidelist.entry(page, LIST_W, 12, 12, function()
      popup.close()
      state.tier = tier.id
      redraw()
    end)
    entries[i].group.place(0, LIST_Y + (i - 1) * sidelist.ROW_H)
  end

  -- Preview -----------------------------------------------------------------------------------------------

  local stage = controls.stage(page, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H)
  local stageW, stageH = detailW - 2, PREVIEW_H - 2
  local preview = deps.view.partyGrid(stage, NO_TOOLTIP)
  local groups = {}
  for id, count in pairs(SAMPLE_SIZES) do
    groups[id] = sampleGroup(count)
  end

  -- Draws the chosen tier's grid in the middle of the preview with its tags, leaving out the cells there is no room
  -- for but the first.
  local function showPreview()
    local tiers = saved.partyTiers()
    local tier = tiers[state.tier]
    preview.setLook(style.look(saved.appearance(), deps.tracker.style(), nil, tiers))
    local model = groups[state.tier].model(OWN, tiers)
    local box = party.fitCells(model, tier, stageW - 2 * PREVIEW_EDGE, stageH - 2 * PREVIEW_EDGE)
    preview.update(model)
    draw.pos(preview.layer, (stageW - box.w) // 2 - box.x, (stageH - box.h) // 2 - box.y)
  end

  -- Tabs ------------------------------------------------------------------------------------------------

  -- Makes form rows for the chosen tier's settings.
  local tier = form.fields(function(name)
    return chosen()[name]
  end, function(name, value, unsaved)
    saved.setPartyTier(state.tier, name, value, unsaved)
    changed()
  end)

  -- The least and most a stepped setting takes.
  local function limits(field)
    local range = savedparty.TIER_RANGES[field]
    return { min = range[1], max = range[2] }
  end

  -- The setting that caps a line of cells, a LINES entry.
  local function line()
    return LINES[chosen().fill]
  end

  local box = { x = DETAIL_X, y = HEAD_Y, w = detailW, rowH = ROW_H }
  -- What fills each tab's layer.
  local BUILD = {}

  function BUILD.settings(parent)
    local raidNote
    local columns = form.columns(parent, box, popup, {
      { kind = "heading", label = "Cells" },
      tier("stepper", "Width", "w", { limits = limits("w") }),
      tier("stepper", "Height", "h", { limits = limits("h") }),
      tier("dropdown", "Fill", "fill", { choices = FILLS }),
      tier(
        "stepper",
        function()
          return line().label
        end,
        nil,
        {
          limits = limits("columns"),
          get = function()
            return chosen()[line().field]
          end,
          set = function(n)
            saved.setPartyTier(state.tier, line().field, n)
            changed()
          end,
        }
      ),
      tier("dropdown", "Grow", nil, {
        choices = GROWS,
        get = function()
          return chosen().growY .. chosen().growX
        end,
        set = function(id)
          local picked = style.find(GROWS, id)
          saved.setPartyTier(state.tier, "growY", picked.growY)
          saved.setPartyTier(state.tier, "growX", picked.growX)
          changed()
        end,
      }),
      tier("check", "Show my frame", "showSelf"),
      tier("colour", "Colour", "colour", {
        choices = style.BAR_COLOURS,
        rgbOf = function(value)
          return style.partyRgb(value, deps.tracker.style())
        end,
        health = tier(nil, nil, "healthColour"),
      }),
      {
        kind = "foot",
        build = function(y)
          local copy = "Copy colour, text and labels to every size"
          controls.askButton(parent, copy, "Click to copy", DETAIL_X, y + 10, 310, BUTTON_H, function()
            popup.close()
            saved.copyPartyLook(state.tier)
            changed()
          end)
        end,
      },
    }, {
      { kind = "heading", label = "Text" },
      tier("dropdown", "Font", "font", { choices = style.OWN_FONTS }),
      tier("dropdown", "Text edge", "edge", { choices = style.OWN_EDGES }),
      tier("dropdown", "Text colour", "textColour", { choices = style.OWN_TEXT_COLOURS }),
      tier("dropdown", "Lifepoints", "lifepoints", { choices = party.LIFEPOINTS }),
      {
        kind = "foot",
        build = function(y)
          local columnW = form.columnW(detailW)
          local x = DETAIL_X + detailW - columnW
          raidNote = text(parent, FONTS.small, ui.AlignMode.TOPLEFT, x, y + 6, columnW, 32)
          set(
            raidNote,
            "content",
            "Raid cells show no health. Its label and Lifepoints apply to the cells over the game's group window."
          )
        end,
      },
    })
    return function()
      columns.show()
      set(raidNote, "hidden", state.tier ~= "raid")
    end
  end

  function BUILD.labels(parent)
    return labeltable.create(parent, DETAIL_X, HEAD_Y, detailW, party.LABELS, {
      popup = popup,
      saved = saved,
      changed = changed,
      get = function(labelID)
        return chosen().labels[labelID]
      end,
      set = function(...)
        return saved.setPartyLabel(state.tier, ...)
      end,
      points = function(labelID, step)
        return style.ROLES[style.partyRole(state.tier, labelID)] + step
      end,
      hudRgb = function()
        local own = chosen().textColour
        return own == "hud" and labeltable.hudRgb(saved) or style.find(style.TEXT_COLOURS, own).rgb
      end,
      reset = function()
        saved.resetPartyLabels(state.tier)
      end,
    }).show
  end

  -- Where a member's tags sit, beside which way they grow, how many share a line and show, and their text size.
  function BUILD.tags(parent)
    local place = tier(nil, "Place", "tagPlace")
    local showMap = tagmap.create(parent, DETAIL_X, HEAD_Y, form.columnW(detailW), place.get, place.set)
    local columns = form.columns(parent, box, popup, {}, {
      tier("options", "Grows", "tagGrow", {
        optionW = 116,
        gap = 6,
        choices = { { id = "row" }, { id = "column" } },
        labels = function()
          return tagplaces.growLabels(chosen().tagPlace)
        end,
      }),
      tier("stepper", "Tags before a new line", "tagLine", { limits = limits("tagLine") }),
      tier("stepper", "Most shown, then +1", "tagMost", { limits = limits("tagMost") }),
      tier("stepper", "Tag text size", "tagSize", { limits = limits("tagSize") }),
    })
    return function()
      showMap()
      columns.show()
    end
  end

  local showTab = tabs.create(
    page,
    { x = DETAIL_X, y = TABS_Y, w = TAB_W },
    width,
    height,
    TABS,
    state,
    BUILD,
    function()
      popup.close()
      redraw()
    end
  )

  function redraw()
    sidebarCheck.show(saved.sidebar().on)
    for i, t in ipairs(party.TIERS) do
      entries[i].show(t.label, SIZES[t.id], t.id == state.tier)
    end
    showTab()
    showPreview()
    popup.redraw()
  end

  return {
    open = redraw,
    restyle = redraw,
    closePopups = popup.close,
    popupOpen = popup.isOpen,
    follow = popup.follow,
    destroy = popup.destroy,
  }
end

return partypage

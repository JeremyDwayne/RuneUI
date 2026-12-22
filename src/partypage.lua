-- The options window's Party page: the switch for the party frames and the sidebar, and the list of group
-- sizes beside the chosen one's preview and three tabs: Settings, with its cell size, fill, growth, colour and text,
-- Labels, with the table of its cells' labels, and Tags, with where a member's tags sit. Labels and Tags are built on
-- their first visit.
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local form = require("src/form")
local labeltable = require("src/labeltable")
local party = require("src/party")
local savedparty = require("src/savedparty")
local style = require("src/style")
local tabs = require("src/tabs")
local tagmap = require("src/tagmap")
local tagplaces = require("src/tagplaces")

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
  local selected = "party"
  local redraw

  local function chosen()
    return saved.partyTiers()[selected]
  end

  local function changed()
    redraw()
    deps.refresh()
  end

  local function label(content, x, y, w, h, font, rgb)
    local t = text(page, font, ui.AlignMode.TOPLEFT, x, y, w, h)
    set(t, "content", content)
    if rgb ~= nil then
      set(t, "rgb", rgb)
    end
    return t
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

  -- Makes form rows for the chosen tier's settings.
  local tier = form.fields(function(name)
    return chosen()[name]
  end, function(name, value, unsaved)
    local save = unsaved and saved.previewPartyTier or saved.setPartyTier
    save(selected, name, value)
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
  local raidNote = nil
  -- What fills each tab's layer.
  local BUILD = {}

  function BUILD.settings(parent)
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
            saved.setPartyTier(selected, line().field, n)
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
          saved.setPartyTier(selected, "growY", picked.growY)
          saved.setPartyTier(selected, "growX", picked.growX)
          changed()
        end,
      }),
      tier("check", "Show my frame", "showSelf"),
      tier("colour", "Colour", "colour", {
        choices = style.BAR_COLOURS,
        rgbOf = function(value)
          return style.partyRgb(value, deps.tracker.style())
        end,
      }),
    }, {
      { kind = "heading", label = "Text" },
      tier("dropdown", "Font", "font", { choices = style.OWN_FONTS }),
      tier("dropdown", "Text edge", "edge", { choices = style.OWN_EDGES }),
      tier("dropdown", "Text colour", "textColour", { choices = style.OWN_TEXT_COLOURS }),
      tier("dropdown", "Lifepoints", "lifepoints", { choices = party.LIFEPOINTS }),
    })
    local under = HEAD_Y + columns.left.h + 10
    controls.button(
      parent,
      "Copy colour, text and labels to every size",
      DETAIL_X,
      under,
      310,
      BUTTON_H,
      "dark",
      function()
        popup.close()
        saved.copyPartyLook(selected)
        changed()
      end
    )
    local columnW = form.columnW(detailW)
    raidNote = label(
      "Raid cells show no number. Its label and Lifepoints apply to the cells over the game's group window.",
      DETAIL_X + detailW - columnW,
      HEAD_Y + columns.right.h + 6,
      columnW,
      32,
      FONTS.small
    )
    return columns.show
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
        return saved.setPartyLabel(selected, ...)
      end,
      points = function(labelID, step)
        return style.ROLES[style.partyRole(selected, labelID)] + step
      end,
      hudRgb = function()
        local own = chosen().textColour
        return own == "hud" and labeltable.hudRgb(saved) or style.find(style.TEXT_COLOURS, own).rgb
      end,
      reset = function()
        saved.resetPartyLabels(selected)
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

  local tabRow = tabs.create(page, { x = DETAIL_X, y = TABS_Y, w = TAB_W }, width, height, TABS, BUILD, function()
    popup.close()
    redraw()
  end)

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
    tabRow.show()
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

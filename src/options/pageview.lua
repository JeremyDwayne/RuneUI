-- The page the options window shows: a src/options/tabstrip over the src/options/partheader, src/options/previewstage
-- and src/options/sections of the part picked, with what their lists and buttons do. A part with a body has that in
-- their place.
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local pages = require("src/options/pages")
local partcopy = require("src/options/partcopy")
local partheader = require("src/options/partheader")
local partlists = require("src/options/partlists")
local previewstage = require("src/options/previewstage")
local sections = require("src/options/sections")
local status = require("src/options/status")
local tabstrip = require("src/options/tabstrip")
local util = require("src/lib/util")

local pageview = {}

local PAD = grid.PAD
-- The space over the settings, and over what fills a page with no preview.
local GAP = 6
-- The most icons their list shows at once.
local MOST_ICONS = 12

local function nothing() end
-- In place of a preview or settings that are not there.
local NONE = { show = nothing, cancel = nothing, close = nothing, say = nothing, outdated = nothing }

-- Reserves a box on parent. Each call of what this returns puts it at x, y sized w by h, clears it and gives an empty
-- layer for it.
local function reserve(parent)
  local box, layer = draw.new(ui.Layer, parent), nil
  return function(x, y, w, h)
    draw.pos(box, x, y)
    draw.size(box, w, h)
    if layer ~= nil then
      draw.destroy(layer)
    end
    layer = draw.new(ui.Layer, box)
    draw.size(layer, w, h)
    return layer
  end
end

-- Opens the dialog that copies sections of the part shown to others like it. at is what is shown, { page, tab, part,
-- icon }, as src/options/pages describes it, icon being the key of the one whose settings show, or nil. shell is as
-- pageview.create takes it.
local function apply(at, shell)
  local part, targets = at.part, partcopy.siblings(at.page, at.part)
  shell.copying.apply(part.label, partcopy.sections(part), targets, function(sectionIDs, partIDs)
    local ticked = {}
    for _, target in ipairs(targets) do
      if partIDs[target.id] then
        ticked[#ticked + 1] = target
      end
    end
    partcopy.apply(part, ticked, sectionIDs)
  end)
end

-- Opens the dialog that puts sections of the part or icon shown back to what a new profile has.
local function reset(at, shell)
  local part, icon = at.part, at.icon
  local name = icon ~= nil and part.icons.name(icon) or part.label
  shell.copying.reset(name, partcopy.sections(part, icon), function(sectionIDs)
    partcopy.reset(at.page, at.tab, part, icon, shell.shared, sectionIDs)
  end)
end

-- The buttons at the right of the header, from the right, each { label, press }. say(words) writes on the preview.
local function buttons(at, shell, say)
  local part, icon, list = at.part, at.icon, {}
  local function add(label, press)
    list[#list + 1] = { label = label, press = press }
  end
  if icon ~= nil then
    add("Remove", function()
      part.icons.remove(icon)
    end)
  elseif part.element ~= nil then
    add("Move", function()
      -- Edit mode outlines only what is on and drawn, as a bar of the player's own is from its first icon.
      if status.off(at.page, part) then
        say("Turn it on to move it.")
      elseif shell.ctx.elements[part.element] == nil then
        say("Add an icon to move it.")
      else
        shell.ctx.edit(part.element)
      end
    end)
  end
  add("Reset", function()
    reset(at, shell)
  end)
  if icon == nil and #partcopy.siblings(at.page, part) > 0 then
    add("Apply to", function()
      apply(at, shell)
    end)
  end
  if icon == nil and part.extra ~= nil then
    list[#list + 1] = part.extra
  end
  return list
end

-- Has showing, as create takes it, name the page with that id, on the tab and part with those ids when given, from the
-- top and with the settings of the part itself.
function pageview.turn(showing, pageID, tabID, partID)
  showing.page, showing.tabs[pageID] = pageID, tabID or showing.tabs[pageID]
  showing.icon, showing.scroll = nil, nil
  if partID ~= nil then
    showing.parts[pageID .. "/" .. tabID] = partID
  end
end

-- Draws the page on content from x, y, w wide and h tall. shell:
--
-- showing          what is shown, { page, tabs, parts, icon, scroll, lit }: the page's id, the id of the tab shown by
--                  page, that of the part shown by tab, the key of the part's icon whose settings show, or nil for
--                  those of the part, how far down they are scrolled, or nil for as far as shows the row to mark, and
--                  whether previews are lit
-- byID             the pages by id, as src/options/pages gives them
-- ctx, shared      the src/options/context, and what it was made with
-- popups           the src/options/rowpopups over the window
-- dropList         the src/ui/picklist over it
-- finder, copying  the src/options/finder and copydialog over it
-- shown()          run as another page shows
--
-- Returns the functions below.
function pageview.create(content, x, y, w, h, shell)
  local showing, ctx = shell.showing, shell.ctx
  -- Where a row of settings starts and how wide a line of them is, and whether lists take the place of the tabs.
  local left, innerW, bottom = x + PAD, w - PAD - grid.RIGHT, y + h
  local folded = grid.columns(innerW) == 1
  -- What is shown, as src/options/pages describes it.
  local page, tab, part = nil, nil, nil
  -- The id or label of the row to mark, or nil.
  local marked = nil
  -- What is drawn: the header's redraw, the src/options/previewstage, and the settings or what a part has in place.
  local showHeader, stage, body = nothing, NONE, NONE
  -- What the header shows, as src/options/partheader takes it, and how far down content it and what is under it start.
  local header, headerY, stageY, settingsY = nil, 0, 0, 0
  -- What is built next, by redraw or a frame: "page" for all of it, "icon" for all but the preview, or nil.
  local rebuild = "page"
  -- What the preview says once that is built, or nil for what it says of itself.
  local refused = nil
  local v = {}

  -- Later boxes draw in front, so they are made from the bottom of the page up, for a list to open over what is under
  -- it.
  local settingsBox, stageBox, headerBox, tabsBox =
    reserve(content), reserve(content), reserve(content), reserve(content)

  -- Shows the page with that id, on the tab and part with those ids when given, marking the row whose id or label is
  -- toMark, and with the settings of the part's icon called key in place of its own when that is given. The next frame
  -- builds it, as what was clicked goes with the page shown now.
  function v.show(pageID, tabID, partID, toMark, key)
    pageview.turn(showing, pageID, tabID, partID)
    showing.icon, marked, rebuild = key, toMark, "page"
  end

  -- Shows the settings of the icon called key of the part shown, or of the part for nil.
  function v.pick(key)
    showing.icon, showing.scroll, marked, rebuild = key, nil, nil, rebuild or "icon"
  end

  -- Shows the settings as they are saved, with why on the preview, when one that was picked could not be.
  function v.refuse(why)
    refused, rebuild = why, rebuild or "icon"
  end

  -- What the buttons in the list of a tab's parts run, as src/options/partlists takes it.
  local function partActions(ofPage, ofTab)
    -- Shows a part just made, or says why it was not.
    local function made(id, why)
      if id == nil then
        stage.say(why or "")
      else
        v.show(ofPage.id, ofTab.id, id)
      end
    end
    return {
      add = function()
        if ofTab.add.find ~= nil then
          shell.finder.open(ofTab.add.find())
        else
          made(ofTab.add.run())
        end
      end,
      copy = function(one)
        made(one.duplicate())
      end,
      rename = function(one)
        ctx.name("Rename " .. one.label, one.label, one.rename.max, function(name)
          rebuild = "page"
          return one.rename.save(name)
        end)
      end,
      remove = function(one)
        local function run()
          rebuild = "page"
          one.remove.run()
        end
        if one.remove.body == nil then
          run()
          return
        end
        ctx.confirm({
          title = "Delete " .. one.label .. "?",
          body = one.remove.body,
          confirmLabel = "Delete",
          onConfirm = run,
        })
      end,
    }
  end

  -- Opens the list of the parts of the tab shown under box, { x, y, w, h } on the window.
  local function listParts(box)
    local ofPage, ofTab = page, tab
    local actions = partActions(ofPage, ofTab)
    local function entries()
      return partlists.parts(ofTab, pages.parts(ofTab), actions)
    end
    shell.dropList.open(box, entries(), {
      chosen = part.id,
      move = ofTab.move and function(id, to)
        ofTab.move(id, to)
        shell.dropList.show(entries())
      end,
      pick = function(id)
        v.show(ofPage.id, ofTab.id, id)
      end,
    })
  end

  -- box, { x, y, w, h } on what starts at top, on the window.
  local function onWindow(box, top)
    return { x = left + box.x, y = top + box.y, w = box.w, h = box.h }
  end

  local function buildHeader()
    if header == nil then
      showHeader = nothing
      return
    end
    header.icon = showing.icon
    header.buttons = buttons({ page = page, tab = tab, part = part, icon = showing.icon }, shell, stage.say)
    showHeader = partheader.create(headerBox(left, headerY, innerW, stageY - headerY), innerW, header)
  end

  -- Builds the settings, or what a part has in place of them. What a part of the other kind left goes too.
  local function buildBody()
    body.close()
    if part.body ~= nil then
      local top = headerY + GAP
      -- As wide as the page, for a scrollbar at its right.
      body = part.body(settingsBox(left, top, innerW + grid.RIGHT, bottom - top), innerW, bottom - top, ctx)
      body.show()
      return
    end
    -- A pixel further left, for the edge of a marked row.
    local layer = settingsBox(left - 1, settingsY, 1 + innerW + grid.RIGHT, bottom - settingsY)
    local popups = shell.popups.forFormAt(left - 1, settingsY)
    local rows, from = part.sections(showing.icon), { marked = marked, scroll = showing.scroll }
    local built = sections.create(layer, 1, innerW, bottom - settingsY, rows, popups, from, function(to)
      showing.scroll = to
    end)
    body = { cancel = built.cancel, close = built.close }
    function body.show()
      return built.show(part.sections(showing.icon))
    end
  end

  -- Draws the tabs, or the lists of them and of the parts of the one shown, where there is more than one of either.
  -- Returns where what goes under them starts.
  local function buildTabs(listed)
    local function turn(id)
      v.show(page.id, id)
    end
    if not folded then
      tabstrip.create(tabsBox(x, y, w, tabstrip.H), w, page.tabs, tab.id, turn)
      return y + tabstrip.H
    end
    local lists = {}
    if #page.tabs > 1 then
      local entries = {}
      for i, each in ipairs(page.tabs) do
        entries[i] = { id = each.id, label = each.label }
      end
      lists[1] = {
        name = tab.label,
        open = function(box)
          shell.dropList.open(onWindow(box, y), entries, { chosen = tab.id, pick = turn })
        end,
      }
    end
    if listed then
      lists[#lists + 1] = {
        name = part.label,
        open = function(box)
          listParts(onWindow(box, y))
        end,
      }
    end
    if #lists == 0 then
      tabsBox(left, y, 0, 0)
      return y
    end
    tabstrip.lists(tabsBox(left, y, innerW, tabstrip.H), innerW, lists)
    return y + tabstrip.H
  end

  -- Finds the page, tab and part to show, then draws the tabs and the preview.
  local function buildPage()
    page = shell.byID[showing.page]
    tab = pages.find(page.tabs, showing.tabs[page.id]) or page.tabs[1]
    local parts = pages.parts(tab)
    part = pages.find(parts, showing.parts[page.id .. "/" .. tab.id]) or parts[1]
    local listed = #parts > 1 or tab.add ~= nil
    headerY = buildTabs(listed)
    stage.close()
    stage, header = NONE, nil
    if part.body ~= nil then
      headerBox(left, headerY, 0, 0)
      stageBox(left, headerY, 0, 0)
    else
      header = {
        part = part,
        listed = listed and not folded,
        note = tab.note,
        parts = function(box)
          listParts(onWindow(box, headerY))
        end,
        icons = function(box)
          shell.dropList.open(onWindow(box, headerY), partlists.icons(part.icons), {
            chosen = showing.icon,
            most = MOST_ICONS,
            pick = v.pick,
          })
        end,
      }
      stageY = headerY + partheader.height(innerW, header)
      local stageH = previewstage.height(innerW, part)
      settingsY = stageY + stageH + GAP - sections.TOP
      stage = previewstage.create(stageBox(left, stageY, innerW, stageH), innerW, {
        ctx = ctx,
        page = page,
        part = part,
        lit = showing.lit,
        light = function(lit)
          showing.lit = lit
        end,
      })
    end
    shell.shown()
  end

  local function build()
    if rebuild == "page" then
      buildPage()
    end
    rebuild = nil
    shell.popups.close()
    shell.dropList.close()
    buildHeader()
    buildBody()
    showHeader()
    stage.show(showing.icon)
    if refused ~= nil then
      stage.say(refused)
      refused = nil
    end
  end

  -- Shows the settings as they are now. A part that has gone gives way to the first of its tab, and an icon to its
  -- part.
  function v.redraw()
    if rebuild == nil and pages.find(pages.parts(tab), part.id) == nil then
      rebuild = "page"
    elseif rebuild == nil and showing.icon ~= nil and util.indexOf(part.icons.list(), showing.icon) == nil then
      v.pick(nil)
    end
    if rebuild ~= nil then
      build()
      return
    end
    showHeader()
    stage.show(showing.icon)
    if body.show() == false then
      buildBody()
    end
  end

  -- Whether the preview would now say something else of why its part is hidden.
  function v.outdated()
    return stage.outdated()
  end

  -- Runs every frame.
  function v.frame()
    if rebuild ~= nil then
      build()
    end
  end

  -- Puts back what is held on the page, and puts away what it has over the mouse.
  function v.cancel()
    stage.cancel()
    body.cancel()
  end

  -- Frees what the page holds outside its own layers.
  function v.close()
    stage.close()
    body.close()
  end

  return v
end

return pageview

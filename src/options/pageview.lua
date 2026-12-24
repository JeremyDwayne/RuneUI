-- The page the options window shows, right of its sidebar: a src/options/tabstrip over the src/options/partheader,
-- src/options/previewstage and src/options/sections of the part picked, with what their lists and buttons do.
local draw = require("src/ui/draw")
local pages = require("src/options/pages")
local partcopy = require("src/options/partcopy")
local partheader = require("src/options/partheader")
local partlists = require("src/options/partlists")
local previewstage = require("src/options/previewstage")
local sections = require("src/options/sections")
local settingsearch = require("src/options/settingsearch")
local status = require("src/options/status")
local tabstrip = require("src/options/tabstrip")
local util = require("src/lib/util")

local pageview = {}

local PAD = 12
local HEADER_Y = tabstrip.H
local STAGE_Y = HEADER_Y + partheader.H
-- Where the settings start under a preview, and what fills a page with none.
local SECTIONS_Y, BODY_Y = STAGE_Y + previewstage.H + 6, STAGE_Y + 2
-- The most entries the lists over the preview show at once.
local MOST_PARTS, MOST_ICONS = 17, 12

local function nothing() end
-- In place of a preview or settings that are not there.
local NONE = { show = nothing, follow = nothing, cancel = nothing, close = nothing, say = nothing }

-- Reserves the box w by h at x, y on parent. Each call of what this returns clears the box and gives an empty layer
-- for it.
local function reserve(parent, x, y, w, h)
  local box, layer = draw.new(ui.Layer, parent), nil
  draw.pos(box, x, y)
  draw.size(box, w, h)
  return function()
    if layer ~= nil then
      layer:Destroy()
    end
    layer = draw.new(ui.Layer, box)
    draw.size(layer, w, h)
    return layer
  end
end

-- Draws the page on content from x, w wide and h tall. shell:
--
-- showing          what is shown, { page, tabs, parts, lit }: the page's id, the id of the tab shown by page, that of
--                  the part shown by tab, and whether previews are lit
-- groups, byID     the pages, as src/options/pages gives them
-- ctx, shared      the src/options/context, and what it was made with
-- popups           the src/options/rowpopups over the window
-- dropList         the src/ui/picklist over it
-- finder, copying, naming    the src/options/finder, copydialog and namedialog over it
-- shown()          run as another page shows
--
-- Returns the functions below.
function pageview.create(content, x, w, h, shell)
  local showing, ctx, innerW = shell.showing, shell.ctx, w - 2 * PAD
  -- What is shown, as src/options/pages describes it.
  local page, tab, part = nil, nil, nil
  -- The key of the part's icon whose settings show, or nil for those of the part.
  local icon = nil
  -- The id or label of the row to mark, or nil.
  local marked = nil
  -- What is drawn: the header's redraw, the src/options/previewstage, and the settings or what a part has in place.
  local showHeader, stage, body = nothing, NONE, NONE
  -- What the next frame builds again: "page" for all of it, "icon" for all but the preview, or nil.
  local rebuild = nil
  local v = {}

  -- Later boxes draw in front, so they are made from the bottom of the page up, for a list to open over what is under
  -- it.
  local settingsBox = reserve(content, x + PAD, SECTIONS_Y, innerW, h - SECTIONS_Y)
  local bodyBox = reserve(content, x + PAD, BODY_Y, innerW, h - BODY_Y)
  local stageBox = reserve(content, x + PAD, STAGE_Y, innerW, previewstage.H)
  local headerBox = reserve(content, x + PAD, HEADER_Y, innerW, partheader.H)
  local tabsBox = reserve(content, x, 0, w, tabstrip.H)

  -- Shows the page with that id, on the tab and part with those ids when given, marking the row whose id or label is
  -- toMark. The next frame builds it, as what was clicked goes with the page shown now.
  function v.show(pageID, tabID, partID, toMark)
    showing.page, showing.tabs[pageID] = pageID, tabID or showing.tabs[pageID]
    if partID ~= nil then
      showing.parts[pageID .. "/" .. tabID] = partID
    end
    icon, marked, rebuild = nil, toMark, "page"
  end

  -- Shows the settings of the icon called key of the part shown, or of the part for nil.
  function v.pick(key)
    icon, marked, rebuild = key, nil, rebuild or "icon"
  end

  -- What the buttons in the list of a tab's parts run, as src/options/partlists takes it.
  local function partActions(ofPage, ofTab)
    -- Shows a part just made, or says why it was not. Making a profile puts it in use, so its tab says which is chosen.
    local function made(id, why)
      if id == nil then
        stage.say(why or "")
      elseif ofTab.chosen == nil then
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
        shell.naming.open("Rename " .. one.label, one.label, one.rename.max, function(name)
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

  -- Opens the list of a tab's parts under box, { x, y, w, h } on the window, with the part whose id is chosen marked.
  local function listParts(ofPage, ofTab, chosen, box)
    local actions = partActions(ofPage, ofTab)
    local function entries()
      return partlists.parts(ofTab, pages.parts(ofTab), actions)
    end
    shell.dropList.open(box, entries(), {
      chosen = chosen,
      most = MOST_PARTS,
      fixed = ofTab.fixed,
      move = ofTab.move and function(id, to)
        ofTab.move(id, to)
        shell.dropList.show(entries())
      end,
      pick = ofTab.pick or function(id)
        v.show(ofPage.id, ofTab.id, id)
      end,
    })
  end

  -- Opens the list of profiles under box, on the window.
  function v.listProfiles(box)
    local profiles = shell.byID.profiles
    listParts(profiles, profiles.tabs[1], profiles.tabs[1].chosen(), box)
  end

  local function onWindow(box)
    return { x = x + PAD + box.x, y = HEADER_Y + box.y, w = box.w, h = box.h }
  end

  local function apply()
    local targets = partcopy.siblings(page, part)
    shell.copying.apply(part.label, sections.with(part.sections()), targets, function(sectionIDs, partIDs)
      local ticked = {}
      for _, target in ipairs(targets) do
        if partIDs[target.id] then
          ticked[#ticked + 1] = target
        end
      end
      partcopy.apply(part, ticked, sectionIDs)
    end)
  end

  local function reset()
    local name = icon ~= nil and part.icons.name(icon) or part.label
    shell.copying.reset(name, sections.with(part.sections(icon)), function(sectionIDs)
      partcopy.reset(page, tab, part, icon, shell.shared, sectionIDs)
    end)
  end

  -- The buttons at the right of the header, from the right.
  local function buttons()
    if part.sections == nil then
      return {}
    end
    local list = {}
    if icon ~= nil then
      local shown = icon
      list[#list + 1] = {
        label = "Remove",
        press = function()
          part.icons.remove(shown)
        end,
      }
    elseif part.element ~= nil then
      list[#list + 1] = {
        label = "Move",
        press = function()
          -- Edit mode outlines only what is on.
          if status.off(page, part) then
            stage.say("Turn it on to move it.")
          else
            ctx.edit(part.element)
          end
        end,
      }
    end
    list[#list + 1] = { label = "Reset", press = reset }
    if icon == nil then
      if #partcopy.siblings(page, part) > 0 then
        list[#list + 1] = { label = "Apply to", press = apply }
      end
      if part.extra ~= nil then
        list[#list + 1] = part.extra
      end
    end
    return list
  end

  local function buildHeader()
    showHeader = partheader.create(headerBox(), innerW, {
      part = part,
      icon = icon,
      listed = #pages.parts(tab) > 1 or tab.add ~= nil,
      note = tab.note,
      buttons = buttons(),
      parts = function(box)
        listParts(page, tab, part.id, onWindow(box))
      end,
      icons = function(box)
        shell.dropList.open(onWindow(box), partlists.icons(part.icons), {
          chosen = icon,
          most = MOST_ICONS,
          pick = v.pick,
        })
      end,
    })
  end

  -- Builds the settings, or what a part has in place of them. What a part of the other kind left goes too.
  local function buildBody()
    body.close()
    local settingsLayer, bodyLayer = settingsBox(), bodyBox()
    if part.sections == nil then
      body = part.body(bodyLayer, innerW, h - BODY_Y, ctx)
      body.show()
      return
    end
    local popups = shell.popups.forFormAt(x + PAD, SECTIONS_Y)
    local built = sections.create(settingsLayer, innerW, part.sections(icon), popups, marked)
    body = { follow = nothing, cancel = nothing, close = built.close }
    function body.show()
      return built.show(part.sections(icon))
    end
  end

  -- Finds the page, tab and part to show, then draws the tabs and the preview.
  local function buildPage()
    page = shell.byID[showing.page]
    tab = pages.find(page.tabs, showing.tabs[page.id]) or page.tabs[1]
    local parts = pages.parts(tab)
    part = pages.find(parts, tab.chosen and tab.chosen() or showing.parts[page.id .. "/" .. tab.id]) or parts[1]
    tabstrip.create(tabsBox(), w, page.tabs, tab.id, function(id)
      v.show(page.id, id)
    end, function()
      shell.finder.open(settingsearch.finder(shell.groups, v.show))
    end)
    stage.cancel()
    stage.close()
    stage = NONE
    local layer = stageBox()
    if part.sections ~= nil then
      stage = previewstage.create(layer, innerW, {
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
    stage.show(icon)
  end

  -- Shows the settings as they are now. A part that has gone gives way to the first of its tab, and an icon to its
  -- part.
  function v.redraw()
    if rebuild == nil and pages.find(pages.parts(tab), part.id) == nil then
      rebuild = "page"
    elseif rebuild == nil and icon ~= nil and util.indexOf(part.icons.list(), icon) == nil then
      v.pick(nil)
    end
    if rebuild ~= nil then
      build()
      return
    end
    showHeader()
    stage.show(icon)
    if body.show() == false then
      buildBody()
    end
  end

  -- Runs every frame.
  function v.follow()
    if rebuild ~= nil then
      build()
    end
    stage.follow()
    body.follow()
  end

  -- Lets go of what is held. Returns whether something was.
  function v.cancel()
    return stage.cancel() or body.cancel() or false
  end

  -- Frees what the page holds outside its own layers.
  function v.close()
    v.cancel()
    stage.close()
    body.close()
  end

  return v
end

return pageview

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

-- Draws the page on content from x, w wide and h tall. shell: { at, what is shown, { page, tabs, parts, lit }: a page's
-- id, each page's tab and each tab's part by theirs, and whether previews are lit; groups and byID, src/options/pages'
-- list; ctx and shared, the src/options/context and what it was made with; popups, list, finder, copying and naming,
-- the src/options/rowpopups, src/ui/picklist, src/options/finder, copydialog and namedialog over the window; shown(),
-- run as another page shows }. Returns the functions below.
function pageview.create(content, x, w, h, shell)
  local at, ctx, innerW = shell.at, shell.ctx, w - 2 * PAD
  -- The page shown, its tab, that one's part, the icon of it shown, or nil for the part itself, and the id or name of
  -- the setting marked.
  local page, tab, part, icon, marked = nil, nil, nil, nil, nil
  local showHeader, stage, body = nothing, NONE, NONE
  -- What the next frame builds again: "page" for all of it, "icon" for all but the preview, or nil.
  local stale = nil
  local v = {}

  -- A place on the page, which gives an empty layer in place of the last each time it is run. What is drawn on one goes
  -- under what is drawn on those made after it, however often it is drawn again.
  local function slot(sx, sy, sw, sh)
    local place, held = draw.new(ui.Layer, content), nil
    draw.pos(place, sx, sy)
    draw.size(place, sw, sh)
    return function()
      if held ~= nil then
        held:Destroy()
      end
      held = draw.new(ui.Layer, place)
      draw.size(held, sw, sh)
      return held
    end
  end
  local settingsSlot = slot(x + PAD, SECTIONS_Y, innerW, h - SECTIONS_Y)
  local bodySlot = slot(x + PAD, BODY_Y, innerW, h - BODY_Y)
  local stageSlot = slot(x + PAD, STAGE_Y, innerW, previewstage.H)
  local headerSlot = slot(x + PAD, HEADER_Y, innerW, partheader.H)
  local tabsSlot = slot(x, 0, w, tabstrip.H)

  -- Shows the page called pageID, on the tab and part with those ids when given, with the setting called row marked.
  -- The next frame builds it, as what was clicked goes with the page shown now.
  function v.show(pageID, tabID, partID, row)
    at.page, at.tabs[pageID] = pageID, tabID or at.tabs[pageID]
    if partID ~= nil then
      at.parts[pageID .. "/" .. tabID] = partID
    end
    icon, marked, stale = nil, row, "page"
  end

  -- Shows the settings of the icon called key of the part shown, or of the part for nil.
  function v.pick(key)
    icon, marked, stale = key, nil, stale or "icon"
  end

  -- What the entries of the list of parts on tab in, of page on, run.
  local function acts(on, of)
    -- Shows a part just made, or says why it was not. Where picking a part does more than show it, that is done.
    local function made(id, why)
      if id == nil then
        stage.say(why or "")
      elseif of.chosen == nil then
        v.show(on.id, of.id, id)
      end
    end
    return {
      add = function()
        if of.add.find ~= nil then
          shell.finder.open(of.add.find())
        else
          made(of.add.run())
        end
      end,
      copy = function(one)
        made(one.duplicate())
      end,
      rename = function(one)
        shell.naming.open("Rename " .. one.label, one.label, one.rename.max, function(name)
          stale = "page"
          return one.rename.save(name)
        end)
      end,
      remove = function(one)
        local function run()
          stale = "page"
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

  -- Opens the list of the parts of tab of, on page on, under box, { x, y, w, h } on the window, with the one called
  -- chosen marked.
  local function listParts(on, of, chosen, box)
    local act = acts(on, of)
    local function entries()
      return partlists.parts(of, pages.parts(of), act)
    end
    shell.list.open(box, entries(), {
      chosen = chosen,
      most = MOST_PARTS,
      fixed = of.fixed,
      move = of.move and function(id, to)
        of.move(id, to)
        shell.list.show(entries())
      end,
      pick = of.pick or function(id)
        v.show(on.id, of.id, id)
      end,
    })
  end

  -- Opens the list of profiles under box, on the window.
  function v.listProfiles(box)
    local on = shell.byID.profiles
    listParts(on, on.tabs[1], on.tabs[1].chosen(), box)
  end

  local function onWindow(box)
    return { x = x + PAD + box.x, y = HEADER_Y + box.y, w = box.w, h = box.h }
  end

  local function apply()
    local targets = partcopy.siblings(page, part)
    shell.copying.apply(part.label, sections.with(part.sections()), targets, function(from, to)
      local ticked = {}
      for _, target in ipairs(targets) do
        ticked[#ticked + 1] = to[target.id] and target or nil
      end
      partcopy.apply(part, ticked, from)
    end)
  end

  local function reset()
    local name = icon ~= nil and part.icons.name(icon) or part.label
    shell.copying.reset(name, sections.with(part.sections(icon)), function(chosen)
      partcopy.reset(page, tab, part, icon, shell.shared, chosen)
    end)
  end

  -- The buttons at the right of the header, from the right.
  local function buttons()
    if part.sections == nil then
      return {}
    end
    local of, list = icon, {}
    if of ~= nil then
      list[1] = {
        label = "Remove",
        press = function()
          part.icons.remove(of)
        end,
      }
    elseif part.element ~= nil then
      list[1] = {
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
    if of == nil then
      list[#list + 1] = #partcopy.siblings(page, part) > 0 and { label = "Apply to", press = apply } or nil
      list[#list + 1] = part.extra
    end
    return list
  end

  local function buildHeader()
    showHeader = partheader.create(headerSlot(), innerW, {
      part = part,
      icon = icon,
      listed = #pages.parts(tab) > 1 or tab.add ~= nil,
      note = tab.note,
      buttons = buttons(),
      parts = function(box)
        listParts(page, tab, part.id, onWindow(box))
      end,
      icons = function(box)
        shell.list.open(onWindow(box), partlists.icons(part.icons), {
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
    local settingsLayer, bodyLayer = settingsSlot(), bodySlot()
    if part.sections == nil then
      body = part.body(bodyLayer, innerW, h - BODY_Y, ctx)
      body.show()
      return
    end
    local popups = shell.popups.at(x + PAD, SECTIONS_Y)
    local built = sections.create(settingsLayer, innerW, part.sections(icon), popups, marked)
    body = { follow = nothing, cancel = nothing, close = built.close }
    function body.show()
      return built.show(part.sections(icon))
    end
  end

  local function build()
    if stale == "page" then
      page = shell.byID[at.page]
      tab = pages.find(page.tabs, at.tabs[page.id]) or page.tabs[1]
      local parts = pages.parts(tab)
      part = pages.find(parts, tab.chosen and tab.chosen() or at.parts[page.id .. "/" .. tab.id]) or parts[1]
      tabstrip.create(tabsSlot(), w, page.tabs, tab.id, function(id)
        v.show(page.id, id)
      end, function()
        shell.finder.open(settingsearch.finder(shell.groups, v.show))
      end)
      stage.cancel()
      stage.close()
      local layer = stageSlot()
      stage = part.sections
          and previewstage.create(layer, innerW, {
            ctx = ctx,
            page = page,
            part = part,
            lit = at.lit,
            light = function(lit)
              at.lit = lit
            end,
          })
        or NONE
      shell.shown()
    end
    stale = nil
    shell.popups.close()
    shell.list.close()
    buildHeader()
    buildBody()
    showHeader()
    stage.show(icon)
  end

  -- Shows the settings as they are now. A part that has gone gives way to the first of its tab, and an icon to its
  -- part.
  function v.redraw()
    if stale == nil and pages.find(pages.parts(tab), part.id) == nil then
      stale = "page"
    elseif stale == nil and icon ~= nil and util.indexOf(part.icons.list(), icon) == nil then
      v.pick(nil)
    end
    if stale ~= nil then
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
    if stale ~= nil then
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

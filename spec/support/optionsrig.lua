-- RuneUI's options on the fake client with all that main.lua gives them, for specs of the options window and its pages.
local fake = require("spec/support/fake_ui")
local fakeStore = require("spec/support/fake_store")
local cooldowns = require("src/track/cooldowns")
local listdrag = require("src/ui/listdrag")
local mouse = require("spec/support/mouse")
local options = require("src/options/options")
local pages = require("src/options/pages")
local presets = require("src/data/presets")
local samples = require("spec/support/samples")
local settings = require("src/settings/settings")
local showrules = require("src/track/showrules")
local unlocks = require("src/track/unlocks")
local view = require("src/elements/view")

local rig = {}

-- The size of the game window.
rig.W, rig.H = 1920, 1080
-- Two places of each src/ui/placepicker picker.
local PLACES = { inside = { 1, 9 }, outside = { 2, 8 }, tags = { "left2", "in7" } }

-- The parts of the HUD on root that the pages ask about.
local function hud(root, saved)
  local elements = view.resourceBars(root)
  elements.player, elements.target = view.playerFrame(root), view.targetFrame(root)
  elements.boss = view.bossFrame(root, view.tooltip(root))
  elements.combatMode = view.combatMode(root)
  elements.stacks = view.stackGroup(root, function()
    return saved.groupedStacks()
  end)
  return elements
end

-- What main.lua gives src/options/options for saved, on root, with those of changes in place of its own.
function rig.deps(root, saved, changes)
  changes = changes or {}
  local tracker = cooldowns.tracker()
  tracker.seed(presets.INFO)
  local deps = {
    saved = saved,
    elements = changes.elements or hud(root, saved),
    view = view,
    tracker = tracker,
    typed = function()
      return 0
    end,
    history = function() end,
    barAway = function()
      return false
    end,
    buffInfo = function()
      return {}
    end,
    readItem = function() end,
    describe = function() end,
    book = samples.book(),
    cooldown = function()
      return 60
    end,
    actionBars = function()
      return {}
    end,
    bookEntries = function() end,
    unlocks = unlocks.create({}),
    state = function()
      return { style = tracker.style(), hands = nil, inCombat = false, hasTarget = false }
    end,
    groupSize = function() end,
    room = function()
      return true
    end,
    windows = function()
      return { open = { { name = "CHAT_WINDOW", label = "Public chat" } }, closed = {} }
    end,
    targetDocked = function() end,
    refresh = function() end,
    inCombat = function()
      return false
    end,
    minimap = {
      mark = function() end,
      at = function() end,
    },
    configured = function() end,
    reloadHud = function() end,
  }
  for name, value in pairs(changes) do
    deps[name] = value
  end
  return deps
end

-- Options on a new root over data, a store's saved tables, or none. Returns { root, saved, deps, window }, window being
-- what src/options/options returned.
function rig.create(changes, data)
  local root = fake.component()
  root:SetSize(rig.W, rig.H)
  local saved = settings.load(fakeStore(data), rig.H, rig.W)
  local deps = rig.deps(root, saved, changes)
  return { root = root, saved = saved, deps = deps, window = options.create(root, deps) }
end

-- Opens the window of r, what rig.create returned, on the page called pageID when given. Returns every part of its
-- pages that has settings, each { page, tab, part }, in order, and the src/options/context they were made from.
function rig.open(r, pageID)
  local create, groups, context, parts = pages.create, nil, nil, {}
  pages.create = function(ctx)
    local made, byID = create(ctx)
    groups, context = made, ctx
    return made, byID
  end
  r.window.open(pageID)
  pages.create = create
  for _, group in ipairs(groups) do
    for _, page in ipairs(group.pages) do
      for _, tab in ipairs(page.tabs) do
        for _, part in ipairs(pages.parts(tab)) do
          parts[#parts + 1] = part.sections and { page = page, tab = tab, part = part } or nil
        end
      end
    end
  end
  return parts, context
end

-- What row could be set to: each entry of a list, both ends of a number, and another value or more for the rest.
function rig.others(row)
  if row.kind == "tick" then
    return { not row.get() }
  elseif row.kind == "number" or row.kind == "slider" then
    return { row.limits.min, row.limits.max }
  elseif row.kind == "pick" then
    local offered = {}
    for i, choice in ipairs(row.choices) do
      offered[i] = choice.id
    end
    return offered
  elseif row.kind == "colour" then
    -- The last draws as the first does where it is Auto.
    return { row.choices[#row.choices - 1].id, row.choices[#row.choices].id, row.choices[1].id }
  elseif row.kind == "health" then
    return { samples.byHealth({ { 100, "green" }, { 50, "red" } }) }
  elseif row.kind == "places" then
    return PLACES[row.picker]
  elseif row.kind == "field" then
    return { "Renamed" }
  elseif row.kind == "styles" then
    return { showrules.withStyle(row.get(), "magic", not showrules.hasStyle(row.get(), "magic")) }
  end
end

-- A drawn frame, which draws what was changed since the last.
function rig.frame()
  fake.fire("Draw", { timeDeltaSecs = 0.03 })
end

-- Presses the nth shown control reading label, as fake.press does, and draws a frame.
function rig.press(label, nth)
  fake.press(label, nth)
  rig.frame()
end

-- Clicks the nth thing right of label on its row that takes a click, the nearest when nil, and draws a frame.
function rig.click(label, nth)
  local hits = samples.onRow(label, function(c)
    return fake.hasHook(c, "ONCLICK")
  end)
  fake.hook(hits[nth or 1], "ONCLICK")
  rig.frame()
end

-- Picks name from the list on label's row, and draws a frame.
function rig.pick(label, name)
  local list = samples.onRow(label, function(c)
    return c.entries ~= nil
  end)[1]
  for _, entry in ipairs(list.entries) do
    if entry.label == name then
      fake.hook(list, "ONSELECTIONCHANGED", entry.id, ui.SelectionChangeEvent.SELECTED)
    end
  end
  rig.frame()
end

-- Types text in the field that shows words, its text or what it reads while empty, and draws a frame.
function rig.type(words, text)
  local field = fake.find(function(c, d)
    return (d.content == words or d.emptyText == words) and fake.hasHook(c, "ONCONTENTCHANGED")
  end)
  fake.hook(field, "ONCONTENTCHANGED", ui.InputFieldActionResult.CONTENT_CHANGE, text)
  rig.frame()
end

function rig.escape()
  fake.fire("KeyDown", { gameKey = GameKey.ESCAPE })
end

-- Whether every one of the texts shows.
function rig.shows(...)
  for _, words in ipairs({ ... }) do
    if samples.label(words) == nil then
      return false
    end
  end
  return true
end

-- Whether all of c, a text of the page shown, is on what its layers leave of it.
function rig.inView(c)
  local at, on = fake.place(c), fake.parentOf(c)
  while on ~= nil do
    local box = fake.place(on)
    if (on.height or 0) > 0 and (at.y < box.y or at.y + c.height > box.y + on.height) then
      return false
    end
    on = fake.parentOf(on)
  end
  return fake.shown(c)
end

-- Every shown component for which matches(c) holds, in the order each was made.
function rig.all(matches)
  local found = {}
  fake.find(function(c)
    found[#found + 1] = matches(c) and c or nil
    return false
  end)
  return found
end

-- Presses the middle of c with the mouse and moves that by dx, dy between two drawn frames.
function rig.hold(c, dx, dy)
  local at = fake.place(c)
  local x, y = at.x + c.width // 2, at.y + c.height // 2
  mouse.pull(x, y, x + dx, y + dy, rig.frame)
end

-- The same, and lets go.
function rig.drag(c, dx, dy)
  rig.hold(c, dx, dy)
  mouse.up()
  rig.frame()
end

-- The layer of the row reading name in the top list that has one.
function rig.row(name)
  local named = rig.all(function(c)
    return c.content == name
  end)
  return fake.parentOf(named[#named])
end

-- Presses the dots of the row reading name with the mouse and moves that down by dy between two drawn frames.
function rig.holdRow(name, dy)
  local row = rig.row(name)
  local at = fake.place(row)
  local x, y = at.x + listdrag.TEXT_X // 2, at.y + row.height // 2
  mouse.pull(x, y, x, y + dy, rig.frame)
end

-- The same, and lets go.
function rig.dragRow(name, dy)
  rig.holdRow(name, dy)
  mouse.up()
  rig.frame()
end

-- Clicks the nth mark of the entry reading name in the open list, of those to rename, copy and delete it that it has.
function rig.mark(name, nth)
  local row = rig.row(name)
  local marks = rig.all(function(c)
    return fake.parentOf(c) == row and c.width == 24 and fake.hasHook(c, "ONCLICK")
  end)
  fake.hook(marks[nth], "ONCLICK")
  rig.frame()
end

-- What takes the clicks on the icons over a page, in order: each src/ui/grab handle but those of a list, a scrollbar
-- and the slider for the window's size.
function rig.icons()
  local window = fake.parentOf(samples.label("RuneUI"))
  return rig.all(function(c)
    return fake.hasHook(c, "ONRELEASE")
      and fake.hasHook(c, "ONMOUSEOVER")
      and not fake.hasHook(c, "ONSCROLLWHEEL")
      and fake.parentOf(fake.parentOf(c)) ~= window
      and c.x > 0
  end)
end

return rig

-- The Resource bars page's list of the bars under a heading for each combat style that folds, each bar with a tick box
-- that turns it on or off.
local bardefs = require("src/settings/bardefs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local showrules = require("src/track/showrules")
local sidelist = require("src/ui/sidelist")
local util = require("src/lib/util")

local barlist = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local LIST_Y = 8
local LIST_HEAD = 28
-- The most characters of a bar's name its row shows, the most that fit before the row's tick box.
local TITLE_CHARS = 19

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

-- The list, w by h at page's top left, for bar, src/options/barspage's chosen bar. bar.state keeps whether the bars
-- of every style are unfolded, everyOpen, and unfolded, the combat style whose bars are, one at a time so the list
-- always fits. Returns { listed, show() }, listed holding true for the name of each bar it lists.
function barlist.create(page, w, h, bar)
  local saved, state = bar.saved, bar.state
  state.everyOpen = state.everyOpen ~= false
  rect(page, COLOURS.line, w, 0, 1, h)
  -- The bars listed: every bar but an untilWorn one whose item has not been worn. sections holds their rows by combat
  -- style, those that build no style's stacks under "every", each { rows, group, arrow, title }.
  local isListed, listRows, sections = {}, {}, {}

  local function fold(key)
    bar.popup.close()
    controls.forgetAsk()
    if key == "every" then
      state.everyOpen = not state.everyOpen
    elseif state.unfolded == key then
      state.unfolded = nil
    else
      state.unfolded = key
      state.bar = sections[key].rows[1].def.name
    end
    bar.redraw()
  end

  local function addSection(key)
    local group = draw.group()
    local hit = group.add(draw.hitArea(rect(page, COLOURS.rowAlt, 0, 0, w, LIST_HEAD - 2)), 0, 0)
    draw.on(hit, "ONCLICK", function()
      fold(key)
    end)
    sections[key] = {
      rows = {},
      group = group,
      arrow = group.add(text(page, FONTS.body, ui.AlignMode.CENTRE, 0, 0, 16, LIST_HEAD - 2), 8, 0),
      title = group.add(text(page, FONTS.body, ui.AlignMode.TOPLEFT, 0, 0, w - 40, LIST_HEAD - 2), 28, 0),
    }
  end

  local function addRow(def)
    local entry = sidelist.entry(page, w, 12, sidelist.END_W, function()
      bar.popup.close()
      state.bar = def.name
      bar.redraw()
    end, function(ticked)
      saved.setBar(def.name, "on", ticked)
      bar.changed()
    end)
    return { def = def, own = bardefs.defaults(def.name).rule, entry = entry, group = entry.group }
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

  local list = { listed = isListed }

  -- Lays the list out: the bars of every style, the style in hand's, then the others', folded ones as their heading.
  function list.show()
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
          y = y + sidelist.ROW_H
        end
      end
    end
    showSection("every", "Every style", state.everyOpen)
    if state.hand ~= nil then
      showSection(state.hand, showrules.STYLE_LABELS[state.hand] .. ", in hand", state.unfolded == state.hand)
    end
    for _, combat in ipairs(showrules.STYLES) do
      if combat ~= state.hand and sections[combat] ~= nil then
        local count = #sections[combat].rows
        local label = ("%s, %d %s"):format(showrules.STYLE_LABELS[combat], count, count == 1 and "bar" or "bars")
        showSection(combat, label, state.unfolded == combat)
      end
    end
    for _, r in ipairs(listRows) do
      local record = saved.bars()[r.def.name]
      r.entry.show(util.cut(r.def.label, TITLE_CHARS), note(r.def, record, r.own), r.def.name == state.bar)
      r.entry.tick.show(record.on)
    end
  end

  return list
end

return barlist

-- The list on the Profiles page: the profiles, and the groups they are sorted into, the name of each between two lines.
-- A click on a profile puts it in use, and one on a group closes it or opens it again. A drag by the dots moves either,
-- with the lines of the group a profile would go in thick and white, and Edit renames a group or takes it away.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local labels = require("src/settings/labels")
local listdrag = require("src/ui/listdrag")
local marks = require("src/ui/marks")
local profiles = require("src/settings/profiles")
local rowlist = require("src/ui/rowlist")

local profilelist = {}

local W = draw.WINDOW
local LEFT, CENTRE, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT
-- The list is four controls wide.
local WIDTH = 4 * grid.STEP - grid.GAP
local ROW, ROWS, PAD, GAP = 28, 13, controls.ROW_PAD, 10
local EDIT_W, EDIT_H, NOTE_W = 50, 22, 220
-- Where a profile's name and a group's arrow start, and where a group's line and the names of its profiles do.
local TEXT_X = listdrag.TEXT_X
local INNER_X = TEXT_X + marks.SIZE + 6
local LIST_H = ROWS * ROW + 4
profilelist.H = controls.HEAD_H + LIST_H + grid.GAP + controls.H

local TAKEN = "Pick a name no other group has."
local HELP = "Click a profile to use it. Drag its dots to move it or put it in a group."

-- How far the list is scrolled, kept as the window is built again for another profile.
local scrolled = 0

-- Draws the list in the top left of parent with New group under it. ctx is the page's. Returns { show(), follow(),
-- cancel(), close() }, as a src/options/pages body does.
function profilelist.create(parent, ctx)
  local list = ctx.saved.profiles()
  local groups, active = list.groups, list.active()
  -- What shows, as src/settings/profilegroups gives it, and whether that takes a scrollbar.
  local shown = groups.rows()
  local scrolls = #shown > ROWS
  -- The profile or group being dragged, or nil, with what it would go in front of and the group a profile would go in.
  local dragged, before, into = nil, nil, nil

  local function edit(group)
    ctx.name("Edit " .. group.name, group.name, profiles.NAME_MAX, function(name)
      if not groups.rename(group, name) then
        return TAKEN
      end
      ctx.changed()
    end, {
      label = "Delete group",
      about = "Its profiles stay in the list.",
      press = function()
        groups.delete(group)
        ctx.changed()
      end,
    })
  end

  -- What a closed group says of its profiles: which is in use, or how many there are.
  local function inside(group)
    local count = 0
    for _, profile in ipairs(list.list()) do
      if profile.group == group.name and profile.id == active then
        return profile.name .. " in use"
      end
      count = count + (profile.group == group.name and 1 or 0)
    end
    return count == 1 and "1 profile" or count .. " profiles"
  end

  local function build(row, w)
    row.w = w
    row.bg = draw.hitArea(draw.rect(row.layer, W.border, 0, 0, w, ROW))
    row.face = draw.rect(row.layer, W.border, 1, 1, w - 2, ROW - 2)
    row.name = draw.windowText(row.layer, draw.FONTS.body, LEFT, 0, 0, w - INNER_X - NOTE_W, ROW)
    row.note = draw.windowText(row.layer, draw.FONTS.small, RIGHT, 0, 0, NOTE_W, ROW)
    -- What only a group shows.
    row.lineEnd = w - PAD - EDIT_W - GAP
    row.title = draw.windowText(row.layer, draw.FONTS.body, CENTRE, INNER_X, 0, row.lineEnd - INNER_X, ROW)
    row.before = draw.rect(row.layer, W.bronze, 0, 0, 0, 0)
    row.after = draw.rect(row.layer, W.bronze, 0, 0, 0, 0)
    local markY = (ROW - marks.SIZE) // 2
    row.opened = marks.draw(row.layer, "down", TEXT_X, markY, W.accent)
    row.closed = marks.draw(row.layer, "right", TEXT_X, markY, W.accent)
    row.edit = controls.button(
      row.layer,
      "Edit",
      w - PAD - EDIT_W,
      (ROW - EDIT_H) // 2,
      EDIT_W,
      EDIT_H,
      "dark",
      function()
        edit(row.item)
      end
    )
    draw.on(row.bg, "ONCLICK", function()
      if row.item.id ~= nil then
        ctx.pickProfile(row.item.id)
      else
        groups.fold(row.item)
        ctx.changed()
      end
    end)
  end

  local function fillGroup(row, group)
    -- Whether the profile being dragged would go in it.
    local takes = group.name == into
    local rgb, thick = takes and W.ring or W.bronze, takes and 3 or 1
    local lineY = ROW // 2 - thick // 2
    -- The name is in the middle whatever the note, which is over the end of the second line.
    local nameW = labels.windowWidth(group.name, draw.POINTS.body)
    local side = (row.lineEnd - INNER_X - nameW) // 2 - GAP
    local note = group.closed and labels.windowCut(inside(group), side - GAP, draw.POINTS.small) or ""
    local noteW = group.closed and labels.windowWidth(note, draw.POINTS.small) + GAP or 0
    draw.set(row.title, "content", group.name)
    draw.set(row.title, "rgb", takes and W.ring or W.accent)
    draw.set(row.note, "content", note)
    draw.pos(row.note, row.lineEnd - NOTE_W, 0)
    draw.set(row.before, "rgb", rgb)
    draw.pos(row.before, INNER_X, lineY)
    draw.size(row.before, side, thick)
    draw.set(row.after, "rgb", rgb)
    draw.pos(row.after, row.lineEnd - side, lineY)
    draw.size(row.after, side - noteW, thick)
  end

  local function fill(row, item)
    local isGroup, group = item.id == nil, item.group
    if item == dragged then
      group = into
    end
    controls.paintChosen(row.bg, row.face, item.id == active, W.border)
    draw.hideAll({ row.title, row.before, row.after }, not isGroup)
    row.edit.group.set("hidden", not isGroup)
    draw.set(row.opened, "hidden", not isGroup or item.closed)
    draw.set(row.closed, "hidden", not isGroup or not item.closed)
    draw.set(row.name, "hidden", isGroup)
    if isGroup then
      fillGroup(row, item)
      return
    end
    draw.set(row.name, "content", item.name)
    draw.pos(row.name, group ~= nil and INNER_X or TEXT_X, 0)
    draw.set(row.note, "content", item.id == active and "In use" or "")
    draw.pos(row.note, row.w - PAD - NOTE_W, 0)
  end

  controls.heading(parent, "Profiles", 0, 0, WIDTH)
  local y = controls.HEAD_H
  controls.button(parent, "New group", 0, y + LIST_H + grid.GAP, controls.W, controls.H, "dark", function()
    ctx.name("New group", "", profiles.NAME_MAX, function(name)
      if not groups.add(name) then
        return TAKEN
      end
      ctx.changed()
    end)
  end)
  local helpW = WIDTH - grid.STEP
  local help = draw.windowText(parent, draw.FONTS.small, LEFT, grid.STEP, y + LIST_H + grid.GAP, helpW, controls.H)
  draw.set(help, "content", HELP)
  draw.set(help, "rgb", W.mutedText)

  draw.rect(parent, W.bronze, 0, y, WIDTH, LIST_H)
  draw.rect(parent, W.border, 1, y + 1, WIDTH - 2, LIST_H - 2)
  local box = { x = 2, y = y + 2, w = WIDTH - 4, rows = ROWS }
  local rows
  rows = rowlist.create(parent, box, ROW, scrolls, build, fill, {
    order = function(item, at)
      dragged, before, into = item, groups.landing(item, at)
      return groups.rows(item, before)
    end,
    move = function(item)
      groups.move(item, before, into)
      ctx.changed()
    end,
    finish = function()
      dragged, before, into = nil, nil, nil
      rows.show(groups.rows())
    end,
  })

  -- As it was scrolled, or as far as shows the profile in use or the closed group that is in.
  local group = list.entry(active).group
  for i, item in ipairs(shown) do
    if item.id == active or item.closed and item.name == group then
      rows.first = clamp(scrolled, i - ROWS, i - 1)
    end
  end

  local l = {}

  -- Returns false once the list has come to need a scrollbar or to need none, for the page to be built again.
  function l.show()
    shown = groups.rows()
    if (#shown > ROWS) ~= scrolls then
      return false
    end
    rows.show(shown)
  end

  -- follow runs every frame, and reads nothing unless the dots or the scrollbar are held.
  l.follow, l.cancel = rows.follow, rows.cancel

  function l.close()
    l.cancel()
    scrolled = rows.first
    rows.destroy()
  end

  return l
end

return profilelist

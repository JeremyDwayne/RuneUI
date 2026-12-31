-- The list on the Profiles page: the profiles, and the groups they are sorted into, the name of each between two lines.
-- A click on a profile puts it in use, and one on a group closes it or opens it again. A drag by the dots moves either,
-- with the lines of the group a profile would go in thick and white, and Edit renames a group or takes it away.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local listdrag = require("src/ui/listdrag")
local marks = require("src/ui/marks")
local profiles = require("src/settings/profiles")
local rowlist = require("src/ui/rowlist")
local textfit = require("src/lib/textfit")

local profilelist = {}

local W = draw.WINDOW
local LEFT, CENTRE, RIGHT = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT
local ROW, PAD, GAP = 28, controls.ROW_PAD, 10
local EDIT_W, EDIT_H = 50, 22
-- How wide the note at the end of a row is, on a narrow list and on one wide enough for the help beside the buttons.
local SHORT_NOTE_W, LONG_NOTE_W, WIDE = 120, 220, 4 * grid.STEP - grid.GAP
-- Where a profile's name and a group's arrow start, and where a group's line and the names of its profiles do.
local TEXT_X = listdrag.TEXT_X
local INNER_X = TEXT_X + marks.SIZE + 6
local EDGE = 2
-- How tall it is besides its rows, and each of those.
profilelist.OTHER_H, profilelist.ROW = controls.HEAD_H + 2 * EDGE + grid.GAP + controls.H, ROW

local TAKEN = "Pick a name no other group has."
local HELP = "Click a profile to use it. Drag its dots to move it."

-- How far the list is scrolled, kept as the window is built again for another profile.
local scrolled = 0

-- Draws the list on parent from top, w wide and count rows tall, with New profile and New group under it. ctx is the
-- page's. Returns { show(), cancel(), close() }, as a src/options/pages body does, with area, a src/ui/rowlist's.
function profilelist.create(parent, top, w, count, ctx)
  local list = ctx.saved.profiles()
  local groups, active = list.groups, list.active()
  -- What shows, as src/settings/profilegroups gives it, and whether that takes a scrollbar.
  local shown = groups.rows()
  local scrolls = #shown > count
  local listH, noteW = count * ROW + 2 * EDGE, w < WIDE and SHORT_NOTE_W or LONG_NOTE_W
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
    local has = 0
    for _, profile in ipairs(list.list()) do
      if profile.group == group.name and profile.id == active then
        return profile.name .. " in use"
      end
      has = has + (profile.group == group.name and 1 or 0)
    end
    return has == 1 and "1 profile" or has .. " profiles"
  end

  local function build(row, rowW)
    row.w, row.nameW = rowW, rowW - INNER_X - noteW
    row.bg = draw.hitArea(draw.rect(row.layer, W.border, 0, 0, rowW, ROW))
    row.face = draw.inside(row.layer, W.border, 0, 0, rowW, ROW)
    row.name = draw.windowText(row.layer, draw.FONTS.body, LEFT, 0, 0, row.nameW, ROW)
    row.note = draw.windowText(row.layer, draw.FONTS.small, RIGHT, 0, 0, noteW, ROW)
    -- What only a group shows.
    row.lineEnd = rowW - PAD - EDIT_W - GAP
    row.title = draw.windowText(row.layer, draw.FONTS.body, CENTRE, INNER_X, 0, row.lineEnd - INNER_X, ROW)
    row.before = draw.rect(row.layer, W.bronze, 0, 0, 0, 0)
    row.after = draw.rect(row.layer, W.bronze, 0, 0, 0, 0)
    local markY = (ROW - marks.SIZE) // 2
    row.opened = marks.draw(row.layer, "down", TEXT_X, markY, W.accent)
    row.closed = marks.draw(row.layer, "right", TEXT_X, markY, W.accent)
    row.edit = controls.button(
      row.layer,
      "Edit",
      rowW - PAD - EDIT_W,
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
    -- The name is in the middle, or as far left of it as the note needs, which is over the end of the second line.
    local room, body, small = row.lineEnd - INNER_X, draw.POINTS.body, draw.POINTS.small
    local name = textfit.windowCut(group.name, room, body)
    local free = math.max(0, room - textfit.windowWidth(name, body))
    local words = group.closed and inside(group) or ""
    local left = clamp(free - textfit.windowWidth(words, small) - GAP, 0, free // 2)
    local right = free - left
    local note = group.closed and textfit.windowCut(words, right - GAP, small) or ""
    local coveredW = group.closed and textfit.windowWidth(note, small) + GAP or 0
    local beforeW, afterW = math.max(0, left - GAP), math.max(0, right - GAP)
    draw.set(row.title, "content", name)
    draw.set(row.title, "rgb", takes and W.ring or W.accent)
    draw.pos(row.title, INNER_X + left - free // 2, 0)
    draw.set(row.note, "content", note)
    draw.pos(row.note, INNER_X, 0)
    draw.size(row.note, room, ROW)
    draw.set(row.before, "rgb", rgb)
    draw.pos(row.before, INNER_X, lineY)
    draw.size(row.before, beforeW, thick)
    draw.set(row.after, "rgb", rgb)
    draw.pos(row.after, row.lineEnd - afterW, lineY)
    draw.size(row.after, math.max(0, afterW - coveredW), thick)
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
    draw.set(row.name, "content", textfit.windowCut(item.name, row.nameW, draw.POINTS.body))
    draw.pos(row.name, group ~= nil and INNER_X or TEXT_X, 0)
    draw.set(row.note, "content", item.id == active and "In use" or "")
    draw.pos(row.note, row.w - PAD - noteW, 0)
    draw.size(row.note, noteW, ROW)
  end

  controls.heading(parent, "Profiles", 0, top, w)
  local y = top + controls.HEAD_H
  local buttonY = y + listH + grid.GAP
  controls.button(parent, "New profile", 0, buttonY, controls.W, controls.H, "dark", ctx.newProfile)
  controls.button(parent, "New group", grid.STEP, buttonY, controls.W, controls.H, "dark", function()
    ctx.name("New group", "", profiles.NAME_MAX, function(name)
      if not groups.add(name) then
        return TAKEN
      end
      ctx.changed()
    end)
  end)
  if w >= WIDE then
    local helpX = 2 * grid.STEP
    local help = draw.windowText(parent, draw.FONTS.small, LEFT, helpX, buttonY, w - helpX, controls.H)
    draw.set(help, "content", HELP)
    draw.set(help, "rgb", W.mutedText)
  end

  draw.rect(parent, W.bronze, 0, y, w, listH)
  draw.inside(parent, W.border, 0, y, w, listH)
  local box = { x = EDGE, y = y + EDGE, w = w - 2 * EDGE, rows = count }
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
      rows.first = clamp(scrolled, i - count, i - 1)
    end
  end

  local l = { area = rows.area }

  -- Returns false once the list has come to need a scrollbar or to need none, for the page to be built again.
  function l.show()
    shown = groups.rows()
    if (#shown > count) ~= scrolls then
      return false
    end
    rows.show(shown)
  end

  l.cancel = rows.cancel

  function l.close()
    scrolled = rows.first
    rows.destroy()
  end

  return l
end

return profilelist

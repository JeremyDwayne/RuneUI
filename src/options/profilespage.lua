-- The Profiles page: src/options/profilelist over a button for each of src/settings/templates, which starts a profile
-- from it. Beside them, or under them on a page of one column, is what can be done to the profile in use, over a
-- profile as text, to share it or take another player's.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local profilelist = require("src/options/profilelist")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local scrollview = require("src/ui/scrollview")
local templates = require("src/settings/templates")

local profilespage = {}

local HEAD_H, H, LINE_H = controls.HEAD_H, controls.H, 18
-- How far one line of controls is under another.
local STEP_H = H + grid.GAP
-- A section of the right column: its heading, its lines of controls and a line that says what went wrong.
local USED_H, SHARE_H = HEAD_H + 3 * STEP_H + LINE_H - 6, HEAD_H + 2 * STEP_H + LINE_H - 6
-- The rows of the list on a page of one column, where the rest goes under it.
local FEW_ROWS = 7
-- What stopped a string from being read or written, by the reason src/settings/profiles gives.
local REASONS = {
  unreadable = "That is not a RuneUI profile.",
  newer = "That is from a newer RuneUI. Update yours first.",
  long = "This profile is too long to share.",
}

-- How far down a page of one column is scrolled, kept as the window is built again for another profile.
local scrolled = 0

-- Where everything goes on a page w wide and h tall: { across, how many new profiles fit a line; listW and rows, the
-- width of the list and how many rows it shows; rightX, where the right column starts; listY, newY, usedY, exportY and
-- importY, the top of each section; and h, how tall all of it is }.
local function places(w, h)
  local at = { across = grid.controls(w), rightX = w - grid.COLUMN_W, listY = 0, usedY = 0, h = h }
  local newH = HEAD_H + math.ceil(#templates.LIST / at.across) * STEP_H
  if grid.columns(w) > 1 then
    at.listW, at.rows = at.rightX - grid.GAP, (h - profilelist.OTHER_H - newH) // profilelist.ROW
    at.newY = profilelist.OTHER_H + at.rows * profilelist.ROW + grid.GAP
    at.exportY, at.importY = USED_H, USED_H + SHARE_H
    return at
  end
  at.listW, at.rows = w, FEW_ROWS
  -- One under another, with what is under each heading on whole lines, as the page scrolls by those.
  local y = 0
  local function lines()
    return math.ceil(y / STEP_H) * STEP_H
  end
  for _, section in ipairs({
    { "listY", profilelist.OTHER_H + at.rows * profilelist.ROW },
    { "newY", newH },
    { "usedY", USED_H },
    { "exportY", SHARE_H },
    { "importY", SHARE_H },
  }) do
    at[section[1]] = lines() + STEP_H - HEAD_H
    y = at[section[1]] + section[2]
  end
  at.h = lines()
  return at
end

-- Draws the page on page, w by h, as the body of a src/options/pages part.
local function body(page, w, h, ctx)
  local saved, list = ctx.saved, ctx.saved.profiles()
  local used, at = list.entry(list.active()), places(w, h)
  local view, fields = scrollview.create(page, w, h, at.h, STEP_H), {}
  local parent = view.body

  -- A button on the nth control from x, from 0.
  local function button(label, x, n, y, press)
    controls.button(parent, label, x + n * grid.STEP, y, controls.W, H, "dark", press)
  end

  local function textField(y, fieldW, most)
    local field = controls.inputField(parent, at.rightX, y, fieldW, H, most)
    fields[#fields + 1] = { field = field, top = y, h = H }
    return field
  end

  -- A section of the right column at y, tall in all. Returns say(words), which writes its last line.
  local function section(words, y, tall)
    controls.heading(parent, words, at.rightX, y, grid.COLUMN_W)
    local font, lineY = draw.FONTS.small, y + tall - LINE_H
    local line = draw.windowText(parent, font, ui.AlignMode.TOPLEFT, at.rightX, lineY, grid.COLUMN_W, LINE_H)
    return function(said)
      draw.set(line, "content", said)
    end
  end

  -- A section with a field for a profile as text over a button, which runs press(field, say).
  local function share(words, y, empty, press)
    local say = section(words, y, SHARE_H)
    local field = textField(y + HEAD_H, grid.COLUMN_W, profilestring.MAX)
    draw.set(field, "emptyText", empty)
    controls.onEdit(field)
    button(words .. " profile", at.rightX, 1, y + HEAD_H + STEP_H, function()
      press(field, say)
    end)
  end

  controls.heading(parent, "New profile from", 0, at.newY, w)
  for i, template in ipairs(templates.LIST) do
    local line = (i - 1) // at.across
    button(template.name, 0, (i - 1) % at.across, at.newY + HEAD_H + line * STEP_H, function()
      saved.newProfile(template)
      ctx.reloadAll()
    end)
  end

  share("Export", at.exportY, "Press Export profile to fill this", function(field, say)
    local text, reason = list.export(used.id)
    draw.set(field, "content", text or "")
    say(REASONS[reason] or "Click the text, select all of it and copy it.")
  end)
  share("Import", at.importY, "Paste the text a player shared", function(field, say)
    local id, reason = saved.importProfile(field.content)
    if id == nil then
      say(REASONS[reason])
    else
      ctx.reloadAll()
    end
  end)

  local say, top = section("Profile in use", at.usedY, USED_H), at.usedY + HEAD_H
  local name = textField(top, controls.W, profiles.NAME_MAX)
  draw.set(name, "content", used.name)
  local function rename()
    if name.content == used.name then
      say("Type a new name in the box first.")
      return
    end
    local renamed = list.rename(used.id, name.content)
    say(renamed and "" or "Pick a name no other profile has.")
    if renamed then
      draw.set(name, "content", used.name)
      ctx.changed()
    end
  end
  controls.onEdit(name, function(_, reason)
    if reason == ui.InputFieldActionResult.SUBMIT then
      rename()
    end
  end)
  button("Rename", at.rightX, 1, top, rename)
  button("Duplicate", at.rightX, 0, top + 2 * STEP_H, function()
    saved.newProfile()
    ctx.reloadAll()
  end)
  button("Delete profile", at.rightX, 1, top + 2 * STEP_H, function()
    if used.id == profiles.DEFAULT then
      say("Your first profile cannot be deleted.")
      return
    end
    ctx.confirm({
      title = "Delete " .. used.name .. "?",
      body = ("This profile and its settings are deleted, and %s is used in its place."):format(
        list.name(profiles.DEFAULT)
      ),
      confirmLabel = "Delete",
      onConfirm = function()
        saved.deleteProfile(used.id)
        ctx.reloadAll()
      end,
    })
  end)

  -- After what its list opens over.
  local y = top + STEP_H
  local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, at.rightX, y, controls.W, H)
  draw.set(label, "content", "Group")
  local groups = controls.dropdown(parent, at.rightX + grid.STEP, y, controls.W, H, function(group)
    list.groups.put(used, group or nil)
    ctx.changed()
  end)
  -- Last, so that a dragged row stays over the rest.
  local rows = profilelist.create(parent, at.listY, at.listW, at.rows, ctx)
  view.start({
    first = scrolled,
    fields = fields,
    holds = { rows },
    moved = function(to)
      scrolled = to
    end,
  })
  -- The profiles' version as the groups were last listed.
  local listed = nil

  return {
    show = function()
      if rows.show() == false then
        return false
      end
      if listed ~= list.version() then
        listed = list.version()
        local entries = { { id = false, name = "None" } }
        for i, group in ipairs(list.groups.list()) do
          entries[i + 1] = { id = group.name, name = group.name }
        end
        groups.show(entries, used.group or false)
      end
    end,
    cancel = view.cancel,
    close = function()
      rows.close()
      view.destroy()
    end,
  }
end

function profilespage.create()
  local part = { id = "profiles", label = "Profiles", body = body }
  return { id = "profiles", label = "Profiles", tabs = { { id = "profiles", label = "Profiles", parts = { part } } } }
end

return profilespage

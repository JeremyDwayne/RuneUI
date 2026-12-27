-- The Profiles page: src/options/profilelist over a button for each of src/settings/templates, which starts a profile
-- from it. Beside them is what can be done to the profile in use, over a profile as text, to share it or take another
-- player's, a part at a time when it is too long for one text field.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local profilelist = require("src/options/profilelist")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local templates = require("src/settings/templates")

local profilespage = {}

local HEAD_H, H, LINE_H = controls.HEAD_H, controls.H, 18
-- How far one line of controls is under another, and where the new profiles and the right column start.
local STEP_H, NEW_Y, RIGHT_X = H + grid.GAP, profilelist.H + grid.GAP, 4 * grid.STEP
-- A section of the right column: its heading, its lines of controls and a line that says what went wrong.
local USED_H, SHARE_H = HEAD_H + 3 * STEP_H + LINE_H - 6, HEAD_H + 2 * STEP_H + LINE_H - 6
-- What to do with the text of an export: all of a profile, a part of one that is too long for the field, or its last.
local COPY = {
  whole = "Click the text, select all of it and copy it.",
  part = "Part %d of %d. Copy all of it, then press Next part.",
  last = "Part %d of %d, the last. Copy all of it.",
}
-- Why pasted text added no profile, by the reason src/settings/profiles gives.
local REASONS = {
  unreadable = "That is not a RuneUI profile.",
  newer = "That is from a newer RuneUI. Update yours first.",
  cut = "That is not one whole part. Copy each by itself.",
  part = "Part %d of %d is in. Now paste part %d.",
}

-- Draws the page on parent, as the body of a src/options/pages part.
local function body(parent, _, _, ctx)
  local saved, list = ctx.saved, ctx.saved.profiles()
  local used = list.entry(list.active())

  -- A button on the nth control across the page, from 0. Returns what controls.button does.
  local function button(label, n, y, press)
    return controls.button(parent, label, n * grid.STEP, y, controls.W, H, "dark", press)
  end

  -- A section of the right column at y, h tall. Returns say(words), which writes its last line.
  local function section(words, y, h)
    controls.heading(parent, words, RIGHT_X, y, grid.COLUMN_W)
    local at = y + h - LINE_H
    local line = draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, RIGHT_X, at, grid.COLUMN_W, LINE_H)
    return function(said)
      draw.set(line, "content", said)
    end
  end

  -- A section with a field for a profile as text over a button, which runs press(text) with what the field holds.
  -- Returns show(text, said), which puts text in the field and said in the section's last line.
  local function share(words, y, empty, press)
    local say = section(words, y, SHARE_H)
    local field = controls.inputField(parent, RIGHT_X, y + HEAD_H, grid.COLUMN_W, H, profilestring.MAX)
    draw.set(field, "emptyText", empty)
    controls.onEdit(field)
    button(words .. " profile", 5, y + HEAD_H + STEP_H, function()
      press(field.content)
    end)
    return function(text, said)
      draw.set(field, "content", text)
      say(said)
    end
  end

  controls.heading(parent, "New profile from", 0, NEW_Y, grid.W)
  for i, template in ipairs(templates.LIST) do
    button(template.name, i - 1, NEW_Y + HEAD_H, function()
      saved.newProfile(template)
      ctx.reloadAll()
    end)
  end

  -- The strings that share the profile, which of them shows, and the button for the next, there when it has several.
  local strings, shown, nextPart = nil, 1, nil
  local showExport
  local function showPart(n)
    shown = n
    nextPart.group.set("hidden", #strings == 1)
    local said = #strings == 1 and COPY.whole or n < #strings and COPY.part or COPY.last
    showExport(strings[n], said:format(n, #strings))
  end
  showExport = share("Export", USED_H, "Press Export profile to fill this", function()
    strings = list.export(used.id)
    showPart(1)
  end)
  nextPart = button("Next part", 4, USED_H + HEAD_H + STEP_H, function()
    showPart(shown % #strings + 1)
  end)
  nextPart.group.set("hidden", true)

  local showImport
  showImport = share("Import", USED_H + SHARE_H, "Paste the text a player shared", function(text)
    local id, reason, progress = saved.importProfile(text)
    if id == nil then
      -- Emptied for the next paste.
      showImport("", REASONS[reason]:format(table.unpack(progress or {})))
    else
      ctx.reloadAll()
    end
  end)

  local say = section("Profile in use", 0, USED_H)
  local name = controls.inputField(parent, RIGHT_X, HEAD_H, controls.W, H, profiles.NAME_MAX)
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
  button("Rename", 5, HEAD_H, rename)
  button("Duplicate", 4, HEAD_H + 2 * STEP_H, function()
    saved.newProfile()
    ctx.reloadAll()
  end)
  button("Delete profile", 5, HEAD_H + 2 * STEP_H, function()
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
  local y = HEAD_H + STEP_H
  local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, RIGHT_X, y, controls.W, H)
  draw.set(label, "content", "Group")
  local groups = controls.dropdown(parent, 5 * grid.STEP, y, controls.W, H, function(group)
    list.groups.put(used, group or nil)
    ctx.changed()
  end)
  -- Last, so that a dragged row stays over the rest.
  local rows = profilelist.create(parent, ctx)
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
    cancel = rows.cancel,
    close = rows.close,
  }
end

function profilespage.create()
  local part = { id = "profiles", label = "Profiles", body = body }
  return { id = "profiles", label = "Profiles", tabs = { { id = "profiles", label = "Profiles", parts = { part } } } }
end

return profilespage

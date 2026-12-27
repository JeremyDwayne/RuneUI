-- The Profiles page: src/options/profilelist over a button for each of src/settings/templates, which starts a profile
-- from it. Beside them is what can be done to the profile in use, over sharing it, taking another player's and the
-- runeui.com account both can go through.
local account = require("src/options/account")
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
-- How far under the top of a section of the right column the line is that says what came of it, with lines of controls
-- between that and its heading.
local function saidAt(lines)
  return HEAD_H + lines * STEP_H - 6
end
-- Where each section starts under the first, the profile in use.
local SHARE_Y = saidAt(3) + LINE_H + grid.GAP
local IMPORT_Y = SHARE_Y + saidAt(1) + LINE_H + grid.GAP
local ACCOUNT_Y = IMPORT_Y + saidAt(2) + LINE_H + grid.GAP
-- What to say of the profile in use with its code, by how runeui.com lists it.
local SHARED = {
  private = "Shared as %s.",
  waiting = "Shared as %s, waiting for approval.",
  public = "Shared as %s, listed on runeui.com.",
  off = "Shared as %s, taken off the list.",
}

-- Draws the page on parent, as the body of a src/options/pages part.
local function body(parent, _, _, ctx)
  local saved, list, mine = ctx.saved, ctx.saved.profiles(), ctx.account
  local used = list.entry(list.active())

  -- A button on the nth control across the page, from 0. Returns what controls.button does.
  local function button(label, n, y, press)
    return controls.button(parent, label, n * grid.STEP, y, controls.W, H, "dark", press)
  end

  -- A section of the right column at y, over lines of controls. Returns say(words), which writes the line under them.
  local function section(words, y, lines)
    controls.heading(parent, words, RIGHT_X, y, grid.COLUMN_W)
    local at = y + saidAt(lines)
    local line = draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, RIGHT_X, at, grid.COLUMN_W, LINE_H)
    return function(said)
      draw.set(line, "content", said)
    end
  end

  -- Text beside a control on the line at y. Returns its component.
  local function beside(y)
    return draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, RIGHT_X, y, controls.W, H)
  end

  controls.heading(parent, "New profile from", 0, NEW_Y, grid.W)
  for i, template in ipairs(templates.LIST) do
    button(template.name, i - 1, NEW_Y + HEAD_H, function()
      saved.newProfile(template)
      ctx.reloadAll()
    end)
  end

  local sayShared = section("Share", SHARE_Y, 1)
  button("Export as text", 4, SHARE_Y + HEAD_H, function()
    ctx.sharing().text(used.name, list.export(used.id))
  end)
  button("Share profile", 5, SHARE_Y + HEAD_H, function()
    if mine.connected() then
      ctx.sharing().share(used.id, used.name)
    else
      ctx.sharing().connect()
    end
  end)

  local sayImport = section("Import", IMPORT_Y, 2)
  local pasted = controls.inputField(parent, RIGHT_X, IMPORT_Y + HEAD_H, grid.COLUMN_W, H, profilestring.FIELD)
  draw.set(pasted, "emptyText", "Paste a code, or the text of a profile")
  controls.onEdit(pasted)
  -- What an import before this one came to.
  mine.say("import")
  button("Import profile", 5, IMPORT_Y + HEAD_H + STEP_H, function()
    mine.import(pasted.content)
  end)

  controls.heading(parent, "runeui.com account", RIGHT_X, ACCOUNT_Y, grid.COLUMN_W)
  local connected = beside(ACCOUNT_Y + HEAD_H)
  local connect = button("Connect", 5, ACCOUNT_Y + HEAD_H, function()
    if mine.connected() then
      mine.disconnect()
    else
      ctx.sharing().connect()
    end
  end)

  -- Writes what the account says of the profile in use, of the last import and of itself.
  local function showAccount()
    local on, shared = mine.connected(), mine.sharedAs(used.id)
    local words = shared ~= nil and SHARED[shared.listing]:format(account.show(shared.code)) or ""
    sayShared(on and words or "Connect your account to share by code.")
    sayImport(mine.said("import"))
    draw.set(connected, "content", on and "Connected" or "Not connected")
    draw.set(connect.label, "content", on and "Disconnect" or "Connect")
  end

  local say = section("Profile in use", 0, 3)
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
  draw.set(beside(y), "content", "Group")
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
      showAccount()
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

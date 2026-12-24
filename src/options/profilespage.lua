-- The Profiles page: the profiles in the list over it, the one shown being the one in use, and under it the presets one
-- can start from and a profile as text, to share it or take another player's.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local profiles = require("src/settings/profiles")
local profilestring = require("src/settings/profilestring")
local templates = require("src/settings/templates")

local profilespage = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local GAP, PAD, HEAD_H, PRESET_H, SHARE_H, LINE_H = 24, 10, 24, 58, 40, 18
local BUTTON_W, BUTTON_H, FIELD_H = 72, 26, 28
-- What stopped a string from being read or written, by the reason src/settings/profiles gives.
local REASONS = {
  unreadable = "That is not a RuneUI profile.",
  newer = "That is from a newer RuneUI. Update RuneUI to add it.",
  long = "This profile is too long to share.",
}

local function heading(parent, words, x, y, w)
  local text = draw.windowText(parent, draw.FONTS.body, LEFT, x + PAD, y, w - PAD, HEAD_H)
  draw.set(text, "content", words)
  draw.set(text, "rgb", W.accent)
end

-- A row for each of src/settings/templates' profiles, which adds a profile started from it.
local function presets(parent, w, ctx)
  heading(parent, "Presets", 0, 0, w)
  for i, template in ipairs(templates.LIST) do
    local y = HEAD_H + (i - 1) * PRESET_H
    draw.rect(parent, i % 2 == 1 and W.row or W.rowAlt, 0, y, w, PRESET_H)
    local textW = w - 3 * PAD - BUTTON_W
    draw.set(draw.windowText(parent, draw.FONTS.body, LEFT, PAD, y + 5, textW, 18), "content", template.name)
    local about = draw.windowText(parent, draw.FONTS.small, LEFT, PAD, y + 23, textW, 30)
    draw.set(about, "content", template.about)
    draw.set(about, "rgb", W.mutedText)
    local x = w - PAD - BUTTON_W
    controls.button(parent, "Add", x, y + (PRESET_H - BUTTON_H) // 2, BUTTON_W, BUTTON_H, "dark", function()
      ctx.saved.newProfile(template)
      ctx.profileSwitched()
    end)
  end
end

-- A heading over a field for a profile as text, a button beside it reading label and a line under it. press(field, say)
-- runs as the button is pressed, and say(words) writes the line.
local function shared(parent, words, x, y, w, empty, label, press)
  heading(parent, words, x, y, w)
  draw.rect(parent, W.row, x, y + HEAD_H, w, SHARE_H + LINE_H)
  local fieldY, fieldW = y + HEAD_H + (SHARE_H - FIELD_H) // 2, w - 3 * PAD - BUTTON_W
  local field = controls.inputField(parent, x + PAD, fieldY, fieldW, FIELD_H, profilestring.MAX)
  draw.set(field, "emptyText", empty)
  controls.onEdit(field)
  local line = draw.windowText(parent, draw.FONTS.small, LEFT, x + PAD, y + HEAD_H + SHARE_H, w - 2 * PAD, LINE_H - 4)
  controls.button(parent, label, x + w - PAD - BUTTON_W, fieldY + 1, BUTTON_W, BUTTON_H, "dark", function()
    press(field, function(said)
      draw.set(line, "content", said)
    end)
  end)
end

local function nothing() end

-- Draws the page under its header on parent, w wide. Returns what src/options/pages says a body does.
local function body(parent, w, _, ctx)
  local saved, columnW = ctx.saved, (w - GAP) // 2
  local list, x = saved.profiles(), columnW + GAP
  presets(parent, columnW, ctx)
  local name = list.name(list.active())
  local function export(field, say)
    local text, reason = list.export(list.active())
    draw.set(field, "content", text or "")
    say(REASONS[reason] or "Click the text, select all of it and copy it.")
  end
  local function import(field, say)
    local id, reason = saved.importProfile(field.content, "")
    if id == nil then
      say(REASONS[reason])
    else
      ctx.profileSwitched()
    end
  end
  shared(parent, "Export", x, 0, columnW, name .. " as one line of text", "Export", export)
  shared(parent, "Import", x, HEAD_H + SHARE_H + LINE_H + 6, columnW, "Paste a shared profile", "Add", import)
  return { show = nothing, follow = nothing, cancel = nothing, close = nothing }
end

function profilespage.create(ctx)
  local saved = ctx.saved

  local function part(profile)
    local id = profile.id
    return {
      id = id,
      label = profile.name,
      rename = {
        max = profiles.NAME_MAX,
        save = function(name)
          if not saved.profiles().rename(id, name) then
            return "Pick a name no other profile has."
          end
          ctx.profileSwitched()
        end,
      },
      duplicate = function()
        saved.useProfile(saved.profiles().copy(id))
        ctx.profileSwitched()
        return saved.profiles().active()
      end,
      remove = id ~= profiles.DEFAULT and {
        body = "This profile and its settings are deleted, and Default is used in its place.",
        run = function()
          saved.deleteProfile(id)
          ctx.profileSwitched()
        end,
      } or nil,
      body = body,
    }
  end

  return {
    id = "profiles",
    label = "Profiles",
    tabs = {
      {
        id = "profiles",
        label = "Profiles",
        parts = function()
          local parts = {}
          for i, profile in ipairs(saved.profiles().list()) do
            parts[i] = part(profile)
          end
          return parts
        end,
        chosen = function()
          return saved.profiles().active()
        end,
        pick = ctx.pickProfile,
        move = function(id, to)
          saved.profiles().move(id, to)
          ctx.changed()
        end,
        add = {
          label = "New profile",
          run = function()
            saved.newProfile()
            ctx.profileSwitched()
            return saved.profiles().active()
          end,
        },
      },
    },
  }
end

return profilespage

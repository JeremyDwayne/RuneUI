-- The field for the name an icon shows in place of its own, as the Cooldown manager and the Buffs page have one for the
-- icon chosen. A name typed while the icon shows none turns its Name label on, and taking it off again takes that back.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")

local namefield = {}

namefield.H = 24

-- The field w wide at x, y on parent, for the icon source describes: key(), what its settings save under, get(), the
-- name it was given or nil, set(text), which saves one, nil for none, named(), what it is called without one,
-- label(), the src/settings/labels setting its Name label shows by and that of its bar or row, and turnOn(own), which
-- turns that label on for the icon alone, or has it follow its bar or row again. Returns { field, show() }: show writes
-- the name only when another shows, so it leaves one being typed alone.
function namefield.create(parent, x, y, w, source)
  local field = controls.inputField(parent, x, y, w, namefield.H, tileicon.TEXT_MAX)
  -- The icon and the name the field was last given or typed.
  local shownKey, shownText = nil, nil
  controls.onEdit(field, function(_, reason, contents)
    if reason ~= ui.InputFieldActionResult.CONTENT_CHANGE or shownKey ~= source.key() then
      return
    end
    shownText = tileicon.check("text", contents)
    source.set(shownText)
    local label, followed = source.label()
    if shownText ~= nil and not label.on then
      source.turnOn(true)
    elseif shownText == nil and label ~= followed and labels.same(label, labels.with(followed, "on", true)) then
      source.turnOn(false)
    end
  end)
  return {
    field = field,
    show = function()
      local key, text = source.key(), source.get()
      draw.set(field, "emptyText", source.named())
      if shownKey ~= key or shownText ~= text then
        shownKey, shownText = key, text
        draw.set(field, "content", text or "")
      end
    end,
  }
end

return namefield

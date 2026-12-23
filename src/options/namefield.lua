-- The field for the name an icon shows in place of its own, as the Cooldown manager and the Buffs page have one for the
-- icon chosen.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local tileicon = require("src/settings/tileicon")

local namefield = {}

namefield.H = 24

-- The field w wide at x, y on parent, for the icon source describes: key(), what its settings save under, get(), the
-- name it was given or nil, set(text), which saves one, nil for none, and named(), what it is called without one.
-- Returns { field, show() }: show writes the name only when another shows, so it leaves one being typed alone.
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

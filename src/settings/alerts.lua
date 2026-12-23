-- How an icon marks a buff or debuff that is missing or running out: a src/settings/tileborder border just inside its
-- own, dashed while missing, and a flash of a colour as it nears its end and as it then goes. The Style page holds both
-- for what the player keeps up, and a buff's icon, a buff row and a cooldown bar can each have either of their own.
-- Pure.
local bardefs = require("src/settings/bardefs")
local colour = require("src/lib/colour")
local fields = require("src/settings/fields")
local tileborder = require("src/settings/tileborder")

local alerts = {}

-- What the Style page's Default means.
alerts.DEFAULTS = { alertBorder = tileborder.new(bardefs.GOLD, 1, false), alertFlash = 0xffffff }
-- Neither a border nor a flash, by field.
alerts.OFF = { alertBorder = tileborder.new(bardefs.GOLD, 0, false), alertFlash = "none" }

-- Both fields as the Style page, a row or a bar holds them, "default" for what is above it.
alerts.FIELDS = {
  alertBorder = tileborder.field("default"),
  alertFlash = fields.colour({ "default", "none" }, "default"),
}

-- Whether held, a value of field, draws nothing.
function alerts.isOff(field, held)
  return field == "alertBorder" and held.width == 0 or held == "none"
end

-- What an icon draws for field, "alertBorder" or "alertFlash", nil for nothing. art is its src/settings/tileicon record
-- and row its row's or bar's src/settings/timerbars one, either nil, shared what alerts.shared gives, and kept whether
-- the player keeps the buff up, without which shared does not count.
function alerts.of(field, kept, art, row, shared)
  local held = art and art[field] or row and row[field] or "default"
  if held == "default" then
    held = kept and shared[field] or alerts.OFF[field]
  end
  return not alerts.isOff(field, held) and held or nil
end

-- Both fields as the Style page sets them, from the saved appearance.
function alerts.shared(appearance)
  local shared = {}
  for field, default in pairs(alerts.DEFAULTS) do
    shared[field] = appearance[field] == "default" and default or appearance[field]
  end
  return shared
end

-- held, a value of field, as a colour, see-through when it draws nothing.
function alerts.rgb(field, held)
  if alerts.isOff(field, held) then
    return colour.with(0, 0)
  end
  return field == "alertBorder" and held.colour or held
end

return alerts

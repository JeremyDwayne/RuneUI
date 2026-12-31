-- How an icon marks a buff or debuff that is missing or running out: a src/settings/tileborder border just inside its
-- own, dashed while missing, and a flash of a colour as it nears its end and as it then goes. Global settings holds
-- both for what the player keeps up, and a buff's or an ability's icon, a buff row, a cooldown bar and the debuffs on
-- the target's nameplate can each have either of their own. Pure.
local bardefs = require("src/settings/bardefs")
local colour = require("src/lib/colour")
local fields = require("src/settings/fields")
local tileborder = require("src/settings/tileborder")

local alerts = {}

-- What Global settings' Default means.
alerts.DEFAULTS = { alertBorder = tileborder.new(bardefs.GOLD, 1, false), alertFlash = 0xffffff }
-- Neither a border nor a flash, by field.
alerts.OFF = { alertBorder = tileborder.new(bardefs.GOLD, 0, false), alertFlash = "none" }

-- Both fields as Global settings, a row or a bar holds them, "default" for what is above it.
alerts.FIELDS = {
  alertBorder = tileborder.field("default"),
  alertFlash = fields.colour({ "default", "none" }, "default"),
}

-- Whether value, one of field's, draws nothing.
local function isOff(field, value)
  return field == "alertBorder" and value.width == 0 or value == "none"
end

-- What an icon draws for field, "alertBorder" or "alertFlash", nil for nothing. art is its src/settings/tileicon record
-- and row its row's or bar's src/settings/timerbars one, either nil, shared what alerts.shared gives, and kept whether
-- the player keeps the buff up, without which shared does not count.
function alerts.of(field, kept, art, row, shared)
  local value = art and art[field] or row and row[field] or "default"
  if value == "default" then
    value = kept and shared[field] or alerts.OFF[field]
  end
  return not isOff(field, value) and value or nil
end

-- Both fields as Global settings sets them, from the saved appearance.
function alerts.shared(appearance)
  local shared = {}
  for field, default in pairs(alerts.DEFAULTS) do
    shared[field] = appearance[field] == "default" and default or appearance[field]
  end
  return shared
end

-- value, one of field's, as a colour, see-through when it draws nothing.
function alerts.rgb(field, value)
  if isOff(field, value) then
    return colour.with(0, 0)
  end
  return field == "alertBorder" and value.colour or value
end

return alerts

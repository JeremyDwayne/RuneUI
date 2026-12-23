-- What the fields of a saved record hold. A field is { default, check }: check takes a stored or chosen value and
-- returns it as the record holds it, or nil to refuse it. A schema is { [name] = field }. Pure.
local colour = require("src/lib/colour")
local healthcolour = require("src/lib/healthcolour")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local fields = {}

function fields.bool(default)
  return {
    default = default,
    check = function(value)
      if type(value) == "boolean" then
        return value
      end
    end,
  }
end

-- One of choices, a list of values or of { id, label }.
function fields.option(choices, default)
  return {
    default = default,
    check = function(value)
      for _, choice in ipairs(choices) do
        if choice == value or type(choice) == "table" and choice.id == value then
          return value
        end
      end
    end,
  }
end

-- A number, clamped to limits, { min, max }.
function fields.number(limits, default)
  return {
    default = default,
    check = function(value)
      return type(value) == "number" and util.whole(clamp(value, limits.min, limits.max)) or nil
    end,
  }
end

-- A number, clamped to limits, { min, max }, and rounded.
function fields.rounded(limits, default)
  return {
    default = default,
    check = function(value)
      return type(value) == "number" and math.floor(clamp(value, limits.min, limits.max) + 0.5) or nil
    end,
  }
end

-- A whole number within limits, { min, max, step }, and a multiple of step when it has one. Any other is refused.
function fields.strict(limits, default)
  return {
    default = default,
    check = function(value)
      value = type(value) == "number" and math.tointeger(value)
      local within = value and value >= limits.min and value <= limits.max and value % (limits.step or 1) == 0
      return within and value or nil
    end,
  }
end

-- value as a src/lib/colour number, or nil.
fields.rgb = fields.strict({ min = 0, max = colour.MAX }).check

-- A src/lib/colour number or one of choices, as fields.option takes them.
function fields.colour(choices, default)
  local option = fields.option(choices).check
  return {
    default = default,
    check = function(value)
      local id, opacity = colour.split(value)
      return fields.rgb(value) or option(id) and colour.with(id, opacity)
    end,
  }
end

-- A src/lib/healthcolour value whose marks take choices, as fields.colour does, or false until the frame has one.
function fields.healthColour(choices)
  local check = fields.colour(choices).check
  return {
    default = false,
    check = function(value)
      return healthcolour.read(value, check)
    end,
  }
end

-- A src/track/showrules rule. One that never shows is refused.
function fields.rule()
  return {
    default = showrules.read(nil),
    check = function(value)
      local rule = type(value) == "table" and showrules.read(value)
      return rule and rule.show ~= "never" and rule or nil
    end,
  }
end

-- The default of schema's field name: the one in defaults when it has one, else the field's own.
local function defaultOf(schema, name, defaults)
  if defaults and defaults[name] ~= nil then
    return defaults[name]
  end
  return schema[name].default
end

-- A new record of schema from saved, a stored table or nil, with the default for each field missing or refused.
-- defaults, { [name] = value } or nil, goes before the fields' own.
function fields.read(schema, saved, defaults)
  saved = util.tableOr(saved)
  local record = {}
  for name, field in pairs(schema) do
    local value = field.check(saved[name])
    if value == nil then
      value = defaultOf(schema, name, defaults)
    end
    record[name] = value
  end
  return record
end

-- The fields of record that differ from the defaults, as fields.read takes them, or nil when none do.
function fields.saving(schema, record, defaults)
  local out = nil
  for name in pairs(schema) do
    if record[name] ~= defaultOf(schema, name, defaults) then
      out = out or {}
      out[name] = record[name]
    end
  end
  return out
end

-- Whether two records of schema hold the same values.
function fields.same(schema, a, b)
  for name in pairs(schema) do
    if a[name] ~= b[name] then
      return false
    end
  end
  return true
end

return fields

-- Keeps the settings and the boss fights on the player's computer, in the client's PersistentDB, and nothing else does.
local savedata = {}

-- PersistentDB keeps a number in 32 bits, so a whole one past EXACT loses its last digits, which turns a see-through
-- white black. Such a number is saved as text instead, MARK and its digits. No name a player types holds MARK, since
-- util.title takes it out.
local EXACT, MARK = 2 ^ 24, "<"

local function toSave(value)
  local whole = type(value) == "number" and math.tointeger(value)
  return whole and math.abs(whole) > EXACT and MARK .. whole or value
end

local function fromSave(value)
  local digits = type(value) == "string" and value:match("^" .. MARK .. "(%-?%d+)$")
  return digits and math.tointeger(tonumber(digits)) or value
end

-- A copy of value, saved or about to be, with all it holds that is not a table passed through convert.
local function converted(value, convert)
  if type(value) ~= "table" then
    return convert(value)
  end
  local out = {}
  for key, inner in pairs(value) do
    out[key] = converted(inner, convert)
  end
  return out
end

-- PersistentDB as the store src/settings/settings loads from, saves to and deletes from: one structured table per
-- key.
function savedata.store()
  return {
    get = function(key)
      return converted(PersistentDB:GetStructuredData(key), fromSave)
    end,
    set = function(key, value)
      if PersistentDB:SetStructuredData(key, converted(value, toSave)) == false then
        log("could not save", key)
      end
    end,
    delete = function(key)
      PersistentDB:Delete(key)
    end,
  }
end

return savedata

-- How a saved part takes a change to its settings: puts it in place, counts it, and saves it unless it is a preview,
-- which a colour drag shows before its release. Pure.
local edits = {}

local count = 0

-- The next number of a count every part shares. A part loaded again, as another profile's is, never gives a version it
-- gave before, so a holder that compares one, such as the HUD's look, never takes it for the part it drew.
function edits.next()
  count = count + 1
  return count
end

-- save(id) writes what id names, such as a bar, to the store. Returns { version, changed, put }.
function edits.new(save)
  local e = {}
  local version = edits.next()
  -- The ids with a previewed value put last, which no save has kept yet.
  local previewed = {}

  -- A number that changes with every change, so callers rebuild what depends on the settings only after one.
  function e.version()
    return version
  end

  -- Counts a change made to id's settings, and saves it unless preview.
  function e.changed(id, preview)
    version = edits.next()
    if not preview then
      save(id)
    end
  end

  -- Puts value in field of record, one of id's tables or nil for none, and saves it, or with preview shows it until
  -- the next save. A nil value, as a check gives for one it refuses, changes nothing. Returns whether it changed, or
  -- saved a previewed value.
  function e.put(id, record, field, value, preview)
    if record == nil or value == nil or value == record[field] and (preview or not previewed[id]) then
      return false
    end
    record[field] = value
    previewed[id] = preview or nil
    e.changed(id, preview)
    return true
  end

  return e
end

return edits

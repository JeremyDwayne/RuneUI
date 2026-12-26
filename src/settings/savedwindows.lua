-- Saved window styles: the game windows with a style of their own over the appearance's, by src/data/windowframes name.
-- Each of a window's settings is "hud" while it follows the one all windows share. A held frame, whose alpha the action
-- bar fade or the group window hold owns, takes no style. Pure: reads and writes go through a store with get(key) and
-- set(key, table), so specs use a fake.
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local savedappearance = require("src/settings/savedappearance")
local util = require("src/lib/util")
local windowframes = require("src/data/windowframes")

local savedwindows = {}

-- Frame names that take a style.
local STYLED = {}
for _, frame in ipairs(windowframes) do
  STYLED[frame.name] = not frame.held
end

-- What a window can set for itself: each of the appearance's settings for how all windows look, or "hud".
local SCHEMA = {}
for name, field in pairs(savedappearance.FIELDS.windows) do
  if name ~= "restyleWindows" then
    SCHEMA[name] = {
      default = "hud",
      check = function(value)
        return value == "hud" and value or field.check(value)
      end,
    }
  end
end

-- Loads the styles from store, dropping unknown windows and reading malformed values as "hud".
function savedwindows.load(store)
  local styles = {}
  for name, saved in pairs(util.tableOr(store.get("windows"))) do
    if STYLED[name] then
      styles[name] = fields.read(SCHEMA, saved)
    end
  end
  -- Saves each window with only what it sets for itself.
  local function save()
    local saving = {}
    for name, own in pairs(styles) do
      saving[name] = fields.saving(SCHEMA, own) or {}
    end
    store.set("windows", saving)
  end
  local edit = edits.new(save)

  local s = {}

  -- { [name] = { [field] = value } } for every window with a style of its own, by the appearance's field names. Read
  -- only.
  function s.windowStyles()
    return styles
  end

  -- Gives the window called name a style of its own, which follows all windows until one of its fields is set.
  function s.addWindow(name)
    if STYLED[name] and styles[name] == nil then
      styles[name] = fields.read(SCHEMA)
      edit.changed(name)
    end
  end

  -- Has the window called name follow all windows again.
  function s.removeWindow(name)
    styles[name] = nil
    edit.changed(name)
  end

  -- Saves one field of name's own style, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setWindowStyle(name, field, value, preview)
    return edit.put(name, styles[name], field, SCHEMA[field].check(value), preview)
  end

  return s
end

return savedwindows

-- The Icon row of a single icon, of an ability, a buff or a debuff: a button that picks another picture for it, and
-- behind its gear how that picture sits in the icon.
local rows = require("src/options/rows")
local search = require("src/options/search")
local tileicon = require("src/settings/tileicon")

local pictures = {}

local GROUPS = { "Abilities", "Buffs", "Debuffs", "Items" }
-- The src/settings/tileicon fields the row holds.
local FIELDS = { "icon", "zoom", "x", "y" }

-- What src/options/finder lists: the picture of every ability, buff and debuff, and of the items a search finds.
local function finder(ctx, own, set)
  local listed = {}
  local function add(row, source)
    if row.sprite ~= nil then
      listed[#listed + 1] = { sprite = row.sprite, name = row.name, source = source }
    end
  end
  for _, row in ipairs(ctx.book.names()) do
    add(row, "Abilities")
  end
  for _, row in ipairs(ctx.catalog) do
    add(row, row.kind == "buff" and "Buffs" or "Debuffs")
  end
  return {
    title = "Choose a picture",
    empty = "Find a picture",
    action = "Use",
    done = "In use",
    once = true,
    groups = GROUPS,
    rows = listed,
    more = function(query)
      return ctx.items.find(query, search.MOST_ITEMS)
    end,
    reading = ctx.readingItems,
    picked = function(row)
      return row.sprite == own("icon")
    end,
    pick = function(row, on)
      set("icon", on and row.sprite or nil)
    end,
  }
end

-- own(field) reads and set(field, value) saves the src/settings/tileicon record of the icon.
function pictures.row(ctx, own, set)
  local over = rows.over(own, set)
  return {
    kind = "button",
    label = "Icon",
    text = "Choose",
    press = function()
      ctx.find(finder(ctx, own, set))
    end,
    gear = function()
      return {
        over.number("Zoom", "zoom", tileicon.ZOOM),
        over.number("X offset", "x", tileicon.NUDGE),
        over.number("Y offset", "y", tileicon.NUDGE),
        rows.when(nil, own("icon") ~= nil, {
          {
            kind = "button",
            label = "Original icon",
            text = "Restore",
            press = function()
              set("icon", nil)
            end,
          },
        }),
      }
    end,
    raw = {
      get = function()
        local values = {}
        for _, field in ipairs(FIELDS) do
          values[field] = own(field)
        end
        return values
      end,
      set = function(values)
        for _, field in ipairs(FIELDS) do
          set(field, values[field])
        end
      end,
    },
  }
end

return pictures

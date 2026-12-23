-- The Cooldown manager's ability search, the src/options/aurasearch popup that puts abilities on the bar chosen or
-- takes them off.
local abilitybook = require("src/track/abilitybook")
local aurasearch = require("src/options/aurasearch")
local presets = require("src/data/presets")
local showrules = require("src/track/showrules")
local util = require("src/lib/util")

local abilitypicker = {}

-- The longest list of bars an ability's row names before it counts them.
local WHERE_CHARS = 24

-- "In Major", "In Major and Utility", "In Major, Utility and Boss", or how many there are when that is too long.
local function listed(titles)
  if #titles == 0 then
    return nil
  end
  local line = table.concat(titles, ", ", 1, math.max(1, #titles - 1))
  if #titles > 1 then
    line = line .. " and " .. titles[#titles]
  end
  return #line <= WHERE_CHARS and "In " .. line or "On " .. #titles .. " bars"
end

-- The popup w by h at x, y on page, for bar, src/options/cooldownpage's chosen bar. Returns src/options/aurasearch's
-- functions, with open() starting on the style whose list is edited, or on every ability for a bar with one list.
function abilitypicker.create(page, x, y, w, h, bar)
  local saved, book = bar.saved, bar.book

  local function holds(name, key)
    return util.indexOf(saved.keys(name, bar.listId()), key) ~= nil
  end

  -- Puts row's ability on the bar or takes it off. Returns why not when the game has no room for its icon.
  local function choose(row, add)
    if not add then
      saved.remove(bar.state.bar, bar.listId(), row.key)
    else
      if not bar.room(1) then
        return "The game has no room for more icons"
      end
      -- The name and icon are kept for when the game's books cannot be read. Ammo in use has no book.
      if row.struct ~= nil and saved.known()[row.key] == nil and presets.INFO[row.key] == nil then
        saved.learn(row.key, row.name, row.sprite)
        bar.tracker.seed({ [row.key] = { name = row.name, icon = row.sprite, forms = row.forms } })
      end
      saved.add(bar.state.bar, bar.listId(), row.key)
    end
    bar.changed()
  end

  -- Cooldowns read by struct name, false for none.
  local lengths = {}
  local picker = aurasearch.create(page, x, y, w, h, {
    describe = bar.describe,
    choose = choose,
    words = { pick = "Add", picked = "Added", none = "No ability matches" },
    sources = abilitybook.SOURCES,
    where = function(row)
      local titles = {}
      for _, name in ipairs(saved.groupNames()) do
        if holds(name, row.key) then
          titles[#titles + 1] = saved.group(name).title
        end
      end
      return listed(titles)
    end,
    needs = function(row)
      local missing = bar.missing(bar.shown(row.key))
      return missing and "Needs " .. missing
    end,
    length = function(row)
      if row.struct == nil then
        return nil
      end
      if lengths[row.struct] == nil then
        lengths[row.struct] = bar.cooldown(row.struct) or false
      end
      return lengths[row.struct] and string.format("%gs", lengths[row.struct])
    end,
  })

  local open = picker.open
  function picker.open()
    bar.closePopups()
    book.retry()
    local group = bar.group()
    open({
      title = "Add to " .. group.title,
      empty = "Find an ability",
      kind = "ability",
      rows = book.names(),
      source = not group.shared and showrules.STYLE_LABELS[bar.state.style] or nil,
      tracked = function(row)
        return holds(bar.state.bar, row.key)
      end,
      count = function(added, all)
        return added .. " of " .. all .. " in " .. bar.group().title
      end,
    })
  end

  return picker
end

return abilitypicker

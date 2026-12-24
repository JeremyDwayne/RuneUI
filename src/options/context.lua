-- What a page of the options window is made from: a profile's settings with the ways to save them, over what every page
-- shares. A page made over the settings of a new profile gives the rows that one starts with.
local modules = require("src/data/modules")
local rows = require("src/options/rows")
local style = require("src/settings/style")

local context = {}

-- The context of the pages over saved, a src/settings/settings. changed() runs after each change. shared is what
-- src/options/optionswindow gives them all: src/options/options' deps, and
--
-- style()                  the worn weapon's combat style, or nil
-- state()                  what src/track/showrules checks a rule against, as with the window closed
-- groupSize()              how many players are in the group, or nil
-- widthOf(name)            how wide the element called name draws, or nil for one not made yet
-- barAway(name)            whether the resource bar called name has nothing to show
-- room(n)                  whether the client has room for n more icons
-- ability(key)             an ability's { name, icon }
-- catalog, items           src/data/catalog's rows, and a src/options/itemindex
-- open(page, tab, part)    shows another page
-- find(what)               opens src/options/finder
-- pick(icon)               shows the settings of one icon of the part shown, or of the part for nil
function context.create(saved, shared, changed)
  local ctx = setmetatable({ saved = saved, changed = changed }, { __index = shared })

  -- What saves by the settings function called name, with first, when given, before what it is called with. Putting
  -- another profile in use replaces those functions, so it is found on each call.
  function ctx.saves(name, first)
    return function(...)
      local kept
      if first == nil then
        kept = saved[name](...)
      else
        kept = saved[name](first, ...)
      end
      if kept ~= false then
        changed()
      end
    end
  end

  -- Why the HUD cannot show n more icons, or nil when it can.
  function ctx.noRoom(n)
    return not ctx.room(n) and "The game has no room for more icons" or nil
  end

  -- The src/settings/style look the HUD draws in, or that it has with a weapon of combat, a combat style, in hand.
  function ctx.hudLook(combat)
    return style.look(saved.appearance(), combat or ctx.style(), saved.bars(), saved.partyTiers())
  end

  -- Makers of rows for the settings the whole HUD shares.
  ctx.look = rows.over(function(field)
    return saved.appearance()[field]
  end, ctx.saves("setAppearance"))

  -- The tick for the src/data/modules switch called id.
  function ctx.switch(label, id)
    return {
      kind = "tick",
      label = label,
      get = function()
        return modules.BY_ID[id].get(saved)
      end,
      set = function(on)
        modules.set(saved, id, on)
        changed()
      end,
    }
  end

  return ctx
end

return context

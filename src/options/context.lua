-- What the pages of the options window are made from: the settings of a profile with the ways to save them, and what
-- every page shares. Pages made over the settings of a new profile give the rows that one starts with.
local modules = require("src/data/modules")
local rows = require("src/options/rows")
local style = require("src/settings/style")

local context = {}

-- The context of the pages over saved, a src/settings/settings: the functions below with saved, changed(), run after
-- each change, and what shared holds for every page.
--
-- From main.lua, about the game:
--
-- state()                  what src/track/showrules checks a rule against, as with the window closed, and hasBoss,
--                          whether the boss frame shows anything
-- groupSize()              how many players are in the group, or nil
-- targetDocked()           whether the game's target panel is docked to the target, or nil
-- windows()                src/game/windowskin's list of the game's windows, split by which are open
-- barAway(name)            whether the resource bar called name has nothing to show
-- room(n)                  whether the client has room for n more icons
-- buffInfo(sprite, kind)   the { name, info } of a buff, or a "player" or "target" debuff, either of which may be nil
-- describe(struct)         what the game says the ability with that struct does, or nil
-- cooldown(struct)         its cooldown in seconds, or nil
--
-- bookEntries(enum)        what one of the game's own ability books holds, as src/game/adapter gives it, or nil
-- unlocks                  needsFor(key), what the player still needs for an ability, or nil, and version(), a number
--                          that rises as that changes
-- tracker, book, view      a src/track/cooldowns, a src/track/abilitybook and src/elements/view
-- elements                 that view's elements by name, but for one not made yet
-- history()                opens the fight history
-- actionBars()             what each of the game's action bars holds, as src/game/adapter gives it
--
-- From src/options/options:
--
-- edit(name)               opens edit mode with the element called name picked
-- confirm(question)        asks before something is deleted, as src/options/optionsdialogs takes it
-- pickProfile(id)          puts a profile in use on the next frame
-- reloadAll()              draws the HUD, the ribbon and the window again, after another profile was put in use
--
-- From src/options/optionswindow:
--
-- style()                  the worn weapon's combat style, or nil
-- ability(key)             an ability's { name, icon }
-- catalog, items           src/data/catalog's rows, and a src/options/itemindex, forgotten as the window closes
-- readingItems()           whether that is still being read
-- open(page, tab, part)    shows another page
-- find(what)               opens src/options/finder
-- name(title, ...)         opens src/options/namedialog
-- newProfile()             opens src/options/newprofile
-- pick(icon)               shows the settings of one icon of the part shown, or of the part for nil
-- refuse(why)              shows the settings as they were, and why a change was not made
function context.create(saved, shared, changed)
  local ctx = setmetatable({ saved = saved, changed = changed }, { __index = shared })

  -- Returns a function that calls saved[name], with first before its own arguments when given, then changed() unless
  -- nothing was saved. It makes the set of a row that saves one thing, and a row that saves more has a set of its own,
  -- which runs changed() last. Putting another profile in use replaces the functions of saved, so each is looked up as
  -- it is called.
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

  -- How wide the element called name draws, or each of its icons, while its width follows another's, else nil.
  function ctx.fitOf(name)
    local element = saved.matchOf(name) and ctx.elements[name]
    return element and element.width() or nil
  end

  -- Why the HUD cannot show n more icons, or nil when it can.
  function ctx.noRoom(n)
    return not ctx.room(n) and "The game has no room for more icons" or nil
  end

  -- The src/settings/style look the HUD draws in for combat, a combat style, or for the weapon worn when nil.
  function ctx.hudLook(combat)
    return style.look(saved.appearance(), combat or ctx.style(), saved.resourceBars(), saved.partyTiers())
  end

  -- Makers of rows for the appearance settings, which the whole HUD shares.
  ctx.hudRows = rows.over(function(field)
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

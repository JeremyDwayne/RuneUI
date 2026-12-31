-- The icons of a cooldown bar in the options window: which of the bar's lists shows, adding abilities to it, moving and
-- removing them, and the settings an ability has of its own, which it keeps on every bar.
local abilitybook = require("src/track/abilitybook")
local alerts = require("src/settings/alerts")
local ammo = require("src/track/ammo")
local buffmatch = require("src/track/buffmatch")
local cooldowns = require("src/track/cooldowns")
local cooldowntile = require("src/elements/cooldowntile")
local editor = require("src/lib/editor")
local ids = require("src/data/ids")
local pictures = require("src/options/pictures")
local presets = require("src/data/presets")
local rows = require("src/options/rows")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local showrules = require("src/track/showrules")
local slotrows = require("src/options/slotrows")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerrows = require("src/options/timerrows")
local util = require("src/lib/util")

local cooldownicons = {}

local INHERIT = rows.INHERIT_BAR
local ESSENCE = { { id = false, label = "Equipped weapon" }, { id = true, label = "Essence of Finality" } }
-- Said of an empty list for some weapons, in place of which a bar shows the one for any.
local SHOWS_ANY = "Empty, so the bar shows the list for any weapon. Click the + to start one for this weapon type."
-- The longest list of bars a found ability names before it counts them.
local WHERE_CHARS = 24

-- The lists a bar can show, for the lists over its icons: the one of every style, or a style's, for any weapon or some.
local EVERY = "every"
local STYLES = { { id = EVERY, label = "Every style" } }
for _, style in ipairs(showrules.STYLES) do
  STYLES[#STYLES + 1] = { id = style, label = showrules.STYLE_LABELS[style] }
end
local WEAPONS = { { id = "any", label = "Any weapon" }, table.unpack(showrules.HANDS, 2) }

-- The src/options/textrows source for the texts on the icons of the bar called name.
function cooldownicons.texts(ctx, name)
  local saved = ctx.saved
  return {
    appearance = saved.appearance(),
    get = function(id)
      return saved.cooldownBar(name).labels[id]
    end,
    set = ctx.saves("setCooldownBarLabel", name),
    points = function(id, step)
      return cooldowntile.points(id, saved.cooldownBar(name).size, { step = step })
    end,
    -- The time of a running effect takes its highlight's colour.
    colourOf = function(id)
      return id == "buff" and ctx.hudLook().highlights.run.rgb or nil
    end,
    onIcon = true,
  }
end

-- What src/options/finder lists to add to the bar called name. listId() names the list it adds to. It opens on what is
-- on the player's action bars, or with copying on the first of them, whose groups have a button that puts all of it in
-- place of the list. With nothing on them it opens on the group called start, or on every group for nil.
local function finder(ctx, name, listId, start, copying)
  local saved = ctx.saved
  local function holds(bar, key)
    return util.indexOf(saved.barAbilities(bar, listId()), key) ~= nil
  end

  -- "in Major and Utility", or how many bars when that is too long, or nil for none.
  local function where(key)
    local titles = {}
    for _, bar in ipairs(saved.cooldownBarNames()) do
      if holds(bar, key) then
        titles[#titles + 1] = saved.cooldownBar(bar).title
      end
    end
    local line = "in " .. table.concat(titles, " and ")
    return #titles > 0 and (#line <= WHERE_CHARS and line or "on " .. #titles .. " bars") or nil
  end

  -- Keeps the name and icon of row, for when the game's books cannot be read and for an item, which is in none. Ammo in
  -- use has no book.
  local function learn(row)
    local key = row.key
    local named = row.struct ~= nil or ids.isItem(key)
    if named and saved.known()[key] == nil and presets.INFO[key] == nil then
      saved.learn(key, row.name, row.sprite)
      ctx.tracker.seed({ [key] = { name = row.name, icon = row.sprite, forms = row.forms } })
    end
  end

  local function pick(row, on)
    local why = on and ctx.noRoom(1)
    if why then
      return why
    elseif not on then
      saved.removeAbility(name, listId(), row.key)
    else
      learn(row)
      saved.addAbility(name, listId(), row.key)
    end
    ctx.changed()
  end

  -- Makes barRows, those of an action bar, the list, in their order.
  local function copy(barRows)
    local keys, more = {}, #barRows - #saved.barAbilities(name, listId())
    local why = more > 0 and ctx.noRoom(more)
    if why then
      ctx.refuse(why)
      return
    end
    for i, row in ipairs(barRows) do
      learn(row)
      keys[i] = row.key
    end
    saved.setAbilities(name, listId(), keys)
    ctx.changed()
  end

  -- What goes over the rows of group, one of slotrows' bars, as finder takes it.
  local function copier(group, bar)
    local count = #bar.rows
    return {
      text = count == bar.filled and "Copy all " .. count or ("Copy %d of %d"):format(count, bar.filled),
      label = "Replace list",
      press = function()
        if #saved.barAbilities(name, listId()) == 0 then
          copy(bar.rows)
          return
        end
        ctx.confirm({
          title = "Replace " .. saved.cooldownBar(name).title .. "?",
          body = ("Every ability in this list comes off, and the %d on your %s go on in the same order."):format(
            count,
            group:lower()
          ),
          confirmLabel = "Replace",
          onConfirm = function()
            copy(bar.rows)
          end,
        })
      end,
    }
  end

  ctx.book.retry()
  local named = ctx.book.names()
  local rowsListed, groups, held = slotrows.read(ctx.actionBars(), named)
  start = groups[copying and 2 or 1] or start
  table.move(named, 1, #named, #rowsListed + 1, rowsListed)
  table.move(abilitybook.SOURCES, 1, #abilitybook.SOURCES, #groups + 1, groups)
  return {
    title = "Add an ability or item",
    empty = "Find by name",
    groups = groups,
    start = start,
    rows = rowsListed,
    over = function(group)
      return held[group] and copier(group, held[group])
    end,
    about = function(row)
      local seconds, facts = row.struct and ctx.cooldown(row.struct), {}
      facts[1] = row.subtitle
      if seconds then
        facts[#facts + 1] = string.format("%gs", seconds)
      end
      facts[#facts + 1] = where(row.key)
      return table.concat(facts, ", ")
    end,
    needs = function(row)
      local needs = ctx.unlocks.needsFor(row.key)
      return needs and "Needs " .. needs
    end,
    picked = function(row)
      return holds(name, row.key)
    end,
    pick = pick,
  }
end

-- The src/options/iconstrip icons of the bar called name. listShown, shared by every bar, says which of a bar's lists
-- shows, { style, hands, variantHands }: its combat style and its src/track/showrules hands. An icon can stand for two
-- abilities, such as Hurricane with two hands and Flurry with a weapon in each. variantHands says which of them its
-- settings are for.
function cooldownicons.create(ctx, name, listShown)
  local saved = ctx.saved
  local icons = {}

  local function bar()
    return saved.cooldownBar(name)
  end
  local function listId()
    return savedcooldownbars.listId(listShown.style, listShown.hands)
  end
  local function anyHands()
    return bar().shared or listShown.hands == "any"
  end
  -- The ability the icon under key shows.
  local function shown(key)
    return cooldowns.forHands(key, anyHands() and listShown.variantHands or listShown.hands)
  end

  -- The abilities in the list that shows, by key.
  function icons.list()
    return saved.barAbilities(name, listId())
  end

  function icons.empty()
    return not anyHands() and SHOWS_ANY or nil
  end

  -- The src/track/cooldowns tile models of the abilities under keys, the Ammo in use one showing a sample.
  function icons.models(keys)
    local abilities = {}
    for i, key in ipairs(keys) do
      abilities[i] = shown(key)
    end
    return ctx.tracker.tiles(abilities, {}, nil, nil, { [ammo.KEY] = ammo.tile(ammo.sample(listShown.style)) })
  end
  local function model(key)
    return icons.models({ key })[1]
  end

  -- The combat style the bar draws in.
  function icons.style()
    return listShown.style
  end

  function icons.name(key)
    if key == ammo.KEY then
      return ammo.NAME
    elseif presets.BY_HANDS[key] ~= nil and anyHands() then
      return ctx.tracker.name(key)
    end
    return model(key).name
  end

  -- What a small picture of the icon draws.
  function icons.picture(key)
    local art, shows = saved.tileIcon(shown(key)) or tileicon.DEFAULT, model(key)
    local background = art.background or tileicon.forRecord(bar(), "background", saved.appearance().hudBorder)
    return { icon = art.icon or shows.icon, initials = shows.initials, background = background }
  end

  -- Whether the player has yet to unlock the ability, and whether the game no longer has it.
  function icons.locked(key)
    return ctx.unlocks.needsFor(shown(key)) ~= nil
  end
  function icons.gone(key)
    return not ctx.book.available(shown(key))
  end

  function icons.waits(key, state)
    local needs = ctx.unlocks.needsFor(shown(key))
    if needs ~= nil then
      return "needs " .. needs
    end
    local style = bar().shared and presets.NEEDS_STYLE[key]
    return style and style ~= state.style and "not using " .. style or nil
  end

  -- What src/options/finder lists, open on the first action bar with copying.
  function icons.find(copying)
    return finder(ctx, name, listId, not bar().shared and showrules.STYLE_LABELS[listShown.style] or nil, copying)
  end

  function icons.remove(key)
    saved.removeAbility(name, listId(), key)
    ctx.changed()
  end

  function icons.drop(key, target)
    local action = editor.dropAction(icons.list(), key, target)
    if action ~= nil and action.op == "swap" then
      saved.swapAbilities(name, listId(), key, action.other)
    elseif action ~= nil then
      saved.moveAbility(name, listId(), key, action.index)
    end
    ctx.changed()
  end

  icons.clear = {
    body = "Every ability in this list comes off the bar.",
    run = function()
      saved.setAbilities(name, listId(), {})
      ctx.changed()
    end,
  }

  -- The select lists that pick which list shows, by combat style, then by weapon. shows() is whether there is one to
  -- pick.
  icons.pickers = {
    {
      choices = STYLES,
      get = function()
        return bar().shared and EVERY or listShown.style
      end,
      set = function(style)
        listShown.style = style ~= EVERY and style or listShown.style
        saved.setCooldownBar(name, "shared", style == EVERY)
        ctx.changed()
      end,
      shows = function()
        return true
      end,
    },
    {
      choices = WEAPONS,
      get = function()
        return listShown.hands
      end,
      set = function(hands)
        listShown.hands = hands
        ctx.changed()
      end,
      shows = function()
        return not bar().shared
      end,
    },
  }

  -- The rows for what one ability has of its own. A bar's settings go for the rest.
  function icons.sections(key)
    local ability, tile, timers = shown(key), model(key), bar().timers
    local item = tile.item
    local asIcons = timers.show ~= "bars"
    local pictured = asIcons or timers.icon
    local textOptions, stacksOptions, nameOptions = timerrows.textOptions(timers)
    local set = ctx.saves("setTileIcon", ability)
    local function own(field)
      return (saved.tileIcon(ability) or tileicon.DEFAULT)[field]
    end
    -- The text the icon's name draws in.
    local named = item and "itemName" or "name"
    local texts = timerrows.named(cooldownicons.texts(ctx, name), timers, named, "name")
    local text = textrows.icon(texts, function()
      return saved.tileIcon(ability)
    end, ctx.saves("setTileLabel", ability))
    local background, border = table.unpack(tilelook.rows({
      follow = { background = INHERIT, border = INHERIT },
      onBar = not asIcons,
      get = own,
      above = function(field)
        return tileicon.forRecord(bar(), field, saved.appearance().hudBorder)
      end,
      set = set,
    }))
    local expiring = tilelook.alerts({
      follow = { alertBorder = INHERIT, alertFlash = INHERIT },
      get = own,
      above = function(field)
        return alerts.of(field, true, nil, timers, alerts.shared(saved.appearance())) or alerts.OFF[field]
      end,
      set = set,
    })
    if buffmatch.DEBUFFS[ability] ~= nil then
      rows.when("Target debuff duration", bar().targetTime, expiring)
    else
      rows.when("Active buff", bar().buffStyle ~= "off", expiring)
    end
    local bars, list = {}, listId()
    for i, each in ipairs(saved.cooldownBarNames()) do
      bars[i] = { id = each, label = saved.cooldownBar(each).title }
    end
    return {
      layout = {
        rows.bar(ctx, name, bars, function(from, to)
          local why = ctx.noRoom(1)
          if why then
            return why
          end
          saved.removeAbility(from, list, key)
          -- A list started for one weapon type would take the place of the one the bar shows for any.
          list = #saved.barAbilities(to, listId()) > 0 and listId() or listShown.style
          saved.addAbility(to, list, key)
        end),
      },
      style = { rows.when("Show icon", pictured, { pictures.row(ctx, own, set), background }), border },
      glows = { buffmatch.keepsUp(ability, tile.icon) and rows.when("Display mode", asIcons, expiring) },
      text = {
        rows.when("Display mode", asIcons, { text.pick("Duration text", "buff") }),
        text.pick("Cooldown text", "seconds", textOptions),
        rows.when("Display mode", asIcons, { key ~= ammo.KEY and text.pick("Keybind text", "keybind") }),
        text.pick("Stacks text", "count", stacksOptions),
        rows.when("Ability name", asIcons or timers.name, {
          text.pick(item and "Item name" or "Ability name", named, nameOptions),
          text.name(named, icons.name(ability), function()
            return own("text")
          end, function(typed)
            set("text", typed)
          end),
        }),
      },
      visibility = {
        -- It picks which of the two abilities these rows set, and saves nothing.
        presets.BY_HANDS[key] ~= nil and anyHands() and {
          kind = "pick",
          label = "Settings for",
          choices = { table.unpack(showrules.HANDS, 2) },
          get = function()
            return listShown.variantHands
          end,
          set = function(hands)
            listShown.variantHands = hands
            ctx.changed()
          end,
          raw = false,
        },
        ids.isWeapon(key) and {
          kind = "pick",
          label = "Use from",
          choices = ESSENCE,
          get = function()
            return saved.fromEssence(key)
          end,
          set = ctx.saves("setFromEssence", key),
        },
      },
    }
  end

  return icons
end

return cooldownicons
